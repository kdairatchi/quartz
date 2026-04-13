require "spec"
require "file_utils"
require "../src/quartz/config"

describe Quartz::Config do
  it "returns defaults when file is missing" do
    path = File.join(Dir.tempdir, "quartz-cfg-#{Random.rand(10_000)}.yml")
    cfg = Quartz::Config.load(path)
    cfg.default_variant.should eq("stock")
    cfg.default_channel.should eq("release")
    cfg.ai_backend.should eq("ollama")
    cfg.ollama_url.should eq("http://localhost:11434")
    cfg.default_port.should be_nil
    cfg.tap_registry.should eq([] of String)
  end

  it "loads values from a YAML file" do
    path = File.join(Dir.tempdir, "quartz-cfg-#{Random.rand(10_000)}.yml")
    File.write(path, <<-YAML)
    default_port: /dev/ttyACM3
    default_variant: rm
    ai_backend: claude
    tap_registry:
      - https://example.org/taps.json
    YAML
    begin
      cfg = Quartz::Config.load(path)
      cfg.default_port.should eq("/dev/ttyACM3")
      cfg.default_variant.should eq("rm")
      cfg.ai_backend.should eq("claude")
      cfg.tap_registry.should eq(["https://example.org/taps.json"])
      # Unset fields fall back to defaults.
      cfg.default_channel.should eq("release")
    ensure
      File.delete(path) if File.exists?(path)
    end
  end

  it "env vars override file values" do
    path = File.join(Dir.tempdir, "quartz-cfg-#{Random.rand(10_000)}.yml")
    File.write(path, "default_variant: stock\n")
    prev_variant = ENV["QUARTZ_DEFAULT_VARIANT"]?
    prev_backend = ENV["QUARTZ_AI_BACKEND"]?
    begin
      ENV["QUARTZ_DEFAULT_VARIANT"] = "xfw"
      ENV["QUARTZ_AI_BACKEND"] = "claude"
      cfg = Quartz::Config.load(path)
      cfg.default_variant.should eq("xfw")
      cfg.ai_backend.should eq("claude")
    ensure
      prev_variant ? (ENV["QUARTZ_DEFAULT_VARIANT"] = prev_variant) : ENV.delete("QUARTZ_DEFAULT_VARIANT")
      prev_backend ? (ENV["QUARTZ_AI_BACKEND"] = prev_backend) : ENV.delete("QUARTZ_AI_BACKEND")
      File.delete(path) if File.exists?(path)
    end
  end

  it "produces a parseable sample config" do
    sample = Quartz::Config.sample
    sample.should contain("ollama_model")
    # Sample should be valid YAML.
    YAML.parse(sample)
  end
end
