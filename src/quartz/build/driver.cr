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
      getter app_dir : Path
      getter variant : Quartz::SDK::Variant
      getter channel : String
      getter cache : Quartz::SDK::Cache

      def initialize(app_dir : Path | String,
                     @variant : Quartz::SDK::Variant = Quartz::SDK::Variant::Stock,
                     @channel : String = "release",
                     cache : Quartz::SDK::Cache? = nil)
        @app_dir = app_dir.is_a?(Path) ? app_dir : Path[app_dir]
        @cache = cache || Quartz::SDK::Cache.new
      end

      def compile : CompiledFap
        ensure_app_dir!
        ensure_ufbt!

        stdout = IO::Memory.new
        stderr = IO::Memory.new
        status = Process.run(
          "ufbt",
          ["build"],
          chdir: @app_dir.to_s,
          output: stdout,
          error: stderr,
        )

        unless status.success?
          raise Quartz::Build::CompileFailed.new(stderr.to_s.presence || stdout.to_s)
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

      private def discover_fap : Path?
        dist = @app_dir / "dist"
        return nil unless Dir.exists?(dist.to_s)
        candidates = [] of String
        walk(dist.to_s) do |file|
          candidates << file if file.ends_with?(".fap")
        end
        return nil if candidates.empty?
        newest = candidates.max_by { |f| File.info(f).modification_time }
        Path[newest]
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
