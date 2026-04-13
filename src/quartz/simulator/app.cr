module Quartz
  module Simulator
    # Event-driven DSL for host-side FAP sketches.
    #
    #   App.new("name") { |ctx, event| ... }      # legacy single-handler form
    #   App.new(ctx) do                            # DSL form
    #     on_input { |ev| ... }
    #     on_tick  { |n| ... }
    #     run(max_ticks: 100)
    #   end
    class App
      alias LegacyHandler = Proc(Context, InputEvent?, Nil)
      alias InputHandler = Proc(InputEvent, Nil)
      alias TickHandler = Proc(UInt64, Nil)

      getter name : String
      @legacy : LegacyHandler?
      @on_input : InputHandler?
      @on_tick : TickHandler?
      @ctx : Context?

      def initialize(@name : String, &handler : Context, InputEvent? ->)
        @legacy = handler
      end

      # DSL ctor: @ctx is the same instance the handlers see, so ctx.exit!
      # from inside a closure terminates the loop cleanly. Crystal forbids
      # blocks on `initialize`, so we route through `self.new(ctx) { ... }`.
      protected def initialize(@ctx : Context, @name : String = "app")
      end

      def self.new(ctx : Context, name : String = "app", &) : App
        app = new(ctx, name)
        with app yield app
        app
      end

      def on_input(&block : InputEvent ->) : Nil
        @on_input = block
      end

      def on_tick(&block : UInt64 ->) : Nil
        @on_tick = block
      end

      # DSL run: requires a Context bound via the DSL ctor. Keyword-only to
      # keep the legacy `run(events)` form unambiguous.
      def run(*, max_ticks : Int32) : Context
        ctx = @ctx || raise "simulator: run(max_ticks:) requires DSL ctor with Context"
        loop_body(ctx, max_ticks)
        ctx
      end

      # Legacy run: fresh HAL+Context, drives the stored handler.
      def run(events : Array(InputEvent) = [] of InputEvent) : Context
        hal = HAL.new
        events.each { |e| hal.input.push(e) }
        ctx = Context.new(hal)

        if legacy = @legacy
          legacy.call(ctx, nil)
          until ctx.exit_requested? || ctx.input.empty?
            ev = ctx.input.pop?
            break if ev.nil?
            legacy.call(ctx, ev)
          end
        else
          loop_body(ctx, 1000)
        end

        ctx
      end

      private def loop_body(ctx : Context, max_ticks : Int32) : Nil
        input_h = @on_input
        tick_h = @on_tick
        while ctx.tick < max_ticks.to_u64
          break if ctx.exit_requested?
          ev = ctx.input.pop?
          if ev && (h = input_h)
            h.call(ev)
          end
          if th = tick_h
            th.call(ctx.tick)
          elsif ev.nil?
            break
          end
          ctx.tick += 1
        end
      end
    end
  end
end
