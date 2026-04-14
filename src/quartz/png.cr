require "compress/zlib"
require "digest/crc32"

module Quartz
  # Minimal 1-bit grayscale PNG encoder. Stdlib-only (Compress::Zlib + CRC32).
  # Input is the same MSB-first, row-major, 1bpp packing as PBM P4 — 16 bytes
  # per row, 64 rows for a Flipper screen. PNG treats 0=black, PBM treats
  # 1=black, so we invert on the way out.
  module PNG
    extend self

    SIGNATURE = Bytes[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]

    def encode_1bit(pbm_packed : Bytes, width : Int32, height : Int32) : Bytes
      row_bytes = (width + 7) // 8
      raise ArgumentError.new("pbm size mismatch") unless pbm_packed.size == row_bytes * height

      io = IO::Memory.new
      io.write(SIGNATURE)

      # IHDR: width, height, bit_depth=1, color_type=0 (grayscale),
      # compression=0, filter=0, interlace=0.
      ihdr = IO::Memory.new(13)
      ihdr.write_bytes(width.to_u32,  IO::ByteFormat::BigEndian)
      ihdr.write_bytes(height.to_u32, IO::ByteFormat::BigEndian)
      ihdr.write_byte(1_u8)
      ihdr.write_byte(0_u8)
      ihdr.write_byte(0_u8)
      ihdr.write_byte(0_u8)
      ihdr.write_byte(0_u8)
      write_chunk(io, "IHDR", ihdr.to_slice)

      # IDAT: each scanline prefixed with filter byte 0 (None), pixels inverted
      # so PBM's 1-is-black matches PNG grayscale's 0-is-black.
      raw = IO::Memory.new((row_bytes + 1) * height)
      (0...height).each do |y|
        raw.write_byte(0_u8)
        (0...row_bytes).each do |x|
          raw.write_byte((~pbm_packed[y * row_bytes + x]).to_u8)
        end
      end

      compressed = IO::Memory.new
      Compress::Zlib::Writer.open(compressed) { |z| z.write(raw.to_slice) }
      write_chunk(io, "IDAT", compressed.to_slice)

      write_chunk(io, "IEND", Bytes.empty)
      io.to_slice.dup
    end

    private def write_chunk(io : IO, type : String, data : Bytes) : Nil
      io.write_bytes(data.size.to_u32, IO::ByteFormat::BigEndian)
      type_bytes = type.to_slice
      io.write(type_bytes)
      io.write(data)
      crc_io = IO::Memory.new
      crc_io.write(type_bytes)
      crc_io.write(data)
      io.write_bytes(Digest::CRC32.checksum(crc_io.to_slice), IO::ByteFormat::BigEndian)
    end
  end
end
