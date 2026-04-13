require "option_parser"

module Quartz
  module CLI
    extend self

    SUBCOMMANDS = %w[init connect repl devices build rpc sim signal tap tui]

    def run(argv = ARGV)
      if early = handle_early_flags(argv)
        return early
      end

      verbosity = Quartz::CLI::Verbose.extract!(argv)
      Quartz::QLog.setup(verbosity)

      if argv.empty?
        print_help(STDOUT)
        return 0
      end

      sub = argv.shift
      case sub
      when "init"    then cmd_init(argv)
      when "connect" then cmd_connect(argv)
      when "repl"    then cmd_repl(argv)
      when "devices" then cmd_devices(argv)
      when "rpc"     then cmd_rpc(argv)
      when "build"   then cmd_build(argv)
      when "signal"  then cmd_signal(argv)
      when "sim"     then cmd_sim(argv)
      when "tui"     then cmd_tui(argv)
      when "tap"
        STDOUT.puts "todo: #{sub}"
        0
      else
        STDERR.puts "quartz: unknown subcommand: #{sub}"
        STDERR.puts "run `quartz --help` for usage"
        1
      end
    end

    # Returns an exit code if argv matches a zero-subcommand top-level flag,
    # otherwise nil (meaning: continue to normal dispatch).
    private def handle_early_flags(argv) : Int32?
      if argv.empty?
        print_help(STDOUT)
        return 0
      end
      case argv.first
      when "--version"
        puts Quartz::VERSION
        0
      when "-h", "--help"
        print_help(STDOUT)
        0
      when "-v"
        if argv.size == 1
          puts Quartz::VERSION
          0
        end
      end
    end

    def print_help(io : IO)
      io.puts "quartz #{Quartz::VERSION} — Crystal dev framework for Flipper Zero"
      io.puts
      io.puts "usage: quartz <subcommand> [options]"
      io.puts
      io.puts "subcommands:"
      SUBCOMMANDS.each { |s| io.puts "  #{s}" }
      io.puts
      io.puts "flags:"
      io.puts "  -v, --version   print version"
      io.puts "  -h, --help      print this help"
    end

    private def cmd_init(argv)
      dir = argv.first? || "."
      STDOUT.puts "init: not yet implemented (would scaffold app at #{dir})"
      0
    end

    private def cmd_connect(argv)
      port = argv.first? || "/dev/ttyACM0"
      STDOUT.puts "connect: not yet implemented (would attach to #{port})"
      0
    end

    private def cmd_repl(argv)
      STDOUT.puts "repl: not yet implemented"
      0
    end

    private def cmd_devices(argv)
      devices = Quartz::Device::Enumerator.list
      if devices.empty?
        STDOUT.puts "no devices found"
        return 0
      end
      port_w = devices.max_of(&.port.size)
      port_w = 4 if port_w < 4
      STDOUT.puts "#{"PORT".ljust(port_w)}  NAME        SERIAL      VARIANT"
      devices.each do |d|
        STDOUT.puts "#{d.port.ljust(port_w)}  #{(d.name || "-").ljust(10)}  #{(d.serial || "-").ljust(10)}  #{d.firmware_variant || "unknown"}"
      end
      0
    rescue ex : NotImplementedError
      STDERR.puts "devices: #{ex.message}"
      2
    end

    private def cmd_signal(argv)
      action = argv.shift?
      path = argv.first?
      unless action && path
        STDERR.puts "signal: usage: quartz signal <info|id> <path>"
        STDERR.puts "  info <path>  — parse a .sub/.nfc/.ir/.ibtn/.rfid file and print fields"
        STDERR.puts "  id   <path>  — print the canonical content id (q1:sha256…)"
        STDERR.puts
        STDERR.puts "note: signal parsers are DATA ONLY. replay/emit is gated for Phase 4."
        return 1
      end
      case action
      when "info" then signal_info(path)
      when "id"   then signal_id(path)
      else
        STDERR.puts "signal: unknown action: #{action}"
        1
      end
    end

    private def signal_info(path : String)
      ext = ::File.extname(path).downcase
      case ext
      when ".sub"
        f = Quartz::Signal::SubGhz.load(path)
        STDOUT.puts "filetype:  #{f.filetype}"
        STDOUT.puts "version:   #{f.version}"
        STDOUT.puts "frequency: #{f.frequency} Hz"
        STDOUT.puts "preset:    #{f.preset || "-"}"
        STDOUT.puts "protocol:  #{f.protocol || "-"}"
        STDOUT.puts "extra:     #{f.extra.size} field(s)"
      when ".nfc"
        f = Quartz::Signal::NFC.load(path)
        STDOUT.puts "filetype:    #{f.filetype}"
        STDOUT.puts "device_type: #{f.device_type}"
        STDOUT.puts "uid:         #{Quartz::Signal::FFF.dump_hex(f.uid)}"
        STDOUT.puts "atqa:        #{f.atqa ? Quartz::Signal::FFF.dump_hex(f.atqa.not_nil!) : "-"}"
        STDOUT.puts "sak:         #{f.sak ? ("%02X" % f.sak.not_nil!) : "-"}"
        STDOUT.puts "blocks:      #{f.blocks.size}"
      when ".ir"
        f = Quartz::Signal::Infrared.load(path)
        STDOUT.puts "filetype: #{f.filetype}"
        STDOUT.puts "signals:  #{f.signals.size}"
        f.signals.each { |s| STDOUT.puts "  - #{s.name} (#{s.type})" }
      when ".ibtn"
        f = Quartz::Signal::IButton.load(path)
        STDOUT.puts "filetype: #{f.filetype}"
        STDOUT.puts "key_type: #{f.key_type}"
        STDOUT.puts "data:     #{Quartz::Signal::FFF.dump_hex(f.data)}"
      when ".rfid"
        f = Quartz::Signal::RFID.load(path)
        STDOUT.puts "filetype: #{f.filetype}"
        STDOUT.puts "key_type: #{f.key_type}"
        STDOUT.puts "data:     #{Quartz::Signal::FFF.dump_hex(f.data)}"
      else
        STDERR.puts "signal: unknown extension: #{ext}"
        return 1
      end
      0
    rescue ex
      STDERR.puts "signal: parse error: #{ex.message}"
      2
    end

    private def signal_id(path : String)
      STDOUT.puts Quartz::Signal::ContentId.of(path)
      0
    rescue ex
      STDERR.puts "signal: #{ex.message}"
      2
    end

    private def cmd_build(argv)
      app_dir = "."
      variant = Quartz::SDK::Variant::Stock
      channel = "release"

      parser = OptionParser.new
      parser.banner = "usage: quartz build [dir] [--variant stock|unleashed|momentum|roguemaster] [--channel release|rc|dev]"
      parser.on("--variant NAME", "firmware variant (default: stock)") do |v|
        variant = Quartz::SDK::Variant.parse(v)
      end
      parser.on("--channel CH", "SDK channel (default: release)") do |c|
        channel = c
      end
      show_help = false
      parser.on("-h", "--help", "show usage") do
        STDOUT.puts parser
        show_help = true
      end
      parser.unknown_args do |positional, _after|
        if first = positional.first?
          app_dir = first
        end
      end
      parser.parse(argv)
      return 0 if show_help

      cache = Quartz::SDK::Cache.new
      begin
        sdk_path = cache.resolve(variant, channel)
        STDOUT.puts "sdk: #{sdk_path}"
      rescue ex : Quartz::SDK::DownloadFailed
        STDERR.puts "sdk: #{ex.message}"
        STDERR.puts "build: continuing — ufbt has its own SDK cache"
      end

      driver = Quartz::Build::Driver.new(app_dir, variant, channel, cache)
      result = driver.compile
      STDOUT.puts "built: #{result.fap_path}"
      0
    rescue ex : Quartz::Build::UfbtMissing
      STDERR.puts "build: #{ex.message}"
      2
    rescue ex : Quartz::Build::Error
      STDERR.puts "build: #{ex.message}"
      1
    rescue ex : Quartz::SDK::Error
      STDERR.puts "sdk: #{ex.message}"
      1
    end

    private def cmd_sim(argv)
      action = argv.shift?
      case action
      when nil, "-h", "--help"
        STDOUT.puts "sim: usage: quartz sim run <path>"
        STDOUT.puts "  run <path>  — (phase 3.1) load and simulate a C FAP on the host"
        STDOUT.puts
        STDOUT.puts "phase 3.0 only ships the Crystal-DSL simulator API."
        STDOUT.puts "see examples/sim-counter for a working host-side app."
        0
      when "run"
        STDOUT.puts "sim: Crystal DSL mode only; C FAP sim coming in phase 3.1"
        STDOUT.puts "see examples/sim-counter for an embeddable host-side app"
        0
      else
        STDERR.puts "sim: unknown action: #{action}"
        1
      end
    end

    private def cmd_tui(argv)
      _ = argv
      Quartz::TUI.launch
    end

    private def cmd_rpc(argv)
      action = argv.shift?
      case action
      when "ping"
        port = argv.first? || Quartz::Serial::DEFAULT_PATH
        debug = ENV["QUARTZ_RPC_DEBUG"]? == "1"
        transport = Quartz::Serial.new(port)
        transport.open
        begin
          # Flipper boots in interactive CLI mode; transition to RPC framing.
          transport.drain(200.milliseconds)
          transport.write("\r".to_slice)
          banner1 = transport.drain(300.milliseconds)
          STDERR.puts "[drain1] #{banner1.size}b" if debug
          transport.write("start_rpc_session\r".to_slice)
          banner2 = transport.drain(1000.milliseconds)
          STDERR.puts "[drain2] #{banner2.size}b" if debug

          client = Quartz::RPC::Client.new(transport)
          echoed = client.ping
          STDOUT.puts echoed.hexstring
          0
        ensure
          transport.close
        end
      else
        STDERR.puts "rpc: usage: quartz rpc ping [port]"
        1
      end
    end
  end
end
