require "./varint"

module Quartz
  module RPC
    module PB
      extend self

      WIRE_VARINT = 0_u8
      WIRE_LEN    = 2_u8

      def tag(field : Int, wire : UInt8) : UInt64
        ((field.to_u64) << 3) | wire.to_u64
      end

      def write_tag(io : IO, field : Int, wire : UInt8) : Nil
        Varint.write(io, tag(field, wire))
      end

      def write_bytes(io : IO, field : Int, data : Bytes) : Nil
        write_tag(io, field, WIRE_LEN)
        Varint.write(io, data.size.to_u64)
        io.write(data)
      end

      def write_uint32(io : IO, field : Int, value : UInt32) : Nil
        return if value == 0
        write_tag(io, field, WIRE_VARINT)
        Varint.write(io, value.to_u64)
      end

      def write_string(io : IO, field : Int, value : String) : Nil
        return if value.empty?
        write_bytes(io, field, value.to_slice)
      end

      def write_bool(io : IO, field : Int, value : Bool) : Nil
        return unless value
        write_tag(io, field, WIRE_VARINT)
        Varint.write(io, 1_u64)
      end

      def write_message(io : IO, field : Int, payload : Bytes) : Nil
        write_bytes(io, field, payload)
      end

      def read_tag(io : IO) : {Int32, UInt8}?
        byte = io.read_byte
        return nil unless byte
        io.pos -= 1
        t = Varint.read(io)
        {(t >> 3).to_i32, (t & 0x7_u64).to_u8}
      end

      def read_bytes(io : IO) : Bytes
        len = Varint.read(io).to_i32
        buf = Bytes.new(len)
        io.read_fully(buf)
        buf
      end

      def skip(io : IO, wire : UInt8) : Nil
        case wire
        when WIRE_VARINT then Varint.read(io)
        when WIRE_LEN    then read_bytes(io)
        when 1_u8        then io.skip(8)
        when 5_u8        then io.skip(4)
        else                  raise IO::Error.new("pb: unsupported wire type #{wire}")
        end
      end
    end
  end
end
