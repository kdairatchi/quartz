require "digest/sha256"
require "file_utils"
require "process"

module Quartz
  module Build
    # Generates an ARM Thumb weak-symbol stub library from the Function/Variable
    # entries in api_symbols.csv.
    #
    # Each exported firmware symbol gets a weak stub implementation so the linker
    # can resolve undefined references without embedding firmware code. At FAP
    # load time the firmware loader patches stub addresses with real ones via the
    # ELF relocation table.
    #
    # Output is cached as `<out_dir>/libflipperapi.a`; regenerated only when the
    # symbol set changes (16-byte SHA256 hash comparison via `.stub_ver` marker).
    class StubGenerator
      STUB_LIB  = "libflipperapi.a"
      STUB_VER  = ".stub_ver"
      STUB_ASM  = "flipperapi_stubs.s"
      STUB_OBJ  = "flipperapi_stubs.o"

      getter toolchain : Toolchain

      def initialize(@toolchain : Toolchain)
      end

      # Returns path to `<out_dir>/libflipperapi.a`, creating or updating it
      # when the symbol set differs from the cached version.
      def generate(api : ApiSymbols, out_dir : String) : String
        FileUtils.mkdir_p(out_dir)
        lib_path = ::File.join(out_dir, STUB_LIB)
        ver_path = ::File.join(out_dir, STUB_VER)
        hash     = symbol_hash(api)

        if ::File.exists?(lib_path) && ::File.exists?(ver_path) &&
           ::File.read(ver_path).strip == hash
          return lib_path
        end

        asm_path = ::File.join(out_dir, STUB_ASM)
        obj_path = ::File.join(out_dir, STUB_OBJ)

        write_asm(api, asm_path)
        compile_asm(asm_path, obj_path)
        archive(obj_path, lib_path)
        ::File.write(ver_path, hash)

        lib_path
      end

      # Exposed for tests — returns the assembly text that would be generated.
      def asm_for(api : ApiSymbols) : String
        io = IO::Memory.new
        write_asm_to(api, io)
        io.to_s
      end

      private def symbol_hash(api : ApiSymbols) : String
        Digest::SHA256.hexdigest((api.functions + api.variables).sort.join("\n"))[0, 16]
      end

      private def write_asm(api : ApiSymbols, path : String)
        ::File.open(path, "w") { |f| write_asm_to(api, f) }
      end

      private def write_asm_to(api : ApiSymbols, io : IO)
        io.puts ".syntax unified"
        io.puts ".thumb"
        io.puts ""

        api.functions.each do |name|
          io.puts ".weak #{name}"
          io.puts ".type #{name}, %function"
          io.puts "#{name}: bx lr"
          io.puts ".size #{name}, .-#{name}"
          io.puts ""
        end

        unless api.variables.empty?
          io.puts ".section .bss"
          io.puts ""
          api.variables.each do |name|
            io.puts ".weak #{name}"
            io.puts ".type #{name}, %object"
            io.puts "#{name}: .word 0"
            io.puts ".size #{name}, 4"
            io.puts ""
          end
        end
      end

      private def compile_asm(asm_path : String, obj_path : String)
        buf = IO::Memory.new
        status = Process.run(
          @toolchain.gcc,
          ["-mcpu=cortex-m4", "-mthumb", "-c", "-o", obj_path, asm_path],
          output: buf, error: buf,
        )
        raise Quartz::Build::Error.new("stub assembly failed:\n#{buf}") unless status.success?
      end

      private def archive(obj_path : String, lib_path : String)
        buf = IO::Memory.new
        status = Process.run(
          @toolchain.ar,
          ["rcs", lib_path, obj_path],
          output: buf, error: buf,
        )
        raise Quartz::Build::Error.new("stub archive failed:\n#{buf}") unless status.success?
      end
    end
  end
end
