require "./spec_helper"
require "file_utils"

describe Quartz::Plugin do
  it "parses a valid plugin manifest" do
    path = File.expand_path("../examples/plugins/nfc-snap.yml", __DIR__)
    m = Quartz::Plugin.parse(path)
    m.name.should eq "nfc-snap"
    m.commands.size.should eq 2
    m.commands.first.name.should eq "nfc-snap"
    m.commands.first.steps.any? { |s| s.has_key?("app_start") }.should be_true
  end

  it "rejects a command name that shadows a built-in" do
    dir = File.tempname("quartz-plugins")
    FileUtils.mkdir_p(dir)
    path = File.join(dir, "bad.yml")
    File.write(path, <<-YAML)
    name: bad
    commands:
      - name: rpc
        steps:
          - press: ok
    YAML
    expect_raises(Quartz::Plugin::Error, /conflicts with a built-in/) do
      Quartz::Plugin.parse(path)
    end
  ensure
    FileUtils.rm_rf(dir) if dir && Dir.exists?(dir)
  end

  it "rejects a command name with invalid characters" do
    dir = File.tempname("quartz-plugins")
    FileUtils.mkdir_p(dir)
    path = File.join(dir, "bad.yml")
    File.write(path, <<-YAML)
    name: bad
    commands:
      - name: Bad_Name
        steps:
          - press: ok
    YAML
    expect_raises(Quartz::Plugin::Error, /must match/) do
      Quartz::Plugin.parse(path)
    end
  ensure
    FileUtils.rm_rf(dir) if dir && Dir.exists?(dir)
  end

  it "install validates before copying — garbage stays out of plibrary" do
    plib = File.tempname("quartz-plugin-plib")
    FileUtils.mkdir_p(plib)
    ENV["QUARTZ_PLUGIN_DIR"] = plib
    src = File.tempname("quartz-bad") + ".yml"
    File.write(src, "not: a: real: manifest")
    expect_raises(Exception) do
      Quartz::Plugin.install(src)
    end
    Dir.children(plib).should be_empty
  ensure
    ENV.delete("QUARTZ_PLUGIN_DIR")
    FileUtils.rm_rf(plib) if plib && Dir.exists?(plib)
    File.delete(src) if src && File.exists?(src)
  end
end
