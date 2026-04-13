require "./screen"
require "./views/devices"
require "./views/log"

module Quartz
  module TUI
    # Minimal event-loop app. Two stacked panes:
    #   [title]      row 0
    #   [devices]    rows 1..split
    #   [log tail]   rows split+1..rows-2
    #   [status]     last row
    class App
      TITLE = "quartz tui — q quit · r refresh · ↑/↓ select · enter connect"

      getter screen : Screen
      getter devices : Views::DevicesView
      getter log : Views::LogView
      getter? running : Bool
      getter status : String

      def initialize(@screen : Screen = Screen.new,
                     @devices : Views::DevicesView = Views::DevicesView.new,
                     @log : Views::LogView = Views::LogView.new)
        @running = false
        @status = "ready"
      end

      # One iteration of the render/input loop. Exposed for tests.
      def tick(key : Symbol) : Nil
        handle_key(key)
        render
      end

      def handle_key(key : Symbol) : Nil
        case key
        when :q        then @running = false
        when :up       then devices.move_up
        when :down     then devices.move_down
        when :char_r, :char_R
          devices.refresh
          @status = "refreshed: #{devices.devices.size} device(s)"
        when :enter
          if sel = devices.selected
            @status = "selected #{sel.port}"
          else
            @status = "no device selected"
          end
        when :esc, :timeout
          # ignore
        else
          # swallow other keys silently
        end
      end

      def render : Nil
        sz = screen.size
        rows, cols = sz[:rows], sz[:cols]
        screen.clear
        screen.draw_at(0, 0, fit(TITLE, cols))
        split = (rows - 2) // 2
        split = 3 if split < 3
        devices_rows = split
        log_top = split + 1
        log_rows = rows - log_top - 1
        log_rows = 1 if log_rows < 1
        devices.draw(screen, 1, devices_rows, cols)
        screen.draw_at(log_top, 0, fit("-- log " + "-" * (cols - 7), cols))
        log.render(screen, log_top + 1, log_rows - 1, cols) if log_rows > 1
        screen.draw_at(rows - 1, 0, fit("[ #{@status} ]", cols))
        screen.flush
      end

      # Run the interactive event loop against a real terminal.
      def run : Nil
        @running = true
        devices.refresh
        screen.with_session do
          while @running
            render
            key = screen.read_key
            handle_key(key)
          end
        end
      end

      private def fit(s : String, cols : Int32) : String
        s.size < cols ? s.ljust(cols) : s[0, cols]
      end
    end
  end
end
