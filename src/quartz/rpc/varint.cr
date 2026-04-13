module Quartz
  module RPC
    module Varint
      extend self

      def encode(value : UInt64) : Bytes
        io = IO::Memory.new
        write(io, value)
        io.to_slice.dup
      end

      def write(io : IO, value : UInt64) : Int32
        n = 0
        v = value
        while v >= 0x80_u64
          io.write_byte((v & 0x7f_u64 | 0x80_u64).to_u8)
          v >>= 7
          n += 1
        end
        io.write_byte(v.to_u8)
        n + 1
      end

      def read(io : IO) : UInt64
        result = 0_u64
        shift = 0
        loop do
          b = io.read_byte
          raise IO::EOFError.new("varint: unexpected EOF") unless b
          result |= (b & 0x7f_u8).to_u64 << shift
          break if (b & 0x80_u8) == 0
          shift += 7
          raise IO::Error.new("varint: overflow") if shift >= 64
        end
        result
      end

      def decode(bytes : Bytes) : {UInt64, Int32}
        io = IO::Memory.new(bytes)
        v = read(io)
        {v, io.pos.to_i32}
      end
    end
  end
end
