require "http/client"
require "json"
require "uri"

module Quartz
  module AI
    class Ollama
      DEFAULT_URL   = "http://localhost:11434"
      DEFAULT_MODEL = "qwen2.5-coder:7b"

      class UnsafeUrlError < Quartz::Error; end

      getter url : String
      getter model : String

      def initialize(@url : String = ENV.fetch("QUARTZ_OLLAMA_URL", DEFAULT_URL),
                     @model : String = ENV.fetch("QUARTZ_OLLAMA_MODEL", DEFAULT_MODEL))
        assert_safe!(@url)
      end

      # Ollama must be local or an explicitly allowlisted host. We refuse to fetch
      # from arbitrary URLs to block prompt-controlled SSRF (attacker supplies a URL
      # via config and we'd gladly POST a prompt to it).
      private def assert_safe!(url : String)
        uri = URI.parse(url)
        host = uri.host.to_s.downcase
        raise UnsafeUrlError.new("blank host: #{url}") if host.empty?
        allowed_extra = (ENV["QUARTZ_OLLAMA_HOSTS"]? || "").split(',').map(&.strip.downcase).reject(&.empty?)
        local = {"localhost", "127.0.0.1", "::1", "0.0.0.0"}
        unless local.includes?(host) || allowed_extra.includes?(host)
          raise UnsafeUrlError.new("ollama host not in allowlist: #{host} (set QUARTZ_OLLAMA_HOSTS)")
        end
      end

      def complete(prompt : String) : String
        body = {model: @model, prompt: prompt, stream: false}.to_json
        res = HTTP::Client.post("#{@url}/api/generate",
          headers: HTTP::Headers{"Content-Type" => "application/json"},
          body: body)
        unless res.success?
          detail = begin
            JSON.parse(res.body)["error"]?.try(&.as_s) || res.body
          rescue
            res.body
          end
          hint = res.status_code == 404 ? " — model '#{@model}' not found. Run: ollama list" : ""
          raise IO::Error.new("ollama #{res.status_code}: #{detail}#{hint}")
        end
        JSON.parse(res.body)["response"].as_s
      end
    end
  end
end
