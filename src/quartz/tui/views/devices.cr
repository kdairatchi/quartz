require "../../device/enumerator"

module Quartz
  module TUI
    module Views
      class DevicesView
        getter devices : Array(Quartz::Device::DeviceInfo)
        getter cursor : Int32
        getter error : String?

        def initialize
          @devices = [] of Quartz::Device::DeviceInfo
          @cursor = 0
          @error = nil
        end

        def refresh : Nil
          @error = nil
          @devices = Quartz::Device::Enumerator.list
          @cursor = 0 if @cursor >= @devices.size
          @cursor = 0 if @cursor < 0
        rescue ex : NotImplementedError
          @error = ex.message || "not implemented"
          @devices = [] of Quartz::Device::DeviceInfo
        end

        def move_up : Nil
          return if @devices.empty?
          @cursor = (@cursor - 1) % @devices.size
          @cursor += @devices.size if @cursor < 0
        end

        def move_down : Nil
          return if @devices.empty?
          @cursor = (@cursor + 1) % @devices.size
        end

        def selected : Quartz::Device::DeviceInfo?
          @devices[@cursor]?
        end

        # Returns the lines to draw, padded/truncated to `cols`.
        def render_lines(cols : Int32) : Array(String)
          lines = [] of String
          header = "  #{"PORT".ljust(24)}  #{"NAME".ljust(12)}  #{"STATUS"}"
          lines << fit(header, cols)
          lines << fit("  " + "-" * (cols - 2), cols)
          if err = @error
            lines << fit("  error: #{err}", cols)
            return lines
          end
          if @devices.empty?
            lines << fit("  (no devices — press r to refresh)", cols)
            return lines
          end
          @devices.each_with_index do |d, i|
            marker = i == @cursor ? "> " : "  "
            status = connect_status(d)
            row = "#{marker}#{d.port.ljust(24)}  #{(d.name || "-").ljust(12)}  #{status}"
            lines << fit(row, cols)
          end
          lines
        end

        def draw(screen, top_row : Int32, rows : Int32, cols : Int32) : Nil
          lines = render_lines(cols)
          rows.times do |i|
            text = lines[i]? || " " * cols
            screen.draw_at(top_row + i, 0, text)
          end
        end

        private def connect_status(d : Quartz::Device::DeviceInfo) : String
          File.exists?(d.port) ? "present" : "missing"
        rescue
          "unknown"
        end

        private def fit(s : String, cols : Int32) : String
          return s.ljust(cols) if s.size < cols
          s[0, cols]
        end
      end
    end
  end
end
