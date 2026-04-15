require "./spec_helper"

describe Quartz::PNG do
  it "roundtrips a 16x8 1bpp image through encode + decode_icon" do
    # 16x8, every other column on. Packed MSB-first per row: 0xAA 0xAA per row.
    # PBM-1 packing (1=black) — encoder will invert to PNG-grayscale (0=black).
    row = Bytes[0xAA_u8, 0xAA_u8]
    pbm = Bytes.new(2 * 8) { |i| row[i % 2] }
    png_bytes = Quartz::PNG.encode_1bit(pbm, 16, 8)

    tmp = ::File.tempname("quartz-icon", ".png")
    begin
      ::File.write(tmp, png_bytes)
      w, h, packed = Quartz::PNG.decode_icon(tmp)
      w.should eq 16
      h.should eq 8
      packed.size.should eq 2 * 8
      # encoder inverted bits; decoder thresholds on luma<128 — the *off*
      # columns in the source PBM (0xAA = 10101010) become luminance 255,
      # the *on* columns become 0, so the decoded packed bytes should match
      # the source bit-for-bit.
      packed.each_with_index do |b, i|
        b.should eq row[i % 2]
      end
    ensure
      ::File.delete(tmp) if ::File.exists?(tmp)
    end
  end

  it "rejects non-PNG bytes" do
    expect_raises(Exception, /not a PNG/) do
      Quartz::PNG.decode(Bytes[0, 1, 2, 3, 4, 5, 6, 7])
    end
  end

  it "rejects unsupported color types" do
    # Build a PNG header claiming color_type=3 (palette) — we should refuse it.
    sig = Bytes[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
    io = IO::Memory.new
    io.write(sig)
    io.write_bytes(13_u32, IO::ByteFormat::BigEndian)
    io.write("IHDR".to_slice)
    ihdr_data = Bytes.new(13, 0_u8)
    IO::ByteFormat::BigEndian.encode(8_u32, ihdr_data[0, 4]) # width
    IO::ByteFormat::BigEndian.encode(8_u32, ihdr_data[4, 4]) # height
    ihdr_data[8] = 8_u8  # bit depth
    ihdr_data[9] = 3_u8  # palette
    io.write(ihdr_data)
    io.write_bytes(0_u32, IO::ByteFormat::BigEndian) # bogus crc
    expect_raises(Exception, /color_type 3/) do
      Quartz::PNG.decode(io.to_slice)
    end
  end
end
