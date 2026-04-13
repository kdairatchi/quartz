require "../spec_helper"
require "../../examples/sim-counter/main"

describe Quartz::Simulator::App do
  it "runs the initial render once with no events" do
    render_count = 0
    app = Quartz::Simulator::App.new("noop") do |_ctx, event|
      render_count += 1 if event.nil?
    end
    app.run
    render_count.should eq 1
  end

  it "drives events until the queue drains" do
    seen = [] of Quartz::Simulator::InputKey
    app = Quartz::Simulator::App.new("probe") do |_ctx, event|
      seen << event.key if event
    end
    app.run([
      Quartz::Simulator::InputEvent.new(Quartz::Simulator::InputType::Press, Quartz::Simulator::InputKey::Up),
      Quartz::Simulator::InputEvent.new(Quartz::Simulator::InputType::Press, Quartz::Simulator::InputKey::Down),
    ])
    seen.should eq [Quartz::Simulator::InputKey::Up, Quartz::Simulator::InputKey::Down]
  end

  it "stops immediately when ctx.exit! is called" do
    calls = 0
    app = Quartz::Simulator::App.new("quitter") do |ctx, _event|
      calls += 1
      ctx.exit!
    end
    app.run([
      Quartz::Simulator::InputEvent.new(Quartz::Simulator::InputType::Press, Quartz::Simulator::InputKey::Ok),
      Quartz::Simulator::InputEvent.new(Quartz::Simulator::InputType::Press, Quartz::Simulator::InputKey::Ok),
    ])
    # initial render exits → no events consumed
    calls.should eq 1
  end
end

describe "sim-counter example" do
  it "counts Ok presses and exits on Back" do
    events = [
      Quartz::Simulator::InputEvent.new(Quartz::Simulator::InputType::Press, Quartz::Simulator::InputKey::Ok),
      Quartz::Simulator::InputEvent.new(Quartz::Simulator::InputType::Press, Quartz::Simulator::InputKey::Ok),
      Quartz::Simulator::InputEvent.new(Quartz::Simulator::InputType::Press, Quartz::Simulator::InputKey::Ok),
      Quartz::Simulator::InputEvent.new(Quartz::Simulator::InputType::Press, Quartz::Simulator::InputKey::Back),
    ]
    ctx = SimCounter.build.run(events)
    ctx.exit_requested?.should be_true
    # one log per Ok press, plus exit log
    ctx.log.entries.size.should eq 4
    ctx.log.entries.last.message.should contain("exit at count=3")
    # green LED pulsed on each Ok
    led_events = ctx.notification.events.select(Quartz::Simulator::LedEvent)
    led_events.size.should eq 3
  end

  it "renders the count onto the canvas" do
    ctx = SimCounter.build.run([
      Quartz::Simulator::InputEvent.new(Quartz::Simulator::InputType::Press, Quartz::Simulator::InputKey::Ok),
      Quartz::Simulator::InputEvent.new(Quartz::Simulator::InputType::Press, Quartz::Simulator::InputKey::Back),
    ])
    shot = ctx.gui.screenshot
    # frame pixel at (0,0) should be on
    ctx.gui.get_pixel(0, 0).should be_true
    shot.size.should eq 1024
  end
end
