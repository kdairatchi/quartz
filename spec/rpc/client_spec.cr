require "../spec_helper"

describe Quartz::RPC::Client do
  it "decodes a canned ping response over Sim transport" do
    sim = Quartz::Sim.new
    sim.open

    echoed = Bytes[0xca, 0xfe, 0xba, 0xbe]
    canned = Quartz::RPC::Main.new(
      command_id: 1_u32,
      system_ping_response: Quartz::RPC::System::PingResponse.new(echoed)
    ).encode
    Quartz::RPC::Frame.write(sim, canned)

    client = Quartz::RPC::Client.new(sim)
    result = client.ping(Bytes[0x11, 0x22])
    result.should eq(echoed)
  end

  it "raises on non-OK status" do
    sim = Quartz::Sim.new
    sim.open

    canned = Quartz::RPC::Main.new(
      command_id: 1_u32,
      command_status: Quartz::RPC::CommandStatus::ERROR_BUSY,
      system_ping_response: Quartz::RPC::System::PingResponse.new(Bytes.empty)
    ).encode
    Quartz::RPC::Frame.write(sim, canned)

    client = Quartz::RPC::Client.new(sim)
    expect_raises(Quartz::RPC::Error) { client.ping(Bytes[0x01]) }
  end
end
