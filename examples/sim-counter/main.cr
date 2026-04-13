require "../../src/quartz"

# A counter app written against the host-side simulator. Sketches a common
# FAP shape: init render → respond to input → redraw → exit on Back.
#
# Run specs against it: `crystal spec spec/sim/app_spec.cr`.
module SimCounter
  extend self

  def build : Quartz::Simulator::App
    count = 0

    Quartz::Simulator::App.new("counter") do |ctx, event|
      if event.nil?
        # initial render
        render(ctx, count)
      else
        case {event.type, event.key}
        when {Quartz::Simulator::InputType::Press, Quartz::Simulator::InputKey::Ok}
          count += 1
          ctx.notification.led(Quartz::Simulator::LedColor::Green, true)
          render(ctx, count)
          ctx.log.info("counter", "count=#{count}")
        when {Quartz::Simulator::InputType::Press, Quartz::Simulator::InputKey::Back}
          ctx.log.info("counter", "exit at count=#{count}")
          ctx.exit!
        end
      end
    end
  end

  private def render(ctx : Quartz::Simulator::Context, count : Int32) : Nil
    ctx.gui.clear
    ctx.gui.draw_frame(0, 0, 128, 64)
    ctx.gui.draw_str(8, 20, "COUNT:")
    ctx.gui.draw_str(60, 20, count.to_s)
  end
end

# Allow `crystal run examples/sim-counter/main.cr` to drive a tiny demo.
if PROGRAM_NAME.includes?("sim-counter")
  events = [
    Quartz::Simulator::InputEvent.new(Quartz::Simulator::InputType::Press, Quartz::Simulator::InputKey::Ok),
    Quartz::Simulator::InputEvent.new(Quartz::Simulator::InputType::Press, Quartz::Simulator::InputKey::Ok),
    Quartz::Simulator::InputEvent.new(Quartz::Simulator::InputType::Press, Quartz::Simulator::InputKey::Back),
  ]
  ctx = SimCounter.build.run(events)
  puts "final log:"
  ctx.log.entries.each { |e| puts "  [#{e.level}] #{e.tag}: #{e.message}" }
end
