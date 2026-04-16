module Quartz
  module Build
    # Links a set of object files into a partial (relocatable) ELF using
    # arm-none-eabi-gcc as the linker driver. Uses `-r --emit-relocs` so the
    # firmware loader can place the image anywhere in RAM.
    #
    # Linker flags come from sdk.opts verbatim; we only append `-o` and the
    # object list. Entrypoint symbol and map-file path are substituted via
    # `SdkOpts#linker_args_for`.
    class Linker
      # Same signature as Compiler::Runner — (program, args) → (exit_code, output).
      alias Runner = Compiler::Runner

      getter toolchain : Toolchain
      getter opts : SdkOpts
      getter sdk_root : String

      def initialize(@toolchain : Toolchain,
                     @opts : SdkOpts,
                     sdk_root : String | Path,
                     @runner : Runner? = nil)
        @sdk_root = sdk_root.to_s
      end

      # Link `objects` into `output` ELF, declaring `app_entry_point` as the
      # symbol the firmware loader will call. Writes a `.map` next to `output`.
      #
      # `extra_objects` are appended after the app objects — pass the path to
      # `libflipperapi.a` (from StubGenerator) here to satisfy firmware-API
      # references without embedding real firmware code.
      def link(objects : Array(String), output : String, app_entry_point : String,
               extra_objects : Array(String) = [] of String) : String
        raise Quartz::Build::Error.new("link: no object files") if objects.empty?
        map_file = strip_ext(output)
        flags = @opts.linker_args_for(@sdk_root, app_entry_point, map_file)
        libs = @opts.linker_libs.map { |l| "-l#{l}" }
        args = flags + ["-o", output] + objects + extra_objects + libs

        status, out = invoke(@toolchain.gcc, args)
        unless status == 0
          raise Quartz::Build::CompileFailed.new("link failed:\n#{out}")
        end
        output
      end

      # Build the (program, args) pair without running it — handy for specs.
      def command_for(objects : Array(String), output : String, app_entry_point : String,
                      extra_objects : Array(String) = [] of String) : {String, Array(String)}
        map_file = strip_ext(output)
        flags = @opts.linker_args_for(@sdk_root, app_entry_point, map_file)
        libs = @opts.linker_libs.map { |l| "-l#{l}" }
        {@toolchain.gcc, flags + ["-o", output] + objects + extra_objects + libs}
      end

      private def strip_ext(path : String) : String
        ext = File.extname(path)
        ext.empty? ? path : path[0...-ext.size]
      end

      private def invoke(prog : String, args : Array(String)) : {Int32, String}
        if runner = @runner
          return runner.call(prog, args)
        end
        buf = IO::Memory.new
        status = Process.run(prog, args, output: buf, error: buf)
        {status.exit_code, buf.to_s}
      end
    end
  end
end
