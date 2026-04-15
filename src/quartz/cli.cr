require "option_parser"

module Quartz
  module CLI
    extend self

    SUBCOMMANDS = %w[init connect repl devices build rpc sim signal tap tui macro agent plugins]

    SUB_HELP = {
      "init"    => "scaffold a new Crystal FAP project",
      "connect" => "attach to a Flipper over serial",
      "repl"    => "interactive Flipper CLI shell",
      "devices" => "list attached Flipper devices",
      "build"   => "compile a FAP via ufbt",
      "rpc"     => "speak protobuf RPC to a Flipper (ping)",
      "sim"     => "host-side simulator (Crystal DSL, phase 3.0)",
      "signal"  => "parse .sub/.nfc/.ir/.ibtn/.rfid files",
      "tap"     => "passive signal capture (todo)",
      "tui"     => "launch the terminal UI",
      "macro"   => "record / replay RPC action sequences (YAML addons)",
      "agent"   => "LLM agent that drives the Flipper toward a goal (ollama/claude)",
      "plugins" => "manage YAML plugins in ~/.quartz/plugins (list/install/uninstall)",
    }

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
      if sub == "help"
        target = argv.first?
        return print_sub_help(target) if target
        print_help(STDOUT)
        return 0
      end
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
      when "macro"   then cmd_macro(argv)
      when "agent"   then cmd_agent(argv)
      when "plugins" then cmd_plugins(argv)
      when "tap"
        STDOUT.puts "todo: #{sub}"
        0
      else
        # Plugin dispatch: does any installed plugin own this subcommand?
        manifests = Quartz::Plugin.load_all
        if hit = Quartz::Plugin.find_command(manifests, sub)
          run_plugin_command(hit[0], hit[1], argv)
        else
          STDERR.puts "quartz: unknown subcommand: #{sub}"
          STDERR.puts "run `quartz --help` for usage"
          1
        end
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
      w = SUBCOMMANDS.max_of(&.size)
      SUBCOMMANDS.each { |s| io.puts "  #{s.ljust(w)}  #{SUB_HELP[s]? || ""}" }
      io.puts
      io.puts "flags:"
      io.puts "  -v, --version   print version"
      io.puts "  -h, --help      print this help"
      io.puts
      io.puts "run `quartz help <subcommand>` or `quartz <subcommand> --help` for details"
    end

    private def print_sub_help(sub : String) : Int32
      unless SUBCOMMANDS.includes?(sub)
        STDERR.puts "quartz: unknown subcommand: #{sub}"
        return 1
      end
      case sub
      when "rpc"
        STDOUT.puts "usage: quartz rpc ping [port]"
        STDOUT.puts
        STDOUT.puts "  ping [port]   send an RPC ping and print the echoed payload"
        STDOUT.puts "                default port: #{Quartz::Serial::DEFAULT_PATH}"
        STDOUT.puts
        STDOUT.puts "env:"
        STDOUT.puts "  QUARTZ_RPC_DEBUG=1   print drain/wire bytes to stderr"
        STDOUT.puts
        STDOUT.puts "troubleshooting:"
        STDOUT.puts "  - no /dev/ttyACM0? in WSL, run on the Windows host:"
        STDOUT.puts "      usbipd bind --busid <id> --force"
        STDOUT.puts "      usbipd attach --wsl --busid <id>"
        STDOUT.puts "  - permission denied? `sudo chmod 666 /dev/ttyACM0` or add user to dialout"
      when "signal"
        STDOUT.puts "usage: quartz signal <info|id> <path>"
        STDOUT.puts "  info <path>  parse a .sub/.nfc/.ir/.ibtn/.rfid and print fields"
        STDOUT.puts "  id   <path>  print the canonical content id (q1:sha256…)"
        STDOUT.puts
        STDOUT.puts "note: signal parsers are DATA ONLY. replay/emit is gated for Phase 4."
      when "build"
        STDOUT.puts "usage: quartz build [dir] [--variant NAME] [--channel CH]"
        STDOUT.puts "  --variant  stock|unleashed|momentum|roguemaster (default: stock)"
        STDOUT.puts "  --channel  release|rc|dev (default: release)"
      when "sim"
        STDOUT.puts "usage: quartz sim run <path>"
        STDOUT.puts "  run <path>   (phase 3.1) load and simulate a C FAP on the host"
        STDOUT.puts
        STDOUT.puts "phase 3.0 ships the Crystal-DSL simulator API only."
        STDOUT.puts "see examples/sim-counter for a working host-side app."
      when "devices"
        STDOUT.puts "usage: quartz devices"
        STDOUT.puts "  list attached Flipper devices (USB serial enumeration)"
      when "connect"
        STDOUT.puts "usage: quartz connect [port]   (default: /dev/ttyACM0)"
      when "init"
        STDOUT.puts "usage: quartz init [dir]   (default: .)"
      when "tui"
        STDOUT.puts "usage: quartz tui   launch the terminal UI"
      when "repl"
        STDOUT.puts "usage: quartz repl   interactive Flipper CLI (not yet implemented)"
      when "tap"
        STDOUT.puts "usage: quartz tap    passive signal capture (not yet implemented)"
      end
      0
    end

    private def help_requested?(argv) : Bool
      argv.any? { |a| a == "-h" || a == "--help" }
    end

    private def cmd_init(argv)
      return print_sub_help("init") if help_requested?(argv)
      dir = argv.first? || "."
      Dir.mkdir_p(dir)
      abs = ::File.expand_path(dir)
      appid = ::File.basename(abs).gsub(/[^a-z0-9_]/i, "_").downcase
      appid = "quartz_app" if appid.empty?
      name = appid.split('_').map(&.capitalize).join(' ')

      fam_path = ::File.join(dir, "application.fam")
      main_path = ::File.join(dir, "main.c")
      readme_path = ::File.join(dir, "README.md")

      if ::File.exists?(fam_path)
        STDERR.puts "init: refusing to overwrite #{fam_path}"
        return 1
      end

      ::File.write(fam_path, <<-FAM)
      App(
          appid="#{appid}",
          name="#{name}",
          apptype=FlipperAppType.EXTERNAL,
          entry_point="#{appid}_main",
          stack_size=1 * 1024,
          fap_category="Misc",
          fap_icon_assets="",
          fap_author="kdairatchi",
          fap_version="0.1",
          fap_description="Scaffolded by quartz init.",
      )
      FAM

      ::File.write(main_path, <<-C)
      #include <furi.h>
      #include <gui/gui.h>
      #include <input/input.h>

      typedef struct {
          FuriMessageQueue* input_queue;
      } #{name.gsub(' ', "")}App;

      static void app_draw(Canvas* canvas, void* ctx) {
          UNUSED(ctx);
          canvas_clear(canvas);
          canvas_set_font(canvas, FontPrimary);
          canvas_draw_str_aligned(canvas, 64, 24, AlignCenter, AlignCenter, "#{name}");
          canvas_set_font(canvas, FontSecondary);
          canvas_draw_str_aligned(canvas, 64, 44, AlignCenter, AlignCenter, "press back to exit");
      }

      static void app_input(InputEvent* event, void* ctx) {
          FuriMessageQueue* q = ((#{name.gsub(' ', "")}App*)ctx)->input_queue;
          furi_message_queue_put(q, event, FuriWaitForever);
      }

      int32_t #{appid}_main(void* p) {
          UNUSED(p);
          #{name.gsub(' ', "")}App app = { .input_queue = furi_message_queue_alloc(8, sizeof(InputEvent)) };
          ViewPort* vp = view_port_alloc();
          view_port_draw_callback_set(vp, app_draw, &app);
          view_port_input_callback_set(vp, app_input, &app);
          Gui* gui = furi_record_open(RECORD_GUI);
          gui_add_view_port(gui, vp, GuiLayerFullscreen);
          InputEvent ev;
          for(;;) {
              if(furi_message_queue_get(app.input_queue, &ev, FuriWaitForever) != FuriStatusOk) continue;
              if(ev.type == InputTypePress && ev.key == InputKeyBack) break;
          }
          view_port_enabled_set(vp, false);
          gui_remove_view_port(gui, vp);
          view_port_free(vp);
          furi_record_close(RECORD_GUI);
          furi_message_queue_free(app.input_queue);
          return 0;
      }
      C

      unless ::File.exists?(readme_path)
        ::File.write(readme_path, "# #{name}\n\nBuild: `quartz build #{dir}`\n")
      end

      STDOUT.puts "init: scaffolded #{appid} at #{abs}"
      STDOUT.puts "  #{fam_path}"
      STDOUT.puts "  #{main_path}"
      STDOUT.puts "  #{readme_path}"
      STDOUT.puts "next: quartz build #{dir}"
      0
    end

    private def cmd_connect(argv)
      return print_sub_help("connect") if help_requested?(argv)
      port = argv.first? || Quartz::Serial::DEFAULT_PATH
      unless ::File.exists?(port)
        STDERR.puts "connect: port not found: #{port}"
        STDERR.puts "hint: `quartz devices` to list, or re-attach via usbipd."
        return 2
      end

      transport = Quartz::Serial.new(port)
      transport.open
      serial_io = transport.@io.not_nil!

      saved = uninitialized LibC::Termios
      tty = STDIN.tty?
      if tty
        LibC.tcgetattr(0, pointerof(saved))
        raw = saved
        raw.c_iflag &= ~(LibC::IGNBRK | LibC::BRKINT | LibC::PARMRK |
                         LibC::ISTRIP | LibC::INLCR | LibC::IGNCR |
                         LibC::ICRNL | LibC::IXON)
        raw.c_lflag &= ~(LibC::ECHO | LibC::ECHONL | LibC::ICANON |
                         LibC::ISIG | LibC::IEXTEN)
        LibC.tcsetattr(0, LibC::TCSANOW, pointerof(raw))
      end

      STDERR.puts "[connect] #{port} — press Ctrl-] to exit"
      STDERR.flush
      done = Channel(Nil).new

      spawn do
        buf = Bytes.new(512)
        loop do
          n = serial_io.read(buf)
          break if n == 0
          STDOUT.write(buf[0, n])
          STDOUT.flush
        end
      rescue
      ensure
        done.send(nil) rescue nil
      end

      begin
        buf = Bytes.new(128)
        loop do
          n = STDIN.read(buf)
          break if n == 0
          if buf[0, n].includes?(0x1d_u8) # Ctrl-]
            idx = buf[0, n].index(0x1d_u8).not_nil!
            transport.write(buf[0, idx]) if idx > 0
            break
          end
          transport.write(buf[0, n])
        end
      ensure
        transport.close
        LibC.tcsetattr(0, LibC::TCSANOW, pointerof(saved)) if tty
        STDERR.puts "\n[connect] closed"
      end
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
      watch = false
      native = false

      parser = OptionParser.new
      parser.banner = "usage: quartz build [dir] [--variant stock|unleashed|momentum|roguemaster] [--channel release|rc|dev] [--watch] [--native]"
      parser.on("--variant NAME", "firmware variant (default: stock)") do |v|
        variant = Quartz::SDK::Variant.parse(v)
      end
      parser.on("--channel CH", "SDK channel (default: release)") do |c|
        channel = c
      end
      parser.on("--watch", "rebuild on source change") { watch = true }
      parser.on("--native", "compile directly via arm-none-eabi-gcc (experimental, not wired)") { native = true }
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
        STDERR.puts "build: continuing — ufbt has its own SDK cache" unless native
      end

      driver = Quartz::Build::Driver.new(app_dir, variant, channel, cache)

      if watch && native
        STDERR.puts "build: --watch + --native not supported yet"
        return 2
      end

      if native
        result = driver.compile_native
        STDOUT.puts "built (native): #{result.fap_path}"
      elsif watch
        Quartz::Build::Watcher.new(driver).run do |result|
          case result
          when Quartz::Build::CompiledFap
            STDOUT.puts "built: #{result.fap_path}"
          when Exception
            STDERR.puts "build: #{result.message}"
          end
        end
      else
        result = driver.compile
        STDOUT.puts "built: #{result.fap_path}"
      end
      0
    rescue ex : Quartz::Build::UfbtMissing
      STDERR.puts "build: #{ex.message}"
      2
    rescue ex : Quartz::Build::ToolchainMissing
      STDERR.puts "build: #{ex.message}"
      2
    rescue ex : Quartz::Build::NativeNotImplemented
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

    private def cmd_plugins(argv)
      action = argv.shift?
      case action
      when nil, "--help", "-h", "help"
        STDERR.puts "usage: quartz plugins <action>"
        STDERR.puts "  list                         list installed plugins + their commands"
        STDERR.puts "  install <file.yml> [--force] install a plugin manifest"
        STDERR.puts "  uninstall <name>             remove an installed plugin"
        STDERR.puts "  show <name>                  print a plugin's YAML"
        STDERR.puts "  dir                          print the plugin library path"
        STDERR.puts ""
        STDERR.puts "library: #{Quartz::Plugin.library_dir} (override with QUARTZ_PLUGIN_DIR)"
        0
      when "dir"
        STDOUT.puts Quartz::Plugin.library_dir
        0
      when "list"
        manifests = Quartz::Plugin.load_all
        if manifests.empty?
          STDOUT.puts "no plugins in #{Quartz::Plugin.library_dir}"
        else
          manifests.each do |m|
            STDOUT.puts "#{m.name} (#{m.version}) — #{m.description}"
            m.commands.each { |c| STDOUT.puts "  quartz #{c.name} — #{c.description}" }
          end
        end
        0
      when "install"
        src = argv.shift?
        unless src
          STDERR.puts "plugins install: usage: quartz plugins install <file.yml> [--force]"
          return 1
        end
        force = argv.includes?("--force")
        begin
          dest = Quartz::Plugin.install(src, force)
          STDOUT.puts "installed: #{dest}"
          0
        rescue ex : Quartz::Plugin::Error | YAML::ParseException
          STDERR.puts "plugins install: #{ex.message}"
          1
        end
      when "uninstall", "rm"
        name = argv.shift?
        unless name
          STDERR.puts "plugins uninstall: usage: quartz plugins uninstall <name>"
          return 1
        end
        if Quartz::Plugin.uninstall(name)
          STDOUT.puts "uninstalled: #{name}"
          0
        else
          STDERR.puts "plugins: not installed: #{name}"
          1
        end
      when "show", "cat"
        name = argv.shift?
        unless name
          STDERR.puts "plugins show: usage: quartz plugins show <name>"
          return 1
        end
        path = File.join(Quartz::Plugin.library_dir, "#{name}.yml")
        unless ::File.exists?(path)
          # Try manifest-name match too.
          found = Quartz::Plugin.load_all.find { |m| m.name == name }
          path = found.try(&.source_path) || path
        end
        unless ::File.exists?(path)
          STDERR.puts "plugins: not found: #{name}"
          return 1
        end
        STDOUT.puts ::File.read(path)
        0
      else
        STDERR.puts "plugins: unknown action '#{action}'"
        1
      end
    end

    # Runs a plugin command's step list against a device. Port is taken from
    # argv exactly the same way as every other rpc_with_client subcommand.
    private def run_plugin_command(manifest : Quartz::Plugin::Manifest, cmd : Quartz::Plugin::Command, argv)
      begin
        rpc_with_client(argv) do |client|
          Quartz::Plugin.run(manifest, cmd, client) { |line| STDOUT.puts line }
          STDOUT.puts "plugin: done (#{manifest.name}:#{cmd.name})"
        end
        0
      rescue ex : Quartz::Plugin::Error | Quartz::Macro::Error
        STDERR.puts "plugin: #{ex.message}"
        1
      end
    end

    private def cmd_agent(argv)
      if argv.first? == "plan"
        argv.shift
        return cmd_agent_plan(argv)
      end
      if argv.empty? || argv.first? == "--help" || argv.first? == "-h"
        STDERR.puts "usage: quartz agent \"<goal>\" [--max-steps N] [--dry-run] [--backend ollama|claude] [port]"
        STDERR.puts ""
        STDERR.puts "Drives the Flipper toward <goal> by asking an LLM for one JSON action at a"
        STDERR.puts "time and feeding screen/ls/info observations back. Tool surface is read-only"
        STDERR.puts "plus input events — no write, delete, or reboot."
        STDERR.puts ""
        STDERR.puts "env: QUARTZ_AI (ollama|claude), QUARTZ_OLLAMA_MODEL, QUARTZ_AGENT_MAX_STEPS"
        return argv.empty? ? 1 : 0
      end
      goal = argv.shift
      max = Quartz::Agent::DEFAULT_MAX_STEPS
      dry = false
      backend = nil.as(String?)
      loop do
        case argv.first?
        when "--max-steps"
          argv.shift
          max = (argv.shift? || "20").to_i
        when "--dry-run"
          argv.shift
          dry = true
        when "--backend"
          argv.shift
          backend = argv.shift?
        else
          break
        end
      end
      opts = Quartz::Agent::Options.new(max_steps: max, dry_run: dry, backend: backend)
      begin
        if dry
          # Dry-run doesn't need a live device; still needs an RPC client stub so
          # tool calls at least validate. Use a throwaway serial if given; else
          # fake it by short-circuiting.
          if argv.empty?
            STDERR.puts "agent --dry-run still needs a device port (or omit --dry-run) — exiting."
            return 1
          end
        end
        rpc_with_client(argv) do |c|
          result = Quartz::Agent.run(c, goal, opts) { |line| STDOUT.puts line }
          STDOUT.puts ""
          STDOUT.puts "result: #{result}"
        end
        0
      rescue ex : Quartz::Agent::Error
        STDERR.puts "agent: #{ex.message}"
        1
      rescue ex : IO::Error
        STDERR.puts "agent: #{ex.message}"
        1
      rescue ex : Quartz::AI::Ollama::UnsafeUrlError
        STDERR.puts "agent: #{ex.message}"
        1
      end
    end

    private def cmd_agent_plan(argv)
      if argv.empty? || argv.first? == "--help" || argv.first? == "-h"
        STDERR.puts "usage: quartz agent plan \"<goal>\" [--out <name>] [--backend ollama|claude]"
        STDERR.puts ""
        STDERR.puts "Offline — no device needed. Model proposes a macro YAML to reach the goal."
        STDERR.puts "Without --out, prints the YAML to stdout for review."
        STDERR.puts "With --out <name>, saves to the macro library so 'macro play <name>' can replay it."
        return argv.empty? ? 1 : 0
      end
      goal = argv.shift
      out_name = nil.as(String?)
      backend = nil.as(String?)
      loop do
        case argv.first?
        when "--out"
          argv.shift
          out_name = argv.shift?
        when "--backend"
          argv.shift
          backend = argv.shift?
        else
          break
        end
      end
      begin
        yaml = Quartz::Agent.plan(goal, backend)
        name, desc, steps = Quartz::Agent.validate_plan(yaml)
        if out_name
          saved = Quartz::Macro.save(out_name, steps, desc.empty? ? "planned: #{goal}" : desc)
          STDOUT.puts "plan: saved #{saved} (#{steps.size} steps)"
          STDOUT.puts "replay: quartz macro play #{out_name} /dev/ttyACM0"
        else
          STDOUT.puts yaml
          STDOUT.puts ""
          STDOUT.puts "# #{steps.size} steps validated. Save with --out <name>."
        end
        0
      rescue ex : Quartz::Agent::Error
        STDERR.puts "plan: #{ex.message}"
        1
      rescue ex : YAML::ParseException
        STDERR.puts "plan: model returned invalid YAML: #{ex.message}"
        1
      rescue ex : IO::Error
        STDERR.puts "plan: #{ex.message}"
        1
      end
    end

    private def cmd_macro(argv)
      action = argv.shift?
      case action
      when nil, "--help", "-h", "help"
        macro_help
        return 0
      when "list", "ls"
        names = Quartz::Macro.list
        if names.empty?
          STDOUT.puts "no macros in #{Quartz::Macro.library_dir}"
        else
          names.each { |n| STDOUT.puts n }
        end
        0
      when "show", "cat"
        name = argv.shift?
        return macro_usage("show <name>") unless name
        path = Quartz::Macro.path_for(name)
        unless ::File.exists?(path)
          STDERR.puts "macro: not found: #{name}"
          return 1
        end
        STDOUT.puts ::File.read(path)
        0
      when "rm", "delete"
        name = argv.shift?
        return macro_usage("rm <name>") unless name
        if Quartz::Macro.delete(name)
          STDOUT.puts "macro: deleted #{name}"
          0
        else
          STDERR.puts "macro: not found: #{name}"
          1
        end
      when "new"
        name = argv.shift?
        return macro_usage("new <name>") unless name
        if ::File.exists?(Quartz::Macro.path_for(name))
          STDERR.puts "macro: already exists: #{name}"
          return 1
        end
        steps = [
          {"press" => YAML::Any.new("down")},
          {"press" => YAML::Any.new("ok")},
          {"sleep" => YAML::Any.new(500_i64)},
          {"screenshot" => YAML::Any.new("/tmp/#{name}.pbm")},
          {"press" => YAML::Any.new("back")},
        ] of Hash(String, YAML::Any)
        path = Quartz::Macro.save(name, steps, "scaffold — edit me")
        STDOUT.puts "macro: created #{path}"
        0
      when "play", "run"
        name = argv.shift?
        return macro_usage("play <name> [--speed N] [port]") unless name
        speed = 1.0
        if argv.first? == "--speed"
          argv.shift
          speed = (argv.shift? || "1").to_f? || 1.0
        end
        begin
          rpc_with_client(argv) do |c|
            Quartz::Macro.play(c, name, speed) { |line| STDOUT.puts line }
            STDOUT.puts "macro: done"
          end
        rescue ex : Quartz::Macro::Error
          STDERR.puts "macro: #{ex.message}"
          return 1
        end
        0
      when "record"
        name = argv.shift?
        return macro_usage("record <name> [port]") unless name
        cmd_macro_record(name, argv)
      else
        STDERR.puts "macro: unknown action '#{action}'"
        macro_help
        1
      end
    end

    private def macro_help : Nil
      STDERR.puts "usage: quartz macro <action> [args]"
      STDERR.puts "  list                             list saved macros"
      STDERR.puts "  show <name>                      print macro YAML"
      STDERR.puts "  new <name>                       scaffold a blank macro"
      STDERR.puts "  rm <name>                        delete a macro"
      STDERR.puts "  play <name> [--speed N] [port]   replay a macro on the device"
      STDERR.puts "  record <name> [port]             interactive capture (arrows, enter, esc, s=snap, q=save)"
      STDERR.puts ""
      STDERR.puts "library: #{Quartz::Macro.library_dir} (override with QUARTZ_MACRO_DIR)"
    end

    private def macro_usage(tail : String) : Int32
      STDERR.puts "macro: usage: quartz macro #{tail}"
      1
    end

    # Interactive recorder. Puts stdin into raw mode, captures key events,
    # measures sleep gaps, writes YAML on 'q' or Ctrl-C.
    private def cmd_macro_record(name : String, argv)
      if ::File.exists?(Quartz::Macro.path_for(name))
        STDERR.puts "macro: already exists: #{name} (use 'rm' first, or pick a new name)"
        return 1
      end
      steps = [] of Hash(String, YAML::Any)
      saved = false

      # Raw-mode stdin — reuse whatever primitive the connect cmd uses.
      # If stty isn't available (unlikely), fall back to cooked mode w/ warning.
      stty_saved = `stty -g 2>/dev/null`.chomp
      has_stty = $?.success?
      if has_stty
        system("stty raw -echo -icanon min 1 time 0")
      else
        STDERR.puts "macro record: 'stty' not found — cooked-mode capture only"
      end

      STDOUT.puts "recording '#{name}' — arrows / enter / esc / s=screenshot / l=long-press next / q=save & quit"
      STDOUT.puts "opening RPC session..."
      STDOUT.flush
      last_time = Time.instant
      shot_n = 0
      long_next = false

      begin
        rpc_with_client(argv) do |c|
          loop do
            b = STDIN.read_byte
            break unless b
            # measure gap since last step
            now = Time.instant
            gap_ms = ((now - last_time).total_milliseconds).to_i
            last_time = now
            if !steps.empty? && gap_ms >= 100
              steps << {"sleep" => YAML::Any.new(gap_ms.to_i64)}
            end

            case b
            when 0x1b # ESC — could be lone ESC or arrow escape sequence
              # Try to read 2 more bytes non-blocking-ish
              b2 = STDIN.read_byte
              if b2 == 0x5b # '['
                b3 = STDIN.read_byte
                key = case b3
                      when 0x41 then "up"
                      when 0x42 then "down"
                      when 0x43 then "right"
                      when 0x44 then "left"
                      else nil
                      end
                if key
                  record_key(c, steps, key, long_next)
                  long_next = false
                  STDOUT.print "\r  #{key}#{long_next ? " (long)" : ""}\n"
                end
              else
                # lone ESC → back
                record_key(c, steps, "back", long_next)
                long_next = false
                STDOUT.print "\r  back\n"
              end
            when 0x0d, 0x0a # enter → ok
              record_key(c, steps, "ok", long_next)
              long_next = false
              STDOUT.print "\r  ok\n"
            when 0x71 # 'q' → save
              saved = true
              break
            when 0x03 # Ctrl-C → cancel
              saved = false
              break
            when 0x73 # 's' → screenshot
              path = "/tmp/#{name}-#{shot_n}.pbm"
              shot_n += 1
              steps << {"screenshot" => YAML::Any.new(path)}
              capture_frame(c, path)
              STDOUT.print "\r  screenshot → #{path}\n"
            when 0x6c # 'l' → next key is long-press
              long_next = true
              STDOUT.print "\r  (long-press armed)\n"
            else
              STDOUT.print "\r  (ignored 0x#{b.to_s(16)})\n"
            end
            STDOUT.flush
          end
        end
      ensure
        Process.run("stty", [stty_saved], input: Process::Redirect::Inherit) if has_stty && !stty_saved.empty?
      end

      if saved && !steps.empty?
        path = Quartz::Macro.save(name, steps, "recorded #{Time.local}")
        STDOUT.puts "\nmacro: saved #{path} (#{steps.size} steps)"
        0
      else
        STDOUT.puts "\nmacro: discarded"
        0
      end
    end

    private def record_key(c : Quartz::RPC::Client, steps, key : String, long : Bool) : Nil
      k = case key
          when "up"    then Quartz::RPC::Gui::InputKey::UP
          when "down"  then Quartz::RPC::Gui::InputKey::DOWN
          when "left"  then Quartz::RPC::Gui::InputKey::LEFT
          when "right" then Quartz::RPC::Gui::InputKey::RIGHT
          when "ok"    then Quartz::RPC::Gui::InputKey::OK
          when "back"  then Quartz::RPC::Gui::InputKey::BACK
          else              return
          end
      c.gui_send_input(k, Quartz::RPC::Gui::InputType::PRESS)
      c.gui_send_input(k, long ? Quartz::RPC::Gui::InputType::LONG : Quartz::RPC::Gui::InputType::SHORT)
      c.gui_send_input(k, Quartz::RPC::Gui::InputType::RELEASE)
      steps << {(long ? "long" : "press") => YAML::Any.new(key)}
    end

    private def capture_frame(c : Quartz::RPC::Client, path : String) : Nil
      got = nil.as(Bytes?)
      begin
        c.screen_stream do |frame|
          got = frame.data
          c.screen_stream_stop
          break
        end
      rescue IO::Error | Quartz::RPC::Error
      end
      data = got
      return unless data && data.size >= 1024
      ::File.open(path, "wb") do |f|
        f.write("P4\n128 64\n".to_slice)
        f.write(Quartz::Macro.pack_pbm(data))
      end
    end

    private def cmd_rpc(argv)
      return print_sub_help("rpc") if help_requested?(argv)
      action = argv.shift?
      case action
      when "ping"   then rpc_with_client(argv) { |c| STDOUT.puts c.ping.hexstring }
      when "info"   then rpc_with_client(argv) { |c| c.device_info { |k, v| STDOUT.puts "#{k}: #{v}" } }
      when "ls"
        path = argv.shift? || "/ext"
        rpc_with_client(argv) do |c|
          c.storage_list(path) do |f|
            kind = f.type.dir? ? "DIR " : "FILE"
            STDOUT.puts "#{kind}  #{f.size.to_s.rjust(10)}  #{f.name}"
          end
        end
      when "df"
        path = argv.shift? || "/ext"
        rpc_with_client(argv) do |c|
          r = c.storage_info(path)
          used = r.total_space - r.free_space
          pct = r.total_space > 0 ? (used * 100 // r.total_space) : 0
          STDOUT.puts "path:   #{path}"
          STDOUT.puts "total:  #{human_bytes(r.total_space)}"
          STDOUT.puts "free:   #{human_bytes(r.free_space)}"
          STDOUT.puts "used:   #{human_bytes(used)} (#{pct}%)"
        end
      when "stat"
        path = argv.shift?
        unless path
          STDERR.puts "rpc stat: missing path"
          return 1
        end
        rpc_with_client(argv) do |c|
          f = c.storage_stat(path)
          name = f.name.empty? ? ::File.basename(path) : f.name
          STDOUT.puts "path:  #{path}"
          STDOUT.puts "name:  #{name}"
          STDOUT.puts "type:  #{f.type.to_s.downcase}"
          STDOUT.puts "size:  #{f.size}"
        end
      when "md5"
        path = argv.shift?
        unless path
          STDERR.puts "rpc md5: missing path"
          return 1
        end
        rpc_with_client(argv) { |c| STDOUT.puts c.storage_md5(path) }
      when "read"
        path = argv.shift?
        unless path
          STDERR.puts "rpc read: missing path"
          return 1
        end
        out_path = nil
        if argv.first? == "-o"
          argv.shift
          out_path = argv.shift?
        end
        rpc_with_client(argv) do |c|
          data = c.storage_read(path)
          if out_path
            ::File.write(out_path, data)
            STDERR.puts "wrote #{data.size} bytes to #{out_path}"
          else
            STDOUT.write(data)
          end
        end
      when "write"
        path = argv.shift?
        src = argv.shift?
        unless path && src
          STDERR.puts "rpc write: usage: quartz rpc write <device-path> <local-file> [port]"
          return 1
        end
        unless ::File.exists?(src)
          STDERR.puts "rpc write: local file not found: #{src}"
          return 1
        end
        data = ::File.read(src).to_slice
        rpc_with_client(argv) do |c|
          c.storage_write(path, data)
          STDOUT.puts "wrote #{data.size} bytes to #{path}"
        end
      when "rm"
        path = argv.shift?
        unless path
          STDERR.puts "rpc rm: missing path"
          return 1
        end
        recursive = false
        if argv.first? == "-r"
          argv.shift
          recursive = true
        end
        rpc_with_client(argv) { |c| c.storage_delete(path, recursive); STDOUT.puts "removed #{path}" }
      when "mkdir"
        path = argv.shift?
        unless path
          STDERR.puts "rpc mkdir: missing path"
          return 1
        end
        rpc_with_client(argv) { |c| c.storage_mkdir(path); STDOUT.puts "mkdir #{path}" }
      when "mv"
        old_path = argv.shift?
        new_path = argv.shift?
        unless old_path && new_path
          STDERR.puts "rpc mv: usage: quartz rpc mv <old> <new> [port]"
          return 1
        end
        rpc_with_client(argv) { |c| c.storage_rename(old_path, new_path); STDOUT.puts "#{old_path} -> #{new_path}" }
      when "screen"
        return print_sub_help("rpc") if help_requested?(argv)
        opts = parse_screen_opts(argv)
        rpc_with_client(argv) do |c|
          STDOUT.print "\e[?25l\e[2J\e[H"
          frame_count = 0
          start_time = Time.instant
          begin
            c.screen_stream do |frame|
              fps = frame_count > 0 ? (frame_count / (Time.instant - start_time).total_seconds) : 0.0
              STDOUT.print "\e[H"
              STDOUT.puts render_screen_framed(frame.data, frame_count, fps, opts)
              STDOUT.flush
              frame_count += 1
            end
          rescue IO::Error | Quartz::RPC::Error
          ensure
            STDOUT.print "\e[?25h\e[0m"
            STDERR.puts "screen: #{frame_count} frames in #{(Time.instant - start_time).total_seconds.round(1)}s"
          end
        end
      when "input"
        key_arg = argv.shift?
        # optional modifier: --long / --raw <type>
        mode = :short
        if argv.first? == "--long"
          argv.shift
          mode = :long
        elsif argv.first? == "--raw"
          argv.shift
          raw = argv.shift?
          unless raw
            STDERR.puts "rpc input --raw: missing type"
            return 1
          end
          mode = {raw: raw}
        end

        unless key_arg
          STDERR.puts "rpc input: usage: quartz rpc input <up|down|left|right|ok|back> [--long|--raw <type>] [port]"
          STDERR.puts "  default sends PRESS+SHORT+RELEASE burst (what you want 99% of the time)"
          STDERR.puts "  --long sends PRESS+LONG+RELEASE"
          STDERR.puts "  --raw <press|release|short|long|repeat> sends one event (advanced; firmware tracks"
          STDERR.puts "  a per-session sequence counter, so lone RELEASE/SHORT are dropped as out-of-sequence)"
          return 1
        end
        key = case key_arg.downcase
              when "up"    then Quartz::RPC::Gui::InputKey::UP
              when "down"  then Quartz::RPC::Gui::InputKey::DOWN
              when "left"  then Quartz::RPC::Gui::InputKey::LEFT
              when "right" then Quartz::RPC::Gui::InputKey::RIGHT
              when "ok"    then Quartz::RPC::Gui::InputKey::OK
              when "back"  then Quartz::RPC::Gui::InputKey::BACK
              else
                STDERR.puts "rpc input: unknown key '#{key_arg}'"
                return 1
              end
        rpc_with_client(argv) do |c|
          case mode
          when :short
            c.gui_send_input(key, Quartz::RPC::Gui::InputType::PRESS)
            c.gui_send_input(key, Quartz::RPC::Gui::InputType::SHORT)
            c.gui_send_input(key, Quartz::RPC::Gui::InputType::RELEASE)
            STDOUT.puts "input: #{key.to_s.downcase} (press+short+release)"
          when :long
            c.gui_send_input(key, Quartz::RPC::Gui::InputType::PRESS)
            c.gui_send_input(key, Quartz::RPC::Gui::InputType::LONG)
            c.gui_send_input(key, Quartz::RPC::Gui::InputType::RELEASE)
            STDOUT.puts "input: #{key.to_s.downcase} (press+long+release)"
          else
            raw_type = mode.as(NamedTuple)[:raw].as(String).downcase
            t = case raw_type
                when "press"   then Quartz::RPC::Gui::InputType::PRESS
                when "release" then Quartz::RPC::Gui::InputType::RELEASE
                when "short"   then Quartz::RPC::Gui::InputType::SHORT
                when "long"    then Quartz::RPC::Gui::InputType::LONG
                when "repeat"  then Quartz::RPC::Gui::InputType::REPEAT
                else                Quartz::RPC::Gui::InputType::SHORT
                end
            c.gui_send_input(key, t)
            STDOUT.puts "input: #{key.to_s.downcase} #{t.to_s.downcase} (raw)"
          end
        end
      when "screenshot"
        out_path = "screenshot.pbm"
        if argv.first? == "-o"
          argv.shift
          out_path = argv.shift? || out_path
        end
        rpc_with_client(argv) do |c|
          got = nil.as(Bytes?)
          begin
            c.screen_stream do |frame|
              got = frame.data
              c.screen_stream_stop
              break
            end
          rescue IO::Error | Quartz::RPC::Error
          end
          data = got
          unless data && data.size >= 1024
            STDERR.puts "screenshot: no frame received"
            next
          end
          case ::File.extname(out_path).downcase
          when ".xbm"
            ::File.write(out_path, render_xbm(data, out_path))
          when ".raw"
            ::File.write(out_path, data)
          when ".png"
            ::File.write(out_path, Quartz::PNG.encode_1bit(pack_pbm(data), 128, 64))
          else
            ::File.open(out_path, "wb") { |f| f.write("P4\n128 64\n".to_slice); f.write(pack_pbm(data)) }
          end
          STDOUT.puts "screenshot: #{out_path} (#{::File.size(out_path)} bytes)"
        end
      when "app"
        action = argv.shift?
        case action
        when "start"
          name = argv.shift?
          unless name
            STDERR.puts "rpc app start: usage: quartz rpc app start <name> [args] [port]"
            return 1
          end
          # app args are optional; a leading "/" or "--" style token goes with the port.
          # treat a token as args only if it's not a device path.
          args = ""
          if (nxt = argv.first?) && !nxt.starts_with?("/dev/") && !::File.exists?(nxt)
            args = argv.shift.not_nil!
          end
          rpc_with_client(argv) { |c| c.app_start(name, args); STDOUT.puts "app: started #{name}#{args.empty? ? "" : " (#{args})"}" }
        when "exit"
          rpc_with_client(argv) { |c| c.app_exit; STDOUT.puts "app: exit requested" }
        when "load"
          path = argv.shift?
          unless path
            STDERR.puts "rpc app load: usage: quartz rpc app load <path> [port]"
            return 1
          end
          rpc_with_client(argv) { |c| c.app_load_file(path); STDOUT.puts "app: loaded #{path}" }
        when "lock"
          rpc_with_client(argv) { |c| STDOUT.puts "locked: #{c.app_lock_status}" }
        when "button"
          btn_args = argv.shift?
          unless btn_args
            STDERR.puts "rpc app button: usage: quartz rpc app button <args> [index] [port]"
            return 1
          end
          idx = 0
          if (nxt = argv.first?) && nxt.to_i?
            idx = argv.shift.not_nil!.to_i
          end
          rpc_with_client(argv) { |c| c.app_button(btn_args, idx); STDOUT.puts "app: button #{btn_args} ##{idx}" }
        else
          STDERR.puts "rpc app: usage: quartz rpc app <start|exit|load|lock|button> ..."
          return 1
        end
      when "time"
        if argv.first? == "set"
          argv.shift
          src = argv.first?
          # Use host time unless an ISO-8601 arg follows (that isn't a port).
          now = if src && !src.starts_with?("/dev/") && !::File.exists?(src) && src != "now"
                  begin
                    Time.parse_iso8601(src).tap { argv.shift }
                  rescue
                    STDERR.puts "rpc time set: bad ISO-8601 timestamp '#{src}'"
                    return 1
                  end
                else
                  argv.shift if src == "now"
                  Time.local
                end
          dt = Quartz::RPC::System::DateTime.new(
            hour: now.hour.to_u32, minute: now.minute.to_u32, second: now.second.to_u32,
            day: now.day.to_u32, month: now.month.to_u32, year: now.year.to_u32,
            weekday: (now.day_of_week.to_i == 0 ? 7_u32 : now.day_of_week.to_i.to_u32),
          )
          rpc_with_client(argv) { |c| c.set_datetime(dt); STDOUT.puts "time: set to #{now}" }
        else
          rpc_with_client(argv) do |c|
            d = c.get_datetime
            STDOUT.puts "%04d-%02d-%02d %02d:%02d:%02d (weekday %d)" % [
              d.year, d.month, d.day, d.hour, d.minute, d.second, d.weekday,
            ]
          end
        end
      when "alert"
        rpc_with_client(argv) { |c| c.play_alert; STDOUT.puts "alert: played" }
      when "power"
        rpc_with_client(argv) do |c|
          c.power_info { |k, v| STDOUT.puts "#{k}: #{v}" }
        end
      when "reboot"
        mode_arg = argv.shift? || "os"
        mode = case mode_arg.downcase
               when "os"     then Quartz::RPC::System::RebootRequest::Mode::OS
               when "dfu"    then Quartz::RPC::System::RebootRequest::Mode::DFU
               when "update" then Quartz::RPC::System::RebootRequest::Mode::UPDATE
               else
                 STDERR.puts "rpc reboot: unknown mode '#{mode_arg}' (os|dfu|update)"
                 return 1
               end
        rpc_with_client(argv) { |c| c.reboot(mode); STDOUT.puts "reboot: #{mode.to_s.downcase}" }
      else
        STDERR.puts "rpc: usage: quartz rpc <cmd> [args] [port]"
        STDERR.puts "  ping                             echo round-trip"
        STDERR.puts "  info                             device_info key/value stream"
        STDERR.puts "  ls [path]                        list files (default /ext)"
        STDERR.puts "  df [path]                        storage free/total (default /ext)"
        STDERR.puts "  stat <path>                      file type/size"
        STDERR.puts "  md5 <path>                       md5sum of a file"
        STDERR.puts "  read <path> [-o outfile]         read a file (to stdout or -o path)"
        STDERR.puts "  write <device-path> <local>      upload a local file"
        STDERR.puts "  rm   <path> [-r]                 delete file or (with -r) directory"
        STDERR.puts "  mkdir <path>                     create directory"
        STDERR.puts "  mv   <old> <new>                 rename / move"
        STDERR.puts "  input <up|down|left|right|ok|back> [--long|--raw TYPE]"
        STDERR.puts "                                   inject a GUI button event"
        STDERR.puts "  screen                           stream the Flipper screen as braille (Ctrl-C to stop)"
        STDERR.puts "  screenshot [-o file.pbm|png|xbm|raw] capture one frame to disk (ext picks format)"
        STDERR.puts "  app start <name> [args]          launch a built-in app by name"
        STDERR.puts "  app load <path>                  launch a FAP from disk"
        STDERR.puts "  app exit                         ask current app to exit"
        STDERR.puts "  app lock                         query lock status"
        STDERR.puts "  app button <args> [index]        press a button in the running app"
        STDERR.puts "  time [set [now|<iso8601>]]       get / set device clock"
        STDERR.puts "  alert                            play audiovisual 'where are you' alert"
        STDERR.puts "  power                            stream battery / charger info"
        STDERR.puts "  reboot [os|dfu|update]           reboot device"
        1
      end
    end

    STYLES = {
      "orange"    => {fg: "\e[38;5;208m", border: "\e[38;5;244m", bg: ""},
      "amber"     => {fg: "\e[38;5;214m", border: "\e[38;5;94m",  bg: ""},
      "green"     => {fg: "\e[38;5;82m",  border: "\e[38;5;22m",  bg: ""},
      "matrix"    => {fg: "\e[38;5;46m",  border: "\e[38;5;22m",  bg: "\e[48;5;232m"},
      "cyan"      => {fg: "\e[38;5;51m",  border: "\e[38;5;31m",  bg: ""},
      "cyberpunk" => {fg: "\e[38;5;201m", border: "\e[38;5;45m",  bg: ""},
      "mono"      => {fg: "\e[97m",       border: "\e[38;5;240m", bg: ""},
      "red"       => {fg: "\e[38;5;196m", border: "\e[38;5;88m",  bg: ""},
    }

    private def parse_screen_opts(argv : Array(String))
      style = ENV["QUARTZ_SCREEN_STYLE"]? || "orange"
      pixel = false
      border = true
      loop do
        case argv.first?
        when "--style"
          argv.shift
          style = argv.shift? || style
        when "--pixel"
          argv.shift
          pixel = true
        when "--no-border"
          argv.shift
          border = false
        when "--styles"
          argv.shift
          STDOUT.puts "styles: #{STYLES.keys.join(", ")}"
          exit 0
        else
          break
        end
      end
      {style: style, pixel: pixel, border: border}
    end

    private def render_screen_framed(data : Bytes, frame_no : Int, fps : Float, opts) : String
      palette = STYLES[opts[:style]]? || STYLES["orange"]
      fg      = palette[:fg]
      border  = palette[:border]
      bg      = palette[:bg]
      reset   = "\e[0m"

      body = opts[:pixel] ? render_blocks(data) : render_braille(data)

      lines = body.rstrip.lines
      width = lines.first?.try(&.size) || 0
      title = " flipper zero ── #{opts[:pixel] ? "128x64 px" : "64x16 braille"}  #{"%5.1f fps" % fps}  frame #{frame_no.to_s.rjust(6)}  style:#{opts[:style]} "
      pad = width - title.size
      pad = 0 if pad < 0
      title = title[0, width] if pad == 0 && title.size > width

      io = String::Builder.new
      if opts[:border]
        io << border << "╭" << "─" * width << "╮" << reset << '\n'
        io << border << "│" << fg << bg << title << " " * pad << reset << border << "│" << reset << '\n'
        io << border << "├" << "─" * width << "┤" << reset << '\n'
      else
        io << fg << title << " " * pad << reset << '\n'
      end
      lines.each do |line|
        if opts[:border]
          io << border << "│" << fg << bg << line << reset << border << "│" << reset << '\n'
        else
          io << fg << bg << line << reset << '\n'
        end
      end
      if opts[:border]
        io << border << "╰" << "─" * width << "╯" << reset << '\n'
      end
      io << border << " Ctrl-C to stop · --style " << STYLES.keys.join("|") << " --pixel --no-border" << reset
      io.to_s
    end

    # Pack Flipper's column-major XBM (128x64, LSB=top) into PBM P4 row-major
    # format (MSB=left). 1024 bytes in, 1024 bytes out.
    private def pack_pbm(data : Bytes) : Bytes
      out = Bytes.new(1024)
      (0...64).each do |y|
        (0...16).each do |bx|
          byte = 0_u8
          (0...8).each do |bit|
            x = bx * 8 + bit
            on = (data[(y >> 3) * 128 + x].to_u32 >> (y & 7)) & 1
            byte |= (on.to_u8 << (7 - bit)) if on == 1
          end
          out[y * 16 + bx] = byte
        end
      end
      out
    end

    # XBM C-source format — viewable in GIMP, convertible via ImageMagick.
    private def render_xbm(data : Bytes, path : String) : String
      name = ::File.basename(path, ::File.extname(path)).gsub(/[^a-zA-Z0-9_]/, "_")
      packed = pack_pbm(data)
      io = String::Builder.new
      io << "#define #{name}_width 128\n"
      io << "#define #{name}_height 64\n"
      io << "static unsigned char #{name}_bits[] = {\n  "
      packed.each_with_index do |b, i|
        # XBM is LSB-first within each byte; flip bits from our MSB-first pack.
        flipped = 0_u8
        (0...8).each { |k| flipped |= (((b.to_u32 >> (7 - k)) & 1).to_u8 << k) }
        io << sprintf("0x%02x", flipped)
        io << "," unless i == packed.size - 1
        io << (i % 12 == 11 ? "\n  " : " ")
      end
      io << "\n};\n"
      io.to_s
    end

    # 128x32 block render: each char shows two vertical pixels via ▀ (U+2580).
    private def render_blocks(data : Bytes) : String
      return "(empty)" if data.size < 1024
      io = String::Builder.new
      (0...32).each do |row|
        (0...128).each do |x|
          y_top    = row * 2
          y_bot    = row * 2 + 1
          top = (data[(y_top    >> 3) * 128 + x].to_u32 >> (y_top    & 7)) & 1
          bot = (data[(y_bot    >> 3) * 128 + x].to_u32 >> (y_bot    & 7)) & 1
          io << case {top, bot}
                when {1_u32, 1_u32} then '█'
                when {1_u32, 0_u32} then '▀'
                when {0_u32, 1_u32} then '▄'
                else                     ' '
                end
        end
        io << '\n'
      end
      io.to_s
    end

    # Flipper canvas is 128x64 packed XBM: 8 pages of 8 vertical rows,
    # one byte per column per page, LSB = top. Renders to 64x16 braille.
    private def render_braille(data : Bytes) : String
      return "(empty frame)" if data.size < 1024
      # Braille dot bit mapping for (x_off, y_off) inside a 2x4 cell:
      #   (0,0)=0 (1,0)=3
      #   (0,1)=1 (1,1)=4
      #   (0,2)=2 (1,2)=5
      #   (0,3)=6 (1,3)=7
      bits = {
        {0, 0} => 0, {0, 1} => 1, {0, 2} => 2, {0, 3} => 6,
        {1, 0} => 3, {1, 1} => 4, {1, 2} => 5, {1, 3} => 7,
      }
      io = String::Builder.new
      (0...16).each do |row|
        (0...64).each do |col|
          v = 0_u32
          bits.each do |(dx, dy), bit|
            x = col * 2 + dx
            y = row * 4 + dy
            byte = data[(y >> 3) * 128 + x]
            pixel = (byte.to_u32 >> (y & 7)) & 1
            v |= (1_u32 << bit) if pixel == 1
          end
          io << (0x2800_u32 + v).chr
        end
        io << '\n'
      end
      io.to_s
    end

    private def human_bytes(n : UInt64) : String
      units = %w[B KiB MiB GiB TiB]
      v = n.to_f64
      i = 0
      while v >= 1024.0 && i < units.size - 1
        v /= 1024.0
        i += 1
      end
      i == 0 ? "#{n} B" : "%.1f %s" % [v, units[i]]
    end

    private def rpc_with_client(argv, &)
      port = argv.first? || Quartz::Serial::DEFAULT_PATH
      unless ::File.exists?(port)
        STDERR.puts "rpc: port not found: #{port}"
        STDERR.puts "hint: run `quartz devices` to list attached Flippers,"
        STDERR.puts "      or re-attach via `usbipd attach --wsl --busid <id>` on the Windows host."
        return 2
      end
      debug = ENV["QUARTZ_RPC_DEBUG"]? == "1"
      transport = Quartz::Serial.new(port)
      transport.open
      begin
        transport.drain(200.milliseconds)
        transport.write("\r".to_slice)
        banner1 = transport.drain(300.milliseconds)
        STDERR.puts "[drain1] #{banner1.size}b" if debug
        transport.write("start_rpc_session\r".to_slice)
        banner2 = transport.drain(1000.milliseconds)
        STDERR.puts "[drain2] #{banner2.size}b" if debug

        client = Quartz::RPC::Client.new(transport)
        yield client
        0
      rescue ex : Quartz::RPC::Error
        STDERR.puts "rpc: #{ex.status} (#{ex.status.value})"
        1
      ensure
        transport.close
      end
    end
  end
end
