require "log"

module Quartz
  module TUI
    module Views
      # In-memory ring buffer log backend + view renderer.
      class LogView
        DEFAULT_CAPACITY = 512

        # Backend that simply appends formatted lines to a ring buffer.
        class RingBackend < ::Log::Backend
          getter lines : Array(String)
          getter capacity : Int32

          def initialize(@capacity : Int32 = DEFAULT_CAPACITY)
            super(::Log::DispatchMode::Sync)
            @lines = [] of String
          end

          def write(entry : ::Log::Entry) : Nil
            line = String.build do |io|
              io << entry.timestamp.to_s("%H:%M:%S") << ' '
              io << entry.severity.label.ljust(5) << ' '
              io << entry.source << " - " << entry.message
            end
            @lines << line
            while @lines.size > @capacity
              @lines.shift
            end
          end

          def clear : Nil
            @lines.clear
          end
        end

        getter backend : RingBackend

        def initialize(@backend : RingBackend = RingBackend.new)
        end

        # Returns the last `count` lines in display order (oldest first).
        def tail(count : Int32) : Array(String)
          return @backend.lines.dup if count >= @backend.lines.size
          @backend.lines.last(count)
        end

        def render(screen, top_row : Int32, rows : Int32, cols : Int32) : Nil
          visible = tail(rows)
          rows.times do |i|
            text = visible[i]? || ""
            screen.draw_at(top_row + i, 0, text.ljust(cols)[0, cols])
          end
        end

        def empty? : Bool
          @backend.lines.empty?
        end

        def size : Int32
          @backend.lines.size
        end
      end
    end
  end
end
