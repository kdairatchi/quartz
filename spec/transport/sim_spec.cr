require "../spec_helper"

describe Quartz::Sim do
  it "round-trips write then read" do
    s = Quartz::Sim.new
    s.open
    payload = Bytes[0x01, 0x02, 0x03, 0x04]
    s.write(payload)
    s.read(4).should eq payload
    s.close
  end

  it "raises when not open" do
    s = Quartz::Sim.new
    expect_raises(IO::Error) { s.write(Bytes[0]) }
  end
end
