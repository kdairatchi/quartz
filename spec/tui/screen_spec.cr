require "../spec_helper"

describe Quartz::TUI::Screen do
  it "emits alt-screen + hide-cursor on enter" do
    io_out = IO::Memory.new
    input = IO::Memory.new
    screen = Quartz::TUI::Screen.new(io_out, input)
    screen.enter
    screen.alt?.should be_true
    io_out.to_s.should contain(Quartz::TUI::Screen::ENTER_ALT)
    io_out.to_s.should contain(Quartz::TUI::Screen::HIDE_CURSOR)
    screen.leave
    screen.alt?.should be_false
    io_out.to_s.should contain(Quartz::TUI::Screen::LEAVE_ALT)
    io_out.to_s.should contain(Quartz::TUI::Screen::SHOW_CURSOR)
  end

  it "buffers draw_at until flush" do
    io_out = IO::Memory.new
    screen = Quartz::TUI::Screen.new(io_out, IO::Memory.new)
    screen.draw_at(2, 5, "hi")
    io_out.to_s.should eq("")
    screen.flush
    io_out.to_s.should contain("\e[3;6H")
    io_out.to_s.should contain("hi")
  end

  it "returns default size for non-tty out" do
    screen = Quartz::TUI::Screen.new(IO::Memory.new, IO::Memory.new)
    sz = screen.size
    sz[:rows].should eq(Quartz::TUI::Screen::DEFAULT_ROWS)
    sz[:cols].should eq(Quartz::TUI::Screen::DEFAULT_COLS)
  end

  it "read_key maps enter / q / printable" do
    input = IO::Memory.new
    input.write_byte(0x0D_u8)
    input.write_byte(0x71_u8)
    input.write_byte(0x41_u8) # 'A'
    input.rewind
    s = Quartz::TUI::Screen.new(IO::Memory.new, input)
    s.read_key.should eq(:enter)
    s.read_key.should eq(:q)
    s.read_key.should eq(:char_A)
  end

  it "read_key decodes arrow escape sequences" do
    input = IO::Memory.new
    [0x1B, 0x5B, 0x41,
     0x1B, 0x5B, 0x42,
     0x1B, 0x5B, 0x43,
     0x1B, 0x5B, 0x44].each { |b| input.write_byte(b.to_u8) }
    input.rewind
    s = Quartz::TUI::Screen.new(IO::Memory.new, input)
    s.read_key.should eq(:up)
    s.read_key.should eq(:down)
    s.read_key.should eq(:right)
    s.read_key.should eq(:left)
  end

  it "read_key returns :esc on bare escape" do
    input = IO::Memory.new
    input.write_byte(0x1B_u8)
    input.rewind
    s = Quartz::TUI::Screen.new(IO::Memory.new, input)
    s.read_key.should eq(:esc)
  end

  it "read_key returns :timeout when input is empty" do
    s = Quartz::TUI::Screen.new(IO::Memory.new, IO::Memory.new)
    s.read_key.should eq(:timeout)
  end

  it "clear queues clear-screen + home" do
    io_out = IO::Memory.new
    s = Quartz::TUI::Screen.new(io_out, IO::Memory.new)
    s.clear
    s.flush
    io_out.to_s.should contain(Quartz::TUI::Screen::CLEAR_SCREEN)
    io_out.to_s.should contain(Quartz::TUI::Screen::CURSOR_HOME)
  end
end
