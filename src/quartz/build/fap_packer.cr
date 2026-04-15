require "file_utils"

module Quartz
  module Build
    # Turns a linked ELF + manifest into a loadable `.fap` by adding a
    # `.fapmeta` section via arm-none-eabi-objcopy — same flow ufbt uses.
    #
    # Invocation:
    #   arm-none-eabi-objcopy --add-section .fapmeta=<bin> \
    #                         --set-section-flags .fapmeta=contents,noload,readonly \
    #                         <input.elf> <output.fap>
    class FapPacker
      alias Runner = Compiler::Runner

      getter toolchain : Toolchain

      def initialize(@toolchain : Toolchain, @runner : Runner? = nil)
      end

      # Produce a .fap at `output` from a linked partial ELF `input_elf` and
      # a serialized manifest. The manifest bytes are written to a temp file
      # because objcopy's --add-section takes a filename.
      def pack(input_elf : String, manifest : FapManifest, output : String) : String
        raise Quartz::Build::Error.new("ELF not found: #{input_elf}") unless File.exists?(input_elf)
        FileUtils.mkdir_p(File.dirname(output))
        meta_path = "#{output}.fapmeta.bin"
        File.write(meta_path, manifest.to_bytes)

        args = [
          "--add-section", ".fapmeta=#{meta_path}",
          "--set-section-flags", ".fapmeta=contents,noload,readonly",
          input_elf, output,
        ]
        status, out = invoke(@toolchain.objcopy, args)
        File.delete(meta_path) if File.exists?(meta_path)
        unless status == 0
          raise Quartz::Build::CompileFailed.new("objcopy failed:\n#{out}")
        end
        output
      end

      def command_for(input_elf : String, meta_path : String, output : String) : {String, Array(String)}
        args = [
          "--add-section", ".fapmeta=#{meta_path}",
          "--set-section-flags", ".fapmeta=contents,noload,readonly",
          input_elf, output,
        ]
        {@toolchain.objcopy, args}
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
