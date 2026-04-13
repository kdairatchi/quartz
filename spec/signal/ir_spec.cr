require "./spec_helper"

private FIX = File.expand_path("../fixtures/ir", __DIR__)

describe Quartz::Signal::Infrared do
  it "parses mixed parsed/raw IR signals" do
    f = Quartz::Signal::Infrared.load(File.join(FIX, "synthetic_tv.ir"))
    f.signals.size.should eq 3
    f.signals[0].name.should eq "Power"
    f.signals[0].type.should eq "parsed"
    f.signals[0]["protocol"].should eq "NECext"
    f.signals[2].type.should eq "raw"
    f.signals[2]["frequency"].should eq "38000"
  end

  it "round-trips IR file" do
    f = Quartz::Signal::Infrared.load(File.join(FIX, "synthetic_tv.ir"))
    reparsed = Quartz::Signal::Infrared.parse(f.dump)
    reparsed.signals.map(&.name).should eq f.signals.map(&.name)
    reparsed.signals.map(&.type).should eq f.signals.map(&.type)
    reparsed.signals[0].fields.should eq f.signals[0].fields
  end
end
