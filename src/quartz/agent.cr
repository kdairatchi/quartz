require "json"
require "./rpc/client"
require "./ai/router"
require "./macro"

module Quartz
  # Agent: an LLM-driven loop that drives a Flipper via RPC to accomplish a goal.
  #
  # Protocol: each step the model emits ONE JSON object:
  #   {"think": "...", "tool": "<name>", "args": {...}}
  # or:
  #   {"think": "...", "done": true, "result": "..."}
  #
  # Tools surface only safe, scoped operations (no rm, no write, no reboot, no
  # arbitrary shell). Screen is rendered as 64x16 braille so the model can "see"
  # without burning tokens on a 1024-byte XBM dump.
  module Agent
    extend self

    class Error < Quartz::Error
    end

    TOOLS = {
      "screen"      => "capture the Flipper screen and return a 64x16 braille rendering",
      "press"       => "send a short button press: args = {key: up|down|left|right|ok|back}",
      "long_press"  => "send a long press: args = {key: up|down|left|right|ok|back}",
      "sleep"       => "pause: args = {ms: <int>}",
      "ls"          => "list a storage path: args = {path: '/ext'}",
      "app_start"   => "launch a built-in app: args = {name: '...'} (optional args: '...')",
      "app_load"    => "launch a .fap from disk: args = {path: '/ext/apps/...'}",
      "app_exit"    => "ask current app to exit: args = {}",
      "screenshot"  => "save one frame to disk: args = {path: '/tmp/shot.pbm'}",
      "info"        => "report device info: args = {}",
      "done"        => "declare goal completed: {result: 'summary string'}",
    }

    DEFAULT_MAX_STEPS = (ENV["QUARTZ_AGENT_MAX_STEPS"]? || "20").to_i

    PLAN_ACTIONS = %w[press long sleep screenshot alert app_start app_load app_exit]

    # Ask the model to propose a macro (step list) for a goal WITHOUT talking
    # to the device. Returns the raw YAML string; caller decides whether to
    # save it or print for review.
    def plan(goal : String, backend : String? = nil) : String
      router = Quartz::AI::Router.new(backend || ENV.fetch("QUARTZ_AI", "ollama"))
      prompt = <<-PROMPT
      You are a Flipper Zero automation planner. Propose a macro as YAML that
      will achieve the user's goal. You cannot observe the device — use your
      knowledge of typical Flipper navigation.

      Allowed step types (use EXACTLY these keys):
        - press: <up|down|left|right|ok|back>       # short press
        - long:  <up|down|left|right|ok|back>       # long press
        - sleep: <milliseconds>
        - screenshot: "/tmp/path.png"
        - alert: true
        - app_start: "name"                         # e.g. "Sub-GHz", "NFC"
        - app_load: "/ext/apps/Category/App.fap"
        - app_exit: true

      Output ONLY valid YAML. Start with "name:" and "steps:". No prose,
      no code fences, no explanation before or after.

      Goal: #{goal}
      PROMPT

      raw = router.complete(prompt)
      extract_yaml(raw)
    end

    # Validate YAML plan text against the Macro action vocabulary. Returns a
    # (name, description, steps) tuple ready for Quartz::Macro.save.
    def validate_plan(yaml_text : String) : {String, String, Array(Hash(String, YAML::Any))}
      doc = YAML.parse(yaml_text)
      name = doc["name"]?.try(&.as_s) || raise Error.new("plan missing 'name'")
      desc = doc["description"]?.try(&.as_s) || ""
      steps_any = doc["steps"]?.try(&.as_a) || raise Error.new("plan missing 'steps'")
      steps = [] of Hash(String, YAML::Any)
      steps_any.each_with_index do |step, i|
        h = step.as_h? || raise Error.new("step #{i + 1}: expected a mapping")
        h.each do |k_any, v|
          k = k_any.as_s
          unless PLAN_ACTIONS.includes?(k)
            raise Error.new("step #{i + 1}: unknown action '#{k}' (allowed: #{PLAN_ACTIONS.join(", ")})")
          end
          case k
          when "press", "long"
            ks = v.as_s? || raise Error.new("step #{i + 1}: #{k} needs a key string")
            unless %w[up down left right ok back].includes?(ks.downcase)
              raise Error.new("step #{i + 1}: unknown key '#{ks}'")
            end
          when "sleep"
            v.as_i64? || v.as_i? || raise Error.new("step #{i + 1}: sleep needs an integer")
          end
          steps << {k => v}
        end
      end
      {name, desc, steps}
    end

    # Strip ```yaml ... ``` fences and leading/trailing prose that sometimes
    # sneaks through despite the prompt.
    private def extract_yaml(s : String) : String
      t = s.strip
      if t.starts_with?("```")
        t = t.sub(/\A```[a-zA-Z]*\n/, "").sub(/```\s*\z/, "")
      end
      # Skim to first line that starts with a key (alpha+colon) if there's prose above.
      lines = t.lines
      first = lines.index { |ln| ln =~ /\A[a-zA-Z_][a-zA-Z0-9_]*:/ }
      first ? lines[first..].join : t
    end

    class Step
      include JSON::Serializable
      property think : String?
      property tool : String?
      property args : JSON::Any?
      property done : Bool?
      property result : String?
    end

    record Options,
      max_steps : Int32 = DEFAULT_MAX_STEPS,
      dry_run : Bool = false,
      backend : String? = nil do
      def self.default
        new
      end
    end

    # Run the agent loop. `print` is called with each human-readable line of
    # progress so the CLI can decide formatting/colors.
    def run(client : Quartz::RPC::Client, goal : String, opts : Options = Options.default, & : String ->) : String
      router = Quartz::AI::Router.new(opts.backend || ENV.fetch("QUARTZ_AI", "ollama"))
      history = [] of {String, String} # (role, content)
      sys = build_system_prompt
      history << {"system", sys}
      history << {"user", "Goal: #{goal}\n\nReply with ONE JSON object. No prose around it."}

      (1..opts.max_steps).each do |n|
        yield "── step #{n}/#{opts.max_steps} ─ thinking…"
        reply = router.complete(format_history(history))
        step = parse_step(reply)

        if think = step.think
          yield "think: #{think}"
        end

        if step.done
          result = step.result || "done"
          yield "done: #{result}"
          return result
        end

        tool = step.tool || raise Error.new("model returned neither tool nor done")
        args = step.args || JSON::Any.new({} of String => JSON::Any)
        yield "tool: #{tool} #{args_summary(args)}"

        if opts.dry_run
          observation = "(dry-run) would call #{tool}"
        else
          observation = execute(client, tool, args)
        end

        yield "obs:  #{observation.lines.first?.try(&.[0, 120]) || ""}"
        history << {"assistant", reply}
        history << {"user", "Observation:\n#{observation}\n\nNext JSON step:"}
      end

      raise Error.new("agent hit max-steps limit (#{opts.max_steps}) without calling done")
    end

    private def build_system_prompt : String
      tool_lines = TOOLS.map { |name, desc| "  - #{name}: #{desc}" }.join("\n")
      <<-PROMPT
      You are Quartz Agent, operating a Flipper Zero via RPC. Work toward the
      user's goal by emitting one JSON action at a time. Never emit prose
      outside the JSON object. Inspect the screen before assuming state.

      Available tools:
      #{tool_lines}

      Response formats (emit EXACTLY ONE, no markdown fences):
        {"think":"short plan","tool":"press","args":{"key":"down"}}
        {"think":"goal achieved","done":true,"result":"opened sub-ghz"}

      Rules:
      - Only one tool per step. You will get an Observation back, then plan again.
      - Prefer 'screen' early and after navigation to check state.
      - 'done' ends the loop — only call when the goal is clearly satisfied.
      - No destructive ops (no write/delete/reboot). They are not in the toolset.
      PROMPT
    end

    private def format_history(history : Array({String, String})) : String
      String.build do |io|
        history.each do |role, content|
          io << "<|" << role << "|>\n" << content << "\n"
        end
        io << "<|assistant|>\n"
      end
    end

    private def parse_step(reply : String) : Step
      json = extract_json(reply) || raise Error.new("no JSON object in model reply: #{reply[0, 200]}")
      begin
        Step.from_json(json)
      rescue ex : JSON::ParseException
        raise Error.new("bad JSON step: #{ex.message} — payload: #{json[0, 200]}")
      end
    end

    # Extract first balanced {...} block; tolerates prose and ```json fences.
    private def extract_json(s : String) : String?
      start = s.index('{')
      return nil unless start
      depth = 0
      in_str = false
      escape = false
      i = start
      while i < s.size
        ch = s[i]
        if in_str
          if escape
            escape = false
          elsif ch == '\\'
            escape = true
          elsif ch == '"'
            in_str = false
          end
        else
          case ch
          when '"' then in_str = true
          when '{' then depth += 1
          when '}'
            depth -= 1
            return s[start..i] if depth == 0
          end
        end
        i += 1
      end
      nil
    end

    private def args_summary(args : JSON::Any) : String
      if h = args.as_h?
        return "" if h.empty?
        "(" + h.map { |k, v| "#{k}=#{v}" }.join(", ") + ")"
      else
        "(#{args})"
      end
    end

    private def execute(client : Quartz::RPC::Client, tool : String, args : JSON::Any) : String
      case tool
      when "screen"
        frame = capture_frame(client)
        return "(no frame)" unless frame
        render_braille(frame)
      when "press"
        k = key_arg(args)
        client.gui_send_input(k, Quartz::RPC::Gui::InputType::PRESS)
        client.gui_send_input(k, Quartz::RPC::Gui::InputType::SHORT)
        client.gui_send_input(k, Quartz::RPC::Gui::InputType::RELEASE)
        "pressed #{args["key"]?}"
      when "long_press"
        k = key_arg(args)
        client.gui_send_input(k, Quartz::RPC::Gui::InputType::PRESS)
        client.gui_send_input(k, Quartz::RPC::Gui::InputType::LONG)
        client.gui_send_input(k, Quartz::RPC::Gui::InputType::RELEASE)
        "long-pressed #{args["key"]?}"
      when "sleep"
        ms = args["ms"]?.try(&.as_i?) || 200
        sleep ms.milliseconds
        "slept #{ms}ms"
      when "ls"
        path = args["path"]?.try(&.as_s) || "/ext"
        names = [] of String
        client.storage_list(path) { |f| names << "#{f.name} (#{f.type})" }
        names.first(40).join("\n")
      when "app_start"
        name = args["name"]?.try(&.as_s) || raise Error.new("app_start: missing name")
        a = args["args"]?.try(&.as_s) || ""
        client.app_start(name, a)
        "started #{name}"
      when "app_load"
        path = args["path"]?.try(&.as_s) || raise Error.new("app_load: missing path")
        client.app_load_file(path)
        "loaded #{path}"
      when "app_exit"
        client.app_exit
        "app exit sent"
      when "screenshot"
        path = args["path"]?.try(&.as_s) || "/tmp/quartz-agent-shot.png"
        frame = capture_frame(client)
        return "(no frame)" unless frame
        packed = Quartz::Macro.pack_pbm(frame)
        case ::File.extname(path).downcase
        when ".png"
          ::File.write(path, Quartz::PNG.encode_1bit(packed, 128, 64))
        when ".xbm"
          ::File.write(path, Quartz::Macro.render_xbm(frame, path))
        when ".raw"
          ::File.write(path, frame)
        else
          ::File.open(path, "wb") do |f|
            f.write("P4\n128 64\n".to_slice)
            f.write(packed)
          end
        end
        "saved #{path} (#{::File.size(path)} bytes)"
      when "info"
        pairs = [] of String
        client.device_info { |k, v| pairs << "#{k}=#{v}" if {"hardware_name", "firmware_commit", "firmware_version", "hardware_ver"}.includes?(k) }
        pairs.join(", ")
      else
        "error: unknown tool '#{tool}'"
      end
    rescue ex : Quartz::RPC::Error | Quartz::Error
      "error: #{ex.message}"
    end

    private def key_arg(args : JSON::Any) : Quartz::RPC::Gui::InputKey
      s = args["key"]?.try(&.as_s) || raise Error.new("missing key arg")
      case s.downcase
      when "up"    then Quartz::RPC::Gui::InputKey::UP
      when "down"  then Quartz::RPC::Gui::InputKey::DOWN
      when "left"  then Quartz::RPC::Gui::InputKey::LEFT
      when "right" then Quartz::RPC::Gui::InputKey::RIGHT
      when "ok"    then Quartz::RPC::Gui::InputKey::OK
      when "back"  then Quartz::RPC::Gui::InputKey::BACK
      else              raise Error.new("unknown key: #{s}")
      end
    end

    private def capture_frame(client : Quartz::RPC::Client) : Bytes?
      got = nil.as(Bytes?)
      begin
        client.screen_stream do |frame|
          got = frame.data
          client.screen_stream_stop
          break
        end
      rescue IO::Error | Quartz::RPC::Error
      end
      got
    end

    # 64x16 braille — small enough that a 7B model can reason about it.
    private def render_braille(data : Bytes) : String
      bits = {
        {0, 0} => 0, {0, 1} => 1, {0, 2} => 2, {0, 3} => 6,
        {1, 0} => 3, {1, 1} => 4, {1, 2} => 5, {1, 3} => 7,
      }
      io = String::Builder.new
      (0...16).each do |cy|
        (0...64).each do |cx|
          mask = 0_u8
          (0...2).each do |dx|
            (0...4).each do |dy|
              x = cx * 2 + dx
              y = cy * 4 + dy
              on = (data[(y >> 3) * 128 + x].to_u32 >> (y & 7)) & 1
              mask |= (1_u8 << bits[{dx, dy}]) if on == 1
            end
          end
          io << (0x2800 + mask).chr
        end
        io << '\n'
      end
      io.to_s
    end
  end
end
