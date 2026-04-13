require "yaml"

module Quartz
  class Config
    include YAML::Serializable

    property default_port : String? = nil
    property default_variant : String = "stock"
    property default_channel : String = "release"
    property ai_backend : String = "ollama"
    property ollama_url : String = "http://localhost:11434"
    property ollama_model : String = "qwen2.5-coder:7b"
    property sdk_cache : String = "~/.quartz/sdk"
    property tap_registry : Array(String) = [] of String

    def initialize
    end

    # Default config file path. Respects XDG_CONFIG_HOME.
    def self.default_path : String
      base = ENV["XDG_CONFIG_HOME"]? || File.join(Path.home.to_s, ".config")
      File.join(base, "quartz", "config.yml")
    end

    # Loads config from disk (or defaults), then applies env-var overrides.
    # Merge precedence (low → high): defaults, file, env. CLI overrides are
    # applied by the caller after `load`.
    def self.load(path : String? = nil) : Config
      path ||= default_path
      cfg =
        if File.exists?(path)
          from_yaml(File.read(path))
        else
          new
        end
      cfg.apply_env!
      cfg
    end

    def apply_env! : self
      if v = ENV["QUARTZ_DEFAULT_PORT"]?
        self.default_port = v
      end
      if v = ENV["QUARTZ_DEFAULT_VARIANT"]?
        self.default_variant = v
      end
      if v = ENV["QUARTZ_DEFAULT_CHANNEL"]?
        self.default_channel = v
      end
      if v = ENV["QUARTZ_AI_BACKEND"]?
        self.ai_backend = v
      end
      if v = ENV["QUARTZ_OLLAMA_URL"]?
        self.ollama_url = v
      end
      if v = ENV["QUARTZ_OLLAMA_MODEL"]?
        self.ollama_model = v
      end
      if v = ENV["QUARTZ_SDK_CACHE"]?
        self.sdk_cache = v
      end
      self
    end

    # Expands ~ in path-style config values.
    def sdk_cache_expanded : String
      expand_path(sdk_cache)
    end

    private def expand_path(p : String) : String
      return p unless p.starts_with?("~")
      rest = p.lchop("~")
      File.join(Path.home.to_s, rest.lchop('/'))
    end

    # Sample config YAML for `quartz init --config`.
    def self.sample : String
      <<-YAML
      # ~/.config/quartz/config.yml
      # All fields are optional — shown values are defaults.

      # default_port: /dev/ttyACM0
      default_variant: stock       # stock | rm | xfw
      default_channel: release     # release | rc | dev
      ai_backend: ollama           # ollama | claude
      ollama_url: http://localhost:11434
      ollama_model: qwen2.5-coder:7b
      sdk_cache: ~/.quartz/sdk
      tap_registry: []
      YAML
    end
  end
end
