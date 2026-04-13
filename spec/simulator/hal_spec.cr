require "../spec_helper"
require "file_utils"

describe Quartz::Simulator::Gui do
  it "starts with a blank buffer (all zero)" do
    g = Quartz::Simulator::Gui.new
    g.buffer.all? { |b| b == 0_u8 }.should be_true
  end

  it "clear wipes prior drawings" do
    g = Quartz::Simulator::Gui.new
    g.draw_box(0, 0, 10, 10)
    g.clear
    g.buffer.all? { |b| b == 0_u8 }.should be_true
  end

  it "draws a frame outlining but not filling the interior" do
    g = Quartz::Simulator::Gui.new
    g.draw_frame(0, 0, 20, 20)
    g.get_pixel(0, 0).should be_true
    g.get_pixel(19, 0).should be_true
    g.get_pixel(0, 19).should be_true
    g.get_pixel(19, 19).should be_true
    g.get_pixel(10, 10).should be_false
  end

  it "draw_str writes glyph pixels inside the canvas" do
    g = Quartz::Simulator::Gui.new
    g.draw_str(0, 6, "0")
    any_on = (0..6).any? { |y| (0..4).any? { |x| g.get_pixel(x, y) } }
    any_on.should be_true
  end

  it "screenshot is a defensive copy" do
    g = Quartz::Simulator::Gui.new
    shot = g.screenshot
    g.set_pixel(0, 0, true)
    shot[0].should eq 0_u8
  end
end

describe Quartz::Simulator::Input do
  it "supports press_release triple sequence" do
    i = Quartz::Simulator::Input.new
    i.press_release(Quartz::Simulator::InputKey::Ok)
    i.size.should eq 3
    i.pop?.not_nil!.type.should eq Quartz::Simulator::InputType::Press
    i.pop?.not_nil!.type.should eq Quartz::Simulator::InputType::Short
    i.pop?.not_nil!.type.should eq Quartz::Simulator::InputType::Release
  end

  it "supports long_press triple sequence" do
    i = Quartz::Simulator::Input.new
    i.long_press(Quartz::Simulator::InputKey::Back)
    types = [] of Quartz::Simulator::InputType
    while ev = i.pop?
      types << ev.type
    end
    types.should eq [
      Quartz::Simulator::InputType::Press,
      Quartz::Simulator::InputType::Long,
      Quartz::Simulator::InputType::Release,
    ]
  end

  it "accepts all six direction+action keys" do
    i = Quartz::Simulator::Input.new
    [
      Quartz::Simulator::InputKey::Up,
      Quartz::Simulator::InputKey::Down,
      Quartz::Simulator::InputKey::Left,
      Quartz::Simulator::InputKey::Right,
      Quartz::Simulator::InputKey::Ok,
      Quartz::Simulator::InputKey::Back,
    ].each { |k| i.push(Quartz::Simulator::InputType::Press, k) }
    i.size.should eq 6
  end
end

describe Quartz::Simulator::Storage do
  it "round-trips bytes without corruption" do
    s = Quartz::Simulator::Storage.new
    payload = Bytes[0, 1, 2, 253, 254, 255]
    s.write("/ext/b.bin", payload)
    s.read("/ext/b.bin").should eq payload
  end

  it "overwrites existing file content" do
    s = Quartz::Simulator::Storage.new
    s.write("/ext/x", "one")
    s.write("/ext/x", "two")
    s.read_string("/ext/x").should eq "two"
  end

  it "mkdir creates a browsable directory" do
    s = Quartz::Simulator::Storage.new
    s.mkdir("/ext/empty")
    s.exists?("/ext/empty").should be_true
  end

  it "flush_to_tmpdir mirrors files to disk" do
    s = Quartz::Simulator::Storage.new
    s.write("/ext/apps/a.txt", "alpha")
    dir = s.flush_to_tmpdir
    File.read(File.join(dir, "apps/a.txt")).should eq "alpha"
  ensure
    if d = s.try(&.tmpdir)
      begin
        FileUtils.rm_rf(d)
      rescue ex
        STDERR.puts "tmpdir cleanup failed: #{ex.message}"
      end
    end
  end
end

describe "Simulator radio stubs never emit" do
  it "Subghz only records" do
    s = Quartz::Simulator::Subghz.new
    s.transmit(Bytes[0xDE, 0xAD])
    s.calls.size.should eq 1
    s.clear
    s.calls.empty?.should be_true
  end

  it "Nfc only records" do
    n = Quartz::Simulator::Nfc.new
    n.transmit("uid")
    n.calls.size.should eq 1
  end

  it "Ir only records" do
    ir = Quartz::Simulator::Ir.new
    ir.transmit("0xFF")
    ir.calls.size.should eq 1
  end
end

describe Quartz::Simulator::Bt do
  it "transitions Off -> Advertising -> Paired -> Connected" do
    bt = Quartz::Simulator::Bt.new
    bt.state.should eq Quartz::Simulator::BtState::Off
    bt.start_advertising
    bt.state.should eq Quartz::Simulator::BtState::Advertising
    bt.pair
    bt.connect
    bt.state.should eq Quartz::Simulator::BtState::Connected
  end

  it "stop forces Off regardless of prior state" do
    bt = Quartz::Simulator::Bt.new
    bt.start_advertising
    bt.stop
    bt.state.should eq Quartz::Simulator::BtState::Off
  end
end

describe Quartz::Simulator::Notification do
  it "clears recorded events" do
    n = Quartz::Simulator::Notification.new
    n.vibro(true)
    n.clear
    n.events.empty?.should be_true
  end
end
