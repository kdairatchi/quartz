require "digest/sha256"
require "file_utils"

module Quartz
  module Build
    # Compiles one source file at a time via arm-none-eabi-gcc/g++/as.
    # Object files land under `out_dir/` named after the source's basename +
    # a short content hash so two sources with the same name don't collide.
    #
    # Incrementality: an object is considered fresh when its mtime is newer
    # than the source and the cached args-hash sidecar matches the current
    # args. When either check fails we recompile.
    class Compiler
      # (program, args) -> (exit_code, combined_output). Injected so specs
      # don't require a real toolchain on PATH.
      alias Runner = Proc(String, Array(String), {Int32, String})

      getter toolchain : Toolchain
      getter opts : SdkOpts
      getter sdk_root : String
      getter out_dir : String

      def initialize(@toolchain : Toolchain,
                     @opts : SdkOpts,
                     sdk_root : String | Path,
                     out_dir : String | Path,
                     @runner : Runner? = nil)
        @sdk_root = sdk_root.to_s
        @out_dir = out_dir.to_s
        FileUtils.mkdir_p(@out_dir)
      end

      # Compile one source → returns path to its `.o`. Raises CompileFailed
      # on non-zero exit. Idempotent: no-op if the cached object is fresh.
      def compile(file : Sources::File) : String
        prog, args = command_for(file)
        obj = object_path_for(file)
        args_hash = Digest::SHA256.hexdigest(([prog] + args).join("\0"))

        if fresh?(file.path, obj, args_hash)
          return obj
        end

        FileUtils.mkdir_p(::File.dirname(obj))
        status, output = invoke(prog, args)
        unless status == 0
          raise Quartz::Build::CompileFailed.new("#{::File.basename(file.path)}:\n#{output}")
        end
        ::File.write("#{obj}.args", args_hash)
        obj
      end

      # Compile all files in bulk. Stops on first failure.
      def compile_all(files : Array(Sources::File)) : Array(String)
        files.map { |f| compile(f) }
      end

      # Build the full (program, args) pair for a source. Exposed for tests
      # that want to assert flag composition without running anything.
      def command_for(file : Sources::File) : {String, Array(String)}
        obj = object_path_for(file)
        dep = "#{obj}.d"
        base_args = case file.kind
                    in .c?
                      [@toolchain.gcc, @opts.cc_args_for(@sdk_root)]
                    in .cpp?
                      [@toolchain.gpp, @opts.cpp_args_for(@sdk_root)]
                    in .asm?
                      [@toolchain.gcc, @opts.cc_args_for(@sdk_root)]
                    end
        prog = base_args[0].as(String)
        flags = base_args[1].as(Array(String))
        args = flags + ["-c", "-MD", "-MF", dep, "-o", obj, file.path]
        {prog, args}
      end

      # out_dir/<basename>-<sha8>.o — short hash guards against name collisions
      # between e.g. `foo/util.c` and `bar/util.c`.
      def object_path_for(file : Sources::File) : String
        sha = Digest::SHA256.hexdigest(file.path)[0, 8]
        stem = ::File.basename(file.path, ::File.extname(file.path))
        ::File.join(@out_dir, "#{stem}-#{sha}.o")
      end

      private def fresh?(source : String, obj : String, args_hash : String) : Bool
        return false unless ::File.exists?(obj)
        return false unless ::File.exists?("#{obj}.args")
        return false unless ::File.read("#{obj}.args") == args_hash
        ::File.info(obj).modification_time >= ::File.info(source).modification_time
      rescue
        false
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
