require "../spec_helper"

describe Quartz::TUI::Views::LogView do
  it "ring-buffer retains only the last N lines" do
    backend = Quartz::TUI::Views::LogView::RingBackend.new(capacity: 3)
    log = ::Log.for("quartz.tui.spec")
    ::Log.setup("quartz.tui.spec", ::Log::Severity::Debug, backend)
    5.times { |i| log.info { "msg #{i}" } }
    backend.lines.size.should eq(3)
    backend.lines.last.should contain("msg 4")
    backend.lines.first.should contain("msg 2")
  end

  it "tail returns at most `count` lines" do
    backend = Quartz::TUI::Views::LogView::RingBackend.new(capacity: 100)
    backend.lines << "a"
    backend.lines << "b"
    backend.lines << "c"
    view = Quartz::TUI::Views::LogView.new(backend)
    view.tail(2).should eq(["b", "c"])
    view.tail(10).should eq(["a", "b", "c"])
  end
end
