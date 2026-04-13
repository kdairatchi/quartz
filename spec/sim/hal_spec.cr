require "../spec_helper"

describe Quartz::Simulator::HAL do
  describe Quartz::Simulator::Log do
    it "captures messages at each level" do
      log = Quartz::Simulator::Log.new
      log.info("app", "hello")
      log.warn("app", "careful")
      log.error("app", "boom")
      log.entries.size.should eq 3
      log.entries[0].level.should eq Quartz::Simulator::LogLevel::Info
      log.messages.should eq ["hello", "careful", "boom"]
      log.any? { |e| e.message == "boom" }.should be_true
    end
  end

  describe Quartz::Simulator::Notification do
    it "records led, vibro, and speaker events" do
      n = Quartz::Simulator::Notification.new
      n.led(Quartz::Simulator::LedColor::Red, true)
      n.vibro(true)
      n.speaker(440.0_f32, 0.5_f32, 100)
      n.events.size.should eq 3
      n.events[0].as(Quartz::Simulator::LedEvent).color.should eq Quartz::Simulator::LedColor::Red
      n.events[1].as(Quartz::Simulator::VibroEvent).on.should be_true
      n.events[2].as(Quartz::Simulator::SpeakerEvent).duration_ms.should eq 100
    end
  end

  describe Quartz::Simulator::Gui do
    it "draws a pixel and reads it back" do
      g = Quartz::Simulator::Gui.new
      g.get_pixel(5, 5).should be_false
      g.set_pixel(5, 5, true)
      g.get_pixel(5, 5).should be_true
    end

    it "draws a horizontal line" do
      g = Quartz::Simulator::Gui.new
      g.draw_line(0, 10, 10, 10)
      (0..10).all? { |x| g.get_pixel(x, 10) }.should be_true
    end

    it "draws a filled box" do
      g = Quartz::Simulator::Gui.new
      g.draw_box(2, 2, 4, 4)
      g.get_pixel(3, 3).should be_true
      g.get_pixel(5, 5).should be_true
      g.get_pixel(6, 6).should be_false
    end

    it "produces a Flipper-layout screenshot (1024 bytes)" do
      g = Quartz::Simulator::Gui.new
      g.set_pixel(0, 0, true)
      shot = g.screenshot
      shot.size.should eq 128 * 8
      shot[0].should eq 0x01_u8 # bit 0 = top pixel of page 0, col 0
    end

    it "round-trips pixels through screenshot bytes" do
      g = Quartz::Simulator::Gui.new
      g.set_pixel(10, 15, true) # page 1 (y=8..15), bit 7
      shot = g.screenshot
      idx = 1 * 128 + 10
      shot[idx].should eq 0x80_u8
    end

    it "renders PGM text for debugging" do
      g = Quartz::Simulator::Gui.new
      g.draw_str(0, 6, "1")
      pgm = g.screenshot_pgm
      pgm.starts_with?("P2\n128 64\n1\n").should be_true
    end

    it "ignores out-of-bounds writes" do
      g = Quartz::Simulator::Gui.new
      g.set_pixel(-1, -1, true)
      g.set_pixel(200, 200, true)
      g.screenshot.all? { |b| b == 0 }.should be_true
    end
  end

  describe Quartz::Simulator::Input do
    it "queues and pops events FIFO" do
      i = Quartz::Simulator::Input.new
      i.push(Quartz::Simulator::InputType::Press, Quartz::Simulator::InputKey::Ok)
      i.push(Quartz::Simulator::InputType::Press, Quartz::Simulator::InputKey::Back)
      i.size.should eq 2
      i.pop?.not_nil!.key.should eq Quartz::Simulator::InputKey::Ok
      i.pop?.not_nil!.key.should eq Quartz::Simulator::InputKey::Back
      i.empty?.should be_true
      i.pop?.should be_nil
    end
  end

  describe Quartz::Simulator::Storage do
    it "reads and writes strings" do
      s = Quartz::Simulator::Storage.new
      s.write("/ext/apps/config.txt", "hello")
      s.exists?("/ext/apps/config.txt").should be_true
      s.read_string("/ext/apps/config.txt").should eq "hello"
    end

    it "defaults paths under /ext" do
      s = Quartz::Simulator::Storage.new
      s.write("notes.txt", "n")
      s.read_string("/ext/notes.txt").should eq "n"
    end

    it "raises on missing file" do
      s = Quartz::Simulator::Storage.new
      expect_raises(File::NotFoundError) { s.read("/ext/nope") }
    end

    it "lists directory entries" do
      s = Quartz::Simulator::Storage.new
      s.write("/ext/a.txt", "a")
      s.write("/ext/sub/b.txt", "b")
      listing = s.list("/ext")
      listing.should contain("a.txt")
      listing.should contain("sub")
    end

    it "removes files and subtrees" do
      s = Quartz::Simulator::Storage.new
      s.write("/ext/dir/x", "1")
      s.write("/ext/dir/y", "2")
      s.rm("/ext/dir")
      s.exists?("/ext/dir/x").should be_false
    end
  end

  describe "radio stubs" do
    it "records transmit calls without emitting" do
      sub = Quartz::Simulator::Subghz.new
      sub.transmit("0xDEADBEEF", {"freq" => "433920000"})
      sub.calls.size.should eq 1
      sub.calls[0].meta["freq"].should eq "433920000"
    end
  end

  describe Quartz::Simulator::Bt do
    it "enforces pairing state transitions" do
      bt = Quartz::Simulator::Bt.new
      bt.start_advertising
      bt.pair
      bt.connect
      bt.state.should eq Quartz::Simulator::BtState::Connected
      bt.transitions.size.should eq 3
    end

    it "rejects pairing before advertising" do
      bt = Quartz::Simulator::Bt.new
      expect_raises(Exception, /must advertise/) { bt.pair }
    end
  end

  describe Quartz::Simulator::HAL do
    it "exposes all subsystems" do
      hal = Quartz::Simulator::HAL.new
      hal.log.should_not be_nil
      hal.gui.should_not be_nil
      hal.input.should_not be_nil
      hal.notification.should_not be_nil
      hal.storage.should_not be_nil
      hal.subghz.should_not be_nil
      hal.nfc.should_not be_nil
      hal.ir.should_not be_nil
      hal.bt.should_not be_nil
    end
  end
end
