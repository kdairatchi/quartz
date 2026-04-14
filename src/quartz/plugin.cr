require "yaml"
require "file_utils"
require "./macro"

module Quartz
  # Plugin: a YAML-declared bundle of new `quartz` subcommands built out of
  # existing macro step types. Drop `foo.yml` into ~/.quartz/plugins/ and it
  # registers as `quartz foo <args>` — no recompile.
  #
  # Schema (see examples/plugins/*.yml):
  #
  #   name: nfc-dump
  #   description: sample NFC workflow
  #   version: 1.0.0
  #   commands:
  #     - name: nfc-dump
  #       description: open NFC, snapshot, exit
  #       steps:
  #         - app_start: "NFC"
  #         - sleep: 1000
  #         - screenshot: "/tmp/nfc.png"
  #         - app_exit: true
  #
  # A plugin file can declare multiple commands. Each command's `steps` are
  # executed by the same engine as a saved macro (Quartz::Macro#dispatch),
  # so the action vocabulary is identical — no surprises.
  module Plugin
    extend self

    class Error < Quartz::Error; end

    record Command,
      name : String,
      description : String,
      steps : Array(Hash(String, YAML::Any))

    record Manifest,
      name : String,
      description : String,
      version : String,
      source_path : String,
      commands : Array(Command)

    def library_dir : String
      ENV["QUARTZ_PLUGIN_DIR"]? || File.expand_path("~/.quartz/plugins", home: true)
    end

    def ensure_library_dir : String
      dir = library_dir
      FileUtils.mkdir_p(dir) unless Dir.exists?(dir)
      dir
    end

    # Load every plugin in the library. Broken manifests are reported but do
    # not abort the CLI — one bad file shouldn't wedge quartz.
    def load_all(warn : IO = STDERR) : Array(Manifest)
      return [] of Manifest unless Dir.exists?(library_dir)
      Dir.glob(File.join(library_dir, "*.yml")).compact_map do |path|
        begin
          parse(path)
        rescue ex : Error | YAML::ParseException
          warn.puts "plugin: skipping #{File.basename(path)}: #{ex.message}"
          nil
        end
      end
    end

    def parse(path : String) : Manifest
      doc = YAML.parse(File.read(path))
      name = doc["name"]?.try(&.as_s) || raise Error.new("missing 'name'")
      desc = doc["description"]?.try(&.as_s) || ""
      version = doc["version"]?.try(&.as_s) || "0.0.0"
      cmds_any = doc["commands"]?.try(&.as_a) || [] of YAML::Any
      commands = cmds_any.map_with_index do |c, i|
        h = c.as_h? || raise Error.new("commands[#{i}] must be a mapping")
        cname = h["name"]?.try(&.as_s) || raise Error.new("commands[#{i}] missing 'name'")
        validate_command_name(cname)
        cdesc = h["description"]?.try(&.as_s) || ""
        steps_any = h["steps"]?.try(&.as_a) || raise Error.new("commands[#{i}] missing 'steps'")
        steps = [] of Hash(String, YAML::Any)
        steps_any.each_with_index do |s, j|
          sh = s.as_h? || raise Error.new("commands[#{i}].steps[#{j}] must be a mapping")
          sh.each do |k, v|
            steps << {k.as_s => v}
          end
        end
        Command.new(cname, cdesc, steps)
      end
      Manifest.new(name, desc, version, path, commands)
    end

    # Install a plugin file by copying it into the library. Refuses to
    # overwrite unless `force` is true so a typo can't blow away user state.
    def install(src_path : String, force : Bool = false) : String
      raise Error.new("source not found: #{src_path}") unless File.exists?(src_path)
      # Validate before installing so garbage never lands in the library.
      parse(src_path)
      ensure_library_dir
      dest = File.join(library_dir, File.basename(src_path))
      if File.exists?(dest) && !force
        raise Error.new("already installed: #{dest} (use --force to overwrite)")
      end
      FileUtils.cp(src_path, dest)
      dest
    end

    def uninstall(name : String) : Bool
      # Match by manifest name OR filename stem so users can say either.
      target = load_all(IO::Memory.new).find { |m| m.name == name }
      path = target.try(&.source_path) || File.join(library_dir, "#{name}.yml")
      return false unless File.exists?(path)
      File.delete(path)
      true
    end

    # Find the plugin command that owns `subcommand`, if any.
    def find_command(manifests : Array(Manifest), subcommand : String) : {Manifest, Command}?
      manifests.each do |m|
        if cmd = m.commands.find { |c| c.name == subcommand }
          return {m, cmd}
        end
      end
      nil
    end

    # Execute a plugin command's steps against a live RPC client by handing
    # them to the Macro replay engine — plugin authors don't have to learn
    # two vocabularies.
    def run(manifest : Manifest, cmd : Command, client : Quartz::RPC::Client, & : String ->) : Nil
      # Hand the steps to Macro.save (same YAML engine the rest of the tool
      # uses) via a throwaway name, then replay.
      tmp_name = ".__plugin_#{manifest.name}_#{cmd.name}_#{Process.pid}"
      Quartz::Macro.save(tmp_name, cmd.steps, "plugin #{manifest.name}:#{cmd.name}")
      begin
        Quartz::Macro.play(client, tmp_name) { |line| yield line }
      ensure
        path = Quartz::Macro.path_for(tmp_name)
        File.delete(path) if File.exists?(path)
      end
    end

    private def validate_command_name(name : String) : Nil
      unless name =~ /\A[a-z][a-z0-9-]*\z/
        raise Error.new("command name '#{name}' must match [a-z][a-z0-9-]*")
      end
      # Don't let a plugin shadow a core subcommand. This is checked here in
      # addition to the CLI dispatch order so broken plugins fail loudly at
      # load time, not silently at invocation.
      if Quartz::CLI::SUBCOMMANDS.includes?(name)
        raise Error.new("command name '#{name}' conflicts with a built-in subcommand")
      end
    end
  end
end
