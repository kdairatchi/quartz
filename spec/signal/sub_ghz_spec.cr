require "./spec_helper"

private FIX = File.expand_path("../fixtures/sub_ghz", __DIR__)

describe Quartz::Signal::SubGhz do
  it "parses a Princeton .sub fixture" do
    f = Quartz::Signal::SubGhz.load(File.join(FIX, "synthetic_princeton.sub"))
    f.filetype.should eq "Flipper SubGhz Key File"
    f.version.should eq "1"
    f.frequency.should eq 433_920_000_u32
    f.preset.should eq "FuriHalSubGhzPresetOok650Async"
    f.protocol.should eq "Princeton"
    f.extra.find { |(k, _)| k == "Key" }.not_nil![1].should contain("AB CD EF")
  end

  it "round-trips RAW .sub without losing fields" do
    path = File.join(FIX, "synthetic_raw.sub")
    f = Quartz::Signal::SubGhz.load(path)
    reparsed = Quartz::Signal::SubGhz.parse(f.dump)
    reparsed.filetype.should eq f.filetype
    reparsed.frequency.should eq f.frequency
    reparsed.protocol.should eq f.protocol
    reparsed.extra.should eq f.extra
  end

  it "rejects files without a Filetype header" do
    expect_raises(Quartz::Signal::FFF::ParseError) do
      Quartz::Signal::SubGhz.parse("Version: 1\nFrequency: 433920000\n")
    end
  end
end
