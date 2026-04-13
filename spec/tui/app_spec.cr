require "../spec_helper"

describe Quartz::TUI::App do
  it "q sets running to false" do
    app = Quartz::TUI::App.new
    app.handle_key(:q)
    app.running?.should be_false
  end

  it "enter updates status when a device is selected" do
    app = Quartz::TUI::App.new
    # Inject a fake device by filling the view directly.
    app.devices.devices << Quartz::Device::DeviceInfo.new(port: "/dev/ttyACM0")
    app.handle_key(:enter)
    app.status.should contain("/dev/ttyACM0")
  end

  it "renders a framed layout into the screen buffer" do
    io_out = IO::Memory.new
    screen = Quartz::TUI::Screen.new(io_out, IO::Memory.new)
    app = Quartz::TUI::App.new(screen)
    app.render
    io_out.to_s.should contain("quartz tui")
    io_out.to_s.should contain("[ ready ]")
  end
end
