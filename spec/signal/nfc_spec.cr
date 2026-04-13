require "./spec_helper"

private FIX = File.expand_path("../fixtures/nfc", __DIR__)

describe Quartz::Signal::NFC do
  it "parses a Mifare Classic .nfc fixture" do
    f = Quartz::Signal::NFC.load(File.join(FIX, "synthetic_mifare_classic.nfc"))
    f.device_type.should eq "Mifare Classic"
    f.uid.should eq Bytes[0xDE, 0xAD, 0xBE, 0xEF]
    f.atqa.should eq Bytes[0x00, 0x04]
    f.sak.should eq 0x08_u8
    f.blocks.size.should eq 2
    f.blocks[0][0].should eq 0xDE_u8
  end

  it "round-trips NFC dump" do
    path = File.join(FIX, "synthetic_mifare_classic.nfc")
    f = Quartz::Signal::NFC.load(path)
    reparsed = Quartz::Signal::NFC.parse(f.dump)
    reparsed.uid.should eq f.uid
    reparsed.sak.should eq f.sak
    reparsed.blocks.should eq f.blocks
  end
end
