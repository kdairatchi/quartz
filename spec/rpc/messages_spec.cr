require "../spec_helper"

describe Quartz::RPC::System::PingRequest do
  it "roundtrips data bytes" do
    payload = Bytes[0x01, 0x02, 0x03, 0x04]
    encoded = Quartz::RPC::System::PingRequest.new(payload).encode
    decoded = Quartz::RPC::System::PingRequest.decode(encoded)
    decoded.data.should eq(payload)
  end

  it "roundtrips empty data" do
    encoded = Quartz::RPC::System::PingRequest.new.encode
    encoded.size.should eq(0)
    decoded = Quartz::RPC::System::PingRequest.decode(encoded)
    decoded.data.size.should eq(0)
  end
end

describe Quartz::RPC::Main do
  it "roundtrips an envelope with a ping request" do
    payload = Bytes[0xde, 0xad, 0xbe, 0xef]
    main = Quartz::RPC::Main.new(
      command_id: 42_u32,
      has_next: false,
      system_ping_request: Quartz::RPC::System::PingRequest.new(payload)
    )
    decoded = Quartz::RPC::Main.decode(main.encode)
    decoded.command_id.should eq(42_u32)
    decoded.command_status.should eq(Quartz::RPC::CommandStatus::OK)
    decoded.has_next.should be_false
    req = decoded.system_ping_request
    req.should_not be_nil
    req.not_nil!.data.should eq(payload)
    decoded.system_ping_response.should be_nil
  end

  it "roundtrips an envelope with a ping response + error status" do
    main = Quartz::RPC::Main.new(
      command_id: 7_u32,
      command_status: Quartz::RPC::CommandStatus::ERROR_BUSY,
      system_ping_response: Quartz::RPC::System::PingResponse.new(Bytes[0xff])
    )
    decoded = Quartz::RPC::Main.decode(main.encode)
    decoded.command_id.should eq(7_u32)
    decoded.command_status.should eq(Quartz::RPC::CommandStatus::ERROR_BUSY)
    decoded.system_ping_response.not_nil!.data.should eq(Bytes[0xff])
  end
end
