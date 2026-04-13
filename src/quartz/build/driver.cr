require "process"
require "file_utils"

module Quartz
  module Build
    # Result of compiling a Flipper application.
    struct CompiledFap
      getter fap_path : Path
      getter app_dir : Path
      getter variant : Quartz::SDK::Variant
      getter channel : String

      def initialize(@fap_path, @app_dir, @variant, @channel)
      end
    end

    # Driver wraps the compile toolchain. Phase 2 shells out to ufbt;
    # later phases will invoke arm-none-eabi-gcc directly against a cached SDK.
    class Driver
      DEFAULT_TIMEOUT = 600.seconds

      getter app_dir : Path
      getter variant : Quartz::SDK::Variant
      getter channel : String
      getter cache : Quartz::SDK::Cache
      getter timeout : Time::Span

      def initialize(app_dir : Path | String,
                     @variant : Quartz::SDK::Variant = Quartz::SDK::Variant::Stock,
                     @channel : String = "release",
                     cache : Quartz::SDK::Cache? = nil,
                     @timeout : Time::Span = DEFAULT_TIMEOUT)
        @app_dir = app_dir.is_a?(Path) ? app_dir : Path[app_dir]
        @cache = cache || Quartz::SDK::Cache.new
      end

      def compile : CompiledFap
        ensure_app_dir!
        ensure_ufbt!

        args = ["build"]
        args.unshift("--no-vscode") if ufbt_supports?("--no-vscode")

        stderr_buf = String::Builder.new
        stdout_buf = String::Builder.new

        process = Process.new(
          "ufbt", args,
          chdir: @app_dir.to_s,
          output: Process::Redirect::Pipe,
          error: Process::Redirect::Pipe,
        )

        out_ch = Channel(Nil).new
        err_ch = Channel(Nil).new

        spawn do
          begin
            process.output.each_line do |line|
              stdout_buf << line << '\n'
              Quartz::Log.info { "ufbt: #{line}" }
            end
          rescue
          ensure
            out_ch.send(nil)
          end
        end

        spawn do
          begin
            process.error.each_line do |line|
              stderr_buf << line << '\n'
              Quartz::Log.warn { "ufbt: #{line}" }
            end
          rescue
          ensure
            err_ch.send(nil)
          end
        end

        done = Channel(Process::Status).new(1)
        spawn do
          status = process.wait
          done.send(status)
        end

        status = select
        when s = done.receive
          s
        when timeout(@timeout)
          begin
            process.terminate(graceful: false)
          rescue ex
            Quartz::Log.warn { "ufbt terminate after timeout failed: #{ex.message}" }
          end
          raise Quartz::Build::CompileFailed.new("ufbt timed out after #{@timeout.total_seconds.to_i}s")
        end

        out_ch.receive
        err_ch.receive

        unless status.success?
          msg = stderr_buf.to_s.presence || stdout_buf.to_s
          raise Quartz::Build::CompileFailed.new(msg)
        end

        fap = discover_fap
        raise Quartz::Build::CompileFailed.new("ufbt succeeded but no .fap produced under #{@app_dir}") unless fap
        CompiledFap.new(fap, @app_dir, @variant, @channel)
      end

      private def ensure_app_dir!
        unless Dir.exists?(@app_dir.to_s)
          raise Quartz::Build::Error.new("app directory not found: #{@app_dir}")
        end
        unless File.exists?((@app_dir / "application.fam").to_s)
          raise Quartz::Build::Error.new("no application.fam in #{@app_dir}")
        end
      end

      private def ensure_ufbt!
        raise Quartz::Build::UfbtMissing.new unless ufbt_present?
      end

      private def ufbt_present? : Bool
        Process.find_executable("ufbt") != nil
      end

      @ufbt_help : String?

      private def ufbt_help : String
        @ufbt_help ||= begin
          stdout_io = IO::Memory.new
          stderr_io = IO::Memory.new
          Process.run("ufbt", ["--help"], output: stdout_io, error: stderr_io)
          stdout_io.to_s + "\n" + stderr_io.to_s
        rescue
          ""
        end
      end

      private def ufbt_supports?(flag : String) : Bool
        ufbt_help.includes?(flag)
      end

      private def discover_fap : Path?
        dist = @app_dir / "dist"
        return nil unless Dir.exists?(dist.to_s)
        candidates = [] of String
        walk(dist.to_s) do |file|
          candidates << file if file.ends_with?(".fap")
        end
        return nil if candidates.empty?

        if appid = parse_appid
          preferred = candidates.find { |f| File.basename(f) == "#{appid}.fap" }
          return Path[preferred] if preferred
        end

        newest = candidates.max_by { |f| File.info(f).modification_time }
        Path[newest]
      end

      private def parse_appid : String?
        fam_path = (@app_dir / "application.fam").to_s
        return nil unless File.exists?(fam_path)
        entries = Quartz::FAM::Parser.parse(File.read(fam_path))
        entries.each do |e|
          if id = e.appid
            return id
          end
        end
        nil
      rescue ex
        Quartz::Log.debug { "fam appid lookup failed: #{ex.message}" }
        nil
      end

      private def walk(dir : String, &block : String -> Nil)
        Dir.each_child(dir) do |name|
          full = File.join(dir, name)
          if Dir.exists?(full)
            walk(full, &block)
          else
            block.call(full)
          end
        end
      end
    end

    # Convenience constructor.
    def self.new(app_dir, variant = Quartz::SDK::Variant::Stock, channel = "release", cache = nil)
      Driver.new(app_dir, variant, channel, cache)
    end
  end
end
