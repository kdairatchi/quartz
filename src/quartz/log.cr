require "log"

module Quartz
  module QLog
    extend self

    LEVELS = {
      "debug" => ::Log::Severity::Debug,
      "info"  => ::Log::Severity::Info,
      "warn"  => ::Log::Severity::Warn,
      "error" => ::Log::Severity::Error,
    }

    # Maps -v count (0..3+) to severity
    def verbosity_to_level(count : Int32) : ::Log::Severity
      case count
      when 0 then ::Log::Severity::Info
      when 1 then ::Log::Severity::Info
      when 2 then ::Log::Severity::Debug
      else        ::Log::Severity::Trace
      end
    end

    def parse_env_level(value : String?) : ::Log::Severity?
      return nil if value.nil?
      LEVELS[value.downcase]?
    end

    def setup(verbosity : Int32 = 0, io : IO = STDERR) : Nil
      level = parse_env_level(ENV["QUARTZ_LOG"]?)
      # CLI verbosity overrides env when > 0
      level = verbosity_to_level(verbosity) if verbosity > 0
      level ||= ::Log::Severity::Info

      tty = io.is_a?(IO::FileDescriptor) && io.as(IO::FileDescriptor).tty?
      backend = ::Log::IOBackend.new(io: io, formatter: tty ? COLOR_FORMAT : PLAIN_FORMAT, dispatcher: ::Log::DispatchMode::Sync)
      ::Log.setup("quartz.*", level, backend)
    end

    PLAIN_FORMAT = ::Log::Formatter.new do |entry, io|
      io << entry.timestamp.to_rfc3339 << ' '
      io << entry.severity.label.ljust(5) << ' '
      io << entry.source << " - " << entry.message
      if ex = entry.exception
        io << ' ' << ex.class << ": " << ex.message
      end
    end

    COLOR_FORMAT = ::Log::Formatter.new do |entry, io|
      color = case entry.severity
              when .trace? then "\e[90m"
              when .debug? then "\e[36m"
              when .info?  then "\e[32m"
              when .warn?  then "\e[33m"
              when .error? then "\e[31m"
              when .fatal? then "\e[35m"
              else              "\e[0m"
              end
      io << "\e[90m" << entry.timestamp.to_rfc3339 << "\e[0m "
      io << color << entry.severity.label.ljust(5) << "\e[0m "
      io << "\e[90m" << entry.source << "\e[0m - " << entry.message
      if ex = entry.exception
        io << ' ' << ex.class << ": " << ex.message
      end
    end
  end

  Log = ::Log.for("quartz")
end
