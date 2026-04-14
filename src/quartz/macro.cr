require "yaml"
require "file_utils"
require "./rpc/client"

module Quartz
  # Macro: a scripted sequence of RPC actions persisted as YAML.
  #
  # Library of addons (recordable/editable/replayable) for driving a Flipper
  # from the host. Each step is one of:
  #   - press:       <up|down|left|right|ok|back>    (press+short+release burst)
  #   - long:        <key>                           (press+long+release)
  #   - sleep:       <milliseconds>
  #   - screenshot:  <out_path.pbm|xbm|raw>
  #   - alert:       true
  #   - app_start:   "name"                          (or: {name: "...", args: "..."})
  #   - app_load:    "/ext/apps/Tools/foo.fap"
  #   - app_exit:    true
  module Macro
    extend self

    class Error < Quartz::Error
    end

    # Default macro library lives next to the user config. Override with
    # QUARTZ_MACRO_DIR for portable / project-local libraries.
    def library_dir : String
      ENV["QUARTZ_MACRO_DIR"]? || File.expand_path("~/.quartz/macros", home: true)
    end

    def ensure_library_dir : String
      dir = library_dir
      FileUtils.mkdir_p(dir) unless Dir.exists?(dir)
      dir
    end

    def path_for(name : String) : String
      File.join(library_dir, "#{name}.yml")
    end

    def list : Array(String)
      return [] of String unless Dir.exists?(library_dir)
      Dir.children(library_dir)
        .select(&.ends_with?(".yml"))
        .map { |f| f[0...-4] }
        .sort!
    end

    def load(name : String) : YAML::Any
      path = path_for(name)
      raise Error.new("macro not found: #{name}") unless File.exists?(path)
      YAML.parse(File.read(path))
    end

    # Persist `steps` as YAML. Overwrites any existing macro with the same name.
    def save(name : String, steps : Array(Hash(String, YAML::Any)), description : String = "") : String
      ensure_library_dir
      path = path_for(name)
      File.open(path, "w") do |f|
        f.puts "name: #{name}"
        f.puts "description: #{description}" unless description.empty?
        f.puts "steps:"
        steps.each do |step|
          step.each do |k, v|
            f.puts "  - #{k}: #{format_value(v)}"
          end
        end
      end
      path
    end

    def delete(name : String) : Bool
      path = path_for(name)
      return false unless File.exists?(path)
      File.delete(path)
      true
    end

    # Replay `name` against an open RPC client. `speed` > 1.0 compresses
    # sleep durations (2.0 = twice as fast); <1.0 slows them down.
    def play(client : Quartz::RPC::Client, name : String, speed : Float64 = 1.0, & : String ->) : Nil
      doc = load(name)
      steps = doc["steps"]?.try(&.as_a) || raise Error.new("macro #{name}: missing 'steps'")
      steps.each_with_index do |step, i|
        raw = step.as_h
        raw.each do |key_any, val|
          action = key_any.as_s
          yield "step #{i + 1}/#{steps.size}: #{action} #{compact(val)}"
          dispatch(client, action, val, speed)
        end
      end
    end

    private def dispatch(client : Quartz::RPC::Client, action : String, val : YAML::Any, speed : Float64) : Nil
      case action
      when "press"
        k = key(val.as_s)
        client.gui_send_input(k, Quartz::RPC::Gui::InputType::PRESS)
        client.gui_send_input(k, Quartz::RPC::Gui::InputType::SHORT)
        client.gui_send_input(k, Quartz::RPC::Gui::InputType::RELEASE)
      when "long"
        k = key(val.as_s)
        client.gui_send_input(k, Quartz::RPC::Gui::InputType::PRESS)
        client.gui_send_input(k, Quartz::RPC::Gui::InputType::LONG)
        client.gui_send_input(k, Quartz::RPC::Gui::InputType::RELEASE)
      when "sleep"
        ms = val.as_i? || val.as_i64?.try(&.to_i) || raise Error.new("sleep: expected integer ms")
        scaled = (ms / speed).to_i
        sleep scaled.milliseconds if scaled > 0
      when "screenshot"
        path = val.as_s
        got = nil.as(Bytes?)
        begin
          client.screen_stream do |frame|
            got = frame.data
            client.screen_stream_stop
            break
          end
        rescue IO::Error | Quartz::RPC::Error
        end
        data = got
        raise Error.new("screenshot: no frame") unless data && data.size >= 1024
        write_screenshot(path, data)
      when "alert"
        client.play_alert if val.as_bool? != false
      when "app_start"
        if h = val.as_h?
          client.app_start(h["name"].as_s, h["args"]?.try(&.as_s) || "")
        else
          client.app_start(val.as_s)
        end
      when "app_load"
        client.app_load_file(val.as_s)
      when "app_exit"
        client.app_exit if val.as_bool? != false
      else
        raise Error.new("unknown action: #{action}")
      end
    end

    private def key(s : String) : Quartz::RPC::Gui::InputKey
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

    private def format_value(v : YAML::Any) : String
      if s = v.as_s?
        s.includes?(":") || s.includes?("#") || s.starts_with?(" ") ? s.inspect : s
      elsif (b = v.as_bool?).is_a?(Bool)
        b.to_s
      elsif i = v.as_i64?
        i.to_s
      else
        v.to_yaml.strip
      end
    end

    private def compact(v : YAML::Any) : String
      if s = v.as_s?
        s
      elsif (b = v.as_bool?).is_a?(Bool)
        b.to_s
      elsif i = v.as_i64?
        i.to_s
      else
        v.to_s
      end
    end

    private def write_screenshot(path : String, data : Bytes) : Nil
      case File.extname(path).downcase
      when ".xbm"
        File.write(path, Quartz::Macro.render_xbm(data, path))
      when ".raw"
        File.write(path, data)
      when ".png"
        File.write(path, Quartz::PNG.encode_1bit(pack_pbm(data), 128, 64))
      else
        File.open(path, "wb") do |f|
          f.write("P4\n128 64\n".to_slice)
          f.write(pack_pbm(data))
        end
      end
    end

    def pack_pbm(data : Bytes) : Bytes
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

    def render_xbm(data : Bytes, path : String) : String
      name = File.basename(path, File.extname(path)).gsub(/[^a-zA-Z0-9_]/, "_")
      packed = pack_pbm(data)
      io = String::Builder.new
      io << "#define #{name}_width 128\n"
      io << "#define #{name}_height 64\n"
      io << "static unsigned char #{name}_bits[] = {\n  "
      packed.each_with_index do |b, i|
        flipped = 0_u8
        (0...8).each { |k| flipped |= (((b.to_u32 >> (7 - k)) & 1).to_u8 << k) }
        io << sprintf("0x%02x", flipped)
        io << "," unless i == packed.size - 1
        io << (i % 12 == 11 ? "\n  " : " ")
      end
      io << "\n};\n"
      io.to_s
    end
  end
end
