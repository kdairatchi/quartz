require "./integration_helper_spec"

describe "integration: config precedence" do
  it "returns defaults when no file exists and no env set" do
    %w[QUARTZ_DEFAULT_PORT QUARTZ_DEFAULT_VARIANT QUARTZ_DEFAULT_CHANNEL
      QUARTZ_AI_BACKEND QUARTZ_OLLAMA_URL QUARTZ_OLLAMA_MODEL
      QUARTZ_SDK_CACHE].each { |k| ENV.delete(k) }

    path = File.tempname("quartz-cfg", ".yml")
    cfg = Quartz::Config.load(path)
    cfg.default_variant.should eq "stock"
    cfg.default_channel.should eq "release"
    cfg.ai_backend.should eq "ollama"
  end

  it "loads values from file" do
    path = File.tempname("quartz-cfg", ".yml")
    File.write(path, <<-YAML)
    default_variant: momentum
    default_channel: dev
    ai_backend: claude
    YAML
    begin
      cfg = Quartz::Config.load(path)
      cfg.default_variant.should eq "momentum"
      cfg.default_channel.should eq "dev"
      cfg.ai_backend.should eq "claude"
    ensure
      File.delete(path) if File.exists?(path)
    end
  end

  it "env overrides file values" do
    path = File.tempname("quartz-cfg", ".yml")
    File.write(path, "default_variant: stock\n")
    ENV["QUARTZ_DEFAULT_VARIANT"] = "unleashed"
    ENV["QUARTZ_OLLAMA_MODEL"] = "llama3:8b"
    begin
      cfg = Quartz::Config.load(path)
      cfg.default_variant.should eq "unleashed"
      cfg.ollama_model.should eq "llama3:8b"
    ensure
      ENV.delete("QUARTZ_DEFAULT_VARIANT")
      ENV.delete("QUARTZ_OLLAMA_MODEL")
      File.delete(path) if File.exists?(path)
    end
  end

  it "expands ~ in sdk_cache" do
    ENV.delete("QUARTZ_SDK_CACHE")
    cfg = Quartz::Config.new
    cfg.sdk_cache = "~/my-sdk"
    cfg.sdk_cache_expanded.should_not start_with("~")
    cfg.sdk_cache_expanded.should end_with("my-sdk")
  end
end
