require "../spec_helper"
require "../../src/quartz/rpc/varint"

describe Quartz::RPC::Varint do
  it "encodes 0 as single zero byte" do
    Quartz::RPC::Varint.encode(0_u64).should eq Bytes[0x00]
  end

  it "encodes 127 as single byte" do
    Quartz::RPC::Varint.encode(127_u64).should eq Bytes[0x7f]
  end

  it "encodes 128 as two bytes" do
    Quartz::RPC::Varint.encode(128_u64).should eq Bytes[0x80, 0x01]
  end

  it "encodes 16384 as three bytes" do
    Quartz::RPC::Varint.encode(16384_u64).should eq Bytes[0x80, 0x80, 0x01]
  end

  it "round-trips boundary values" do
    [0_u64, 1_u64, 127_u64, 128_u64, 16383_u64, 16384_u64,
     UInt32::MAX.to_u64, UInt64::MAX].each do |v|
      bytes = Quartz::RPC::Varint.encode(v)
      decoded, consumed = Quartz::RPC::Varint.decode(bytes)
      decoded.should eq v
      consumed.should eq bytes.size
    end
  end

  it "raises on truncated input" do
    expect_raises(IO::EOFError) do
      Quartz::RPC::Varint.decode(Bytes[0x80])
    end
  end
end
