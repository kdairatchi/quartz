require "../spec_helper"

describe Quartz::Simulator::App do
  it "DSL form fires on_tick each iteration up to max_ticks" do
    hal = Quartz::Simulator::HAL.new
    ctx = Quartz::Simulator::Context.new(hal)
    ticks = [] of UInt64
    Quartz::Simulator::App.new(ctx) do
      on_tick { |n| ticks << n }
      run(max_ticks: 5)
    end
    ticks.should eq [0_u64, 1_u64, 2_u64, 3_u64, 4_u64]
    ctx.tick.should eq 5_u64
  end

  it "DSL form dispatches queued input events to on_input" do
    hal = Quartz::Simulator::HAL.new
    hal.input.push(Quartz::Simulator::InputType::Press, Quartz::Simulator::InputKey::Up)
    hal.input.push(Quartz::Simulator::InputType::Press, Quartz::Simulator::InputKey::Down)
    ctx = Quartz::Simulator::Context.new(hal)
    seen = [] of Quartz::Simulator::InputKey
    Quartz::Simulator::App.new(ctx) do
      on_input { |ev| seen << ev.key }
      on_tick { |_n| }
      run(max_ticks: 10)
    end
    seen.should eq [Quartz::Simulator::InputKey::Up, Quartz::Simulator::InputKey::Down]
  end

  it "ctx.exit! terminates the loop" do
    hal = Quartz::Simulator::HAL.new
    ctx = Quartz::Simulator::Context.new(hal)
    count = 0
    Quartz::Simulator::App.new(ctx) do
      on_tick do |_n|
        count += 1
        ctx.exit! if count == 3
      end
      run(max_ticks: 100)
    end
    count.should eq 3
    ctx.exit_requested?.should be_true
  end

  it "without on_tick, DSL loop exits when input drains" do
    hal = Quartz::Simulator::HAL.new
    hal.input.push(Quartz::Simulator::InputType::Press, Quartz::Simulator::InputKey::Ok)
    ctx = Quartz::Simulator::Context.new(hal)
    seen = 0
    Quartz::Simulator::App.new(ctx) do
      on_input { |_ev| seen += 1 }
      run(max_ticks: 100)
    end
    seen.should eq 1
    ctx.tick.should be < 100_u64
  end

  it "DSL run without a DSL-bound context raises" do
    expect_raises(Exception, /requires DSL ctor/) do
      Quartz::Simulator::App.new("legacy") { |_c, _e| }.run(max_ticks: 5)
    end
  end

  it "tick counter increments monotonically across iterations" do
    hal = Quartz::Simulator::HAL.new
    ctx = Quartz::Simulator::Context.new(hal)
    last = -1_i64
    ok = true
    Quartz::Simulator::App.new(ctx) do
      on_tick do |n|
        ok = false if n.to_i64 <= last
        last = n.to_i64
      end
      run(max_ticks: 8)
    end
    ok.should be_true
    last.should eq 7
  end
end
