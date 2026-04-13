require "../spec_helper"
require "../../src/quartz/rpc/frame"

describe Quartz::RPC::Frame do
  it "round-trips a short payload through Sim" do
    sim = Quartz::Sim.new
    sim.open
    payload = Bytes[0xde, 0xad, 0xbe, 0xef]
    Quartz::RPC::Frame.write(sim, payload)
    Quartz::RPC::Frame.read(sim).should eq payload
  end

  it "round-trips an empty payload" do
    sim = Quartz::Sim.new
    sim.open
    Quartz::RPC::Frame.write(sim, Bytes.empty)
    Quartz::RPC::Frame.read(sim).should eq Bytes.empty
  end

  it "round-trips a payload larger than 127 bytes (multi-byte varint)" do
    sim = Quartz::Sim.new
    sim.open
    payload = Bytes.new(300) { |i| (i & 0xff).to_u8 }
    Quartz::RPC::Frame.write(sim, payload)
    Quartz::RPC::Frame.read(sim).should eq payload
  end

  it "round-trips two frames back-to-back" do
    sim = Quartz::Sim.new
    sim.open
    a = Bytes[1, 2, 3]
    b = Bytes[9, 8, 7, 6, 5]
    Quartz::RPC::Frame.write(sim, a)
    Quartz::RPC::Frame.write(sim, b)
    Quartz::RPC::Frame.read(sim).should eq a
    Quartz::RPC::Frame.read(sim).should eq b
  end
end
