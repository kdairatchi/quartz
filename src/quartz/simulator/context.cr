module Quartz
  module Simulator
    # Thin accessor bundle passed to Simulator::App blocks. A class (not a
    # struct) so the app can flip `exit!` on the same instance the runtime
    # loop is reading.
    class Context
      getter hal : HAL
      property? exit_requested : Bool = false
      # Monotonic tick counter, bumped once per event-loop iteration.
      property tick : UInt64 = 0_u64

      def initialize(@hal : HAL)
      end

      delegate log, gui, input, notification, storage, subghz, nfc, ir, bt, to: @hal

      def exit! : Nil
        @exit_requested = true
      end
    end
  end
end
