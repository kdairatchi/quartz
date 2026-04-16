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

      # End-to-end native compile using only arm-none-eabi-gcc + the cached SDK.
      # No ufbt. Wires SdkOpts → Toolchain → Sources → Compiler → Linker →
      # FapPacker. Emits a byte-layout-correct .fap under <app_dir>/dist/.
      #
      # Not all SDK metadata is surfaced yet — api_version is 0, and plugin
      # manifests aren't distinguished from APP manifests. Good enough to
      # produce a loadable .fap for a simple standalone app; richer metadata
      # lands as a follow-up.
      def compile_native : CompiledFap
        # Check the toolchain first so the error message is about the real
        # blocker (no arm-none-eabi-gcc) before we complain about the app dir.
        toolchain = Toolchain.resolve
        ensure_app_dir!

        sdk_root = @cache.resolve(@variant, @channel)
        opts_path = ::File.join(sdk_root.to_s, "sdk_headers", "sdk.opts")
        opts = SdkOpts.load(opts_path)

        api_major = 0_u16
        api_minor = 0_u16
        api = nil.as(ApiSymbols?)
        sym_path = opts.sdk_symbols_path(sdk_root.to_s)
        if ::File.exists?(sym_path)
          api = ApiSymbols.load(sym_path)
          api_major = api.api_major
          api_minor = api.api_minor
        else
          Quartz::Log.warn { "api_symbols.csv not found at #{sym_path}; manifest api_version=0.0" }
        end

        fam_path = (@app_dir / "application.fam").to_s
        entries = Quartz::FAM::Parser.parse(::File.read(fam_path))
        entry = entries.find { |e| !e.appid.nil? }
        raise Quartz::Build::Error.new("no App(appid=...) in #{fam_path}") unless entry
        appid = entry.appid.not_nil!

        # Native build only knows how to lay out a standalone EXTERNAL app.
        # PLUGIN apps export a per-extension symbol descriptor instead of an
        # entry_point and need different link rules; SYSTEM/SERVICE/DEBUG
        # apptypes are built into the firmware image, not loaded as .fap.
        # Surface that explicitly rather than emit a broken artifact.
        case entry.apptype
        when nil, "EXTERNAL", "APP"
          # ok — APP is treated as EXTERNAL by ufbt for fap output too.
        when "PLUGIN"
          raise Quartz::Build::Error.new(
            "apptype=PLUGIN not supported by --native yet (no extension descriptor support); " \
            "fall back to ufbt for #{appid}")
        else
          raise Quartz::Build::Error.new(
            "apptype=#{entry.apptype} is built into the firmware, not as a .fap (#{appid})")
        end

        src_files = Sources.new(@app_dir.to_s, entry.sources).resolve
        raise Quartz::Build::Error.new("no C/C++ sources under #{@app_dir}") if src_files.empty?

        work_dir = (@app_dir / ".quartz").to_s
        FileUtils.mkdir_p(work_dir)

        obj_dir = ::File.join(work_dir, "obj")
        compiler = Compiler.new(toolchain, opts, sdk_root.to_s, obj_dir)
        objects = compiler.compile_all(src_files)

        # Generate weak-symbol stubs for firmware API references so the full
        # linker pass can resolve them. The stub .a is appended after app
        # objects; the firmware loader patches real addresses at FAP load time.
        stub_objects = [] of String
        if (a = api) && a.has_symbols?
          stub_dir = ::File.join(sdk_root.to_s, "stub")
          begin
            stub_lib = StubGenerator.new(toolchain).generate(a, stub_dir)
            stub_objects << stub_lib
            Quartz::Log.debug { "using firmware stub library: #{stub_lib}" }
          rescue ex
            Quartz::Log.warn { "stub generation skipped: #{ex.message}; undefined firmware symbols may cause linker errors" }
          end
        end

        elf_path = ::File.join(work_dir, "#{appid}.elf")
        entry_point = entry.entry_point || "#{appid}_app"
        Linker.new(toolchain, opts, sdk_root.to_s).link(objects, elf_path, entry_point, stub_objects)

        dist_dir = (@app_dir / "dist").to_s
        FileUtils.mkdir_p(dist_dir)
        fap_path = ::File.join(dist_dir, "#{appid}.fap")

        stack_size = (entry.raw["stack_size"]?.try(&.to_u16?) || 2048_u16)

        # Encode the app icon via heatshrink2 (shells out to `heatshrink -e -w 8 -l 4`).
        # Pipeline: PNG → invert → XBM (LSB-first) → heatshrink2(w=8,l=4).
        # NOTE: bit polarity has not been validated against a live ufbt .fap binary.
        #       If the icon looks inverted on-device, flip the luma condition in
        #       Quartz::PNG.encode_icon_heatshrink (luma >= 128 instead of < 128).
        icon_bytes : Bytes? = nil
        if icon_rel = entry.icon
          icon_path = (@app_dir / icon_rel).to_s
          if ::File.exists?(icon_path)
            begin
              compressed = Quartz::PNG.encode_icon_heatshrink(icon_path)
              if compressed
                if compressed.size <= FapManifest::MAX_ICON_SIZE
                  icon_bytes = compressed
                else
                  Quartz::Log.warn { "icon compressed to #{compressed.size}B > MAX_ICON_SIZE(#{FapManifest::MAX_ICON_SIZE}); omitting" }
                end
              else
                Quartz::Log.warn { "heatshrink not available; icon omitted (apt install heatshrink)" }
              end
            rescue ex
              Quartz::Log.warn { "icon encode failed: #{ex.message}; omitting" }
            end
          else
            Quartz::Log.warn { "icon not found: #{icon_path}; omitting" }
          end
        end

        manifest = FapManifest.new(
          name: entry.name || appid,
          api_major: api_major,
          api_minor: api_minor,
          hardware_target: opts.hardware.to_u16? || 0_u16,
          stack_size: stack_size,
          icon: icon_bytes,
        )
        FapPacker.new(toolchain).pack(elf_path, manifest, fap_path)

        CompiledFap.new(Path[fap_path], @app_dir, @variant, @channel)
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
