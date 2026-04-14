require "./spec_helper"

describe Quartz::PNG do
  it "emits a valid 1-bit PNG with correct signature and chunks" do
    # 16 bytes/row * 64 rows = 1024 bytes of packed 1bpp pixels.
    packed = Bytes.new(1024, 0_u8)
    png = Quartz::PNG.encode_1bit(packed, 128, 64)

    # Signature
    png[0, 8].should eq Bytes[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]

    # IHDR chunk type at offset 12 (after sig + 4-byte length).
    String.new(png[12, 4]).should eq "IHDR"
    # IDAT chunk exists somewhere after IHDR
    String.new(png).includes?("IDAT").should be_true
    # IEND is the last 4 bytes before the trailing CRC (so type sits at -8..-5).
    String.new(png[png.size - 8, 4]).should eq "IEND"
  end

  it "rejects size mismatch" do
    expect_raises(ArgumentError, /size mismatch/) do
      Quartz::PNG.encode_1bit(Bytes.new(100, 0_u8), 128, 64)
    end
  end
end
