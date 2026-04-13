require "./varint"
require "../transport"

module Quartz
  module RPC
    # Length-delimited framing used by flipper's protobuf RPC stream:
    # unsigned varint length, followed by that many payload bytes.
    module Frame
      extend self

      def write(transport : Transport, payload : Bytes) : Nil
        io = IO::Memory.new
        Varint.write(io, payload.size.to_u64)
        io.write(payload)
        transport.write(io.to_slice)
      end

      def read(transport : Transport) : Bytes
        len = read_varint(transport).to_i32
        return Bytes.empty if len == 0
        buf = Bytes.new(len)
        total = 0
        while total < len
          chunk = transport.read(len - total)
          raise IO::EOFError.new("frame: short read") if chunk.size == 0
          chunk.copy_to(buf + total)
          total += chunk.size
        end
        buf
      end

      private def read_varint(transport : Transport) : UInt64
        result = 0_u64
        shift = 0
        loop do
          chunk = transport.read(1)
          raise IO::EOFError.new("frame: varint EOF") if chunk.size == 0
          b = chunk[0]
          result |= (b & 0x7f_u8).to_u64 << shift
          break if (b & 0x80_u8) == 0
          shift += 7
          raise IO::Error.new("frame: varint overflow") if shift >= 64
        end
        result
      end
    end
  end
end
