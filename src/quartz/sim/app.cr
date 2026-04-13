module Quartz
  module Simulator
    # A Crystal-DSL app. Not a substitute for compiled C FAPs — this is for
    # sketching app structure (screen flow, storage access, input handling)
    # before translating to C. Phase 3.1 will add a real C FAP loader.
    class App
      alias Handler = Proc(Context, InputEvent?, Nil)

      getter name : String
      @handler : Handler

      def initialize(@name : String, &handler : Context, InputEvent? ->)
        @handler = handler
      end

      # Drive the app until `ctx.exit!` is called or the event queue is
      # drained. The handler is always invoked once with `nil` first — think
      # of that as the FAP's initial render — then once per queued event.
      def run(events : Array(InputEvent) = [] of InputEvent) : Context
        hal = HAL.new
        events.each { |e| hal.input.push(e) }
        ctx = Context.new(hal)

        call(ctx, nil)

        until ctx.exit_requested? || ctx.input.empty?
          ev = ctx.input.pop?
          break if ev.nil?
          call(ctx, ev)
        end

        ctx
      end

      private def call(ctx : Context, event : InputEvent?) : Nil
        @handler.call(ctx, event)
      end
    end
  end
end
