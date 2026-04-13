require "http/client"
require "json"

module Quartz
  module AI
    class Ollama
      DEFAULT_URL   = "http://localhost:11434"
      DEFAULT_MODEL = "qwen2.5-coder:7b"

      getter url : String
      getter model : String

      def initialize(@url : String = ENV.fetch("QUARTZ_OLLAMA_URL", DEFAULT_URL),
                     @model : String = ENV.fetch("QUARTZ_OLLAMA_MODEL", DEFAULT_MODEL))
      end

      def complete(prompt : String) : String
        body = {model: @model, prompt: prompt, stream: false}.to_json
        res = HTTP::Client.post("#{@url}/api/generate",
          headers: HTTP::Headers{"Content-Type" => "application/json"},
          body: body)
        raise IO::Error.new("ollama: #{res.status_code}") unless res.success?
        JSON.parse(res.body)["response"].as_s
      end
    end
  end
end
