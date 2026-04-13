require "option_parser"

module Quartz
  module CLI
    extend self

    SUBCOMMANDS = %w[init connect repl build rpc sim signal tap]

    def run(argv = ARGV)
      if argv.empty?
        print_help(STDOUT)
        return 0
      end

      case argv.first
      when "-v", "--version"
        puts Quartz::VERSION
        return 0
      when "-h", "--help"
        print_help(STDOUT)
        return 0
      end

      sub = argv.shift
      case sub
      when "init"    then cmd_init(argv)
      when "connect" then cmd_connect(argv)
      when "repl"    then cmd_repl(argv)
      when "build", "rpc", "sim", "signal", "tap"
        STDOUT.puts "todo: #{sub}"
        0
      else
        STDERR.puts "quartz: unknown subcommand: #{sub}"
        STDERR.puts "run `quartz --help` for usage"
        1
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
  end
end

