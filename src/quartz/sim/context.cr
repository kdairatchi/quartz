module Quartz
  module Simulator
    # Thin accessor bundle passed to Sim::App blocks. A class (not a struct)
    # so the app can flip `exit!` on the same instance the runtime loop is
    # reading. Eventually this mirrors the struct-of-pointers we'd hand a
    # real FAP; for now, ergonomics wins.
    class Context
      getter hal : HAL
      property? exit_requested : Bool = false

      def initialize(@hal : HAL)
      end

      delegate log, gui, input, notification, storage, subghz, nfc, ir, bt, to: @hal

      def exit! : Nil
        @exit_requested = true
      end
    end
  end
end
