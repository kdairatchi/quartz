require "./tui/screen"
require "./tui/views/devices"
require "./tui/views/log"
require "./tui/app"

module Quartz
  # Curses-free terminal UI. Entrypoint: `Quartz::TUI.launch`.
  module TUI
    extend self

    def launch(io_out : IO = STDOUT, io_in : IO = STDIN) : Int32
      {% if flag?(:win32) %}
        raise NotImplementedError.new("Quartz TUI is Unix-only")
      {% end %}
      screen = Screen.new(io_out, io_in)
      log_view = Views::LogView.new
      ::Log.setup("quartz.*", ::Log::Severity::Info, log_view.backend)
      app = App.new(screen, Views::DevicesView.new, log_view)
      app.run
      0
    rescue ex : NotImplementedError
      STDERR.puts "tui: #{ex.message}"
      2
    end
  end
end
