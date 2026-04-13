module Quartz
  module AI
    class Router
      ENV_KEY = "QUARTZ_AI"

      getter backend : String

      def initialize(@backend : String = ENV.fetch(ENV_KEY, "ollama"))
      end

      def complete(prompt : String) : String
        case @backend
        when "ollama" then Ollama.new.complete(prompt)
        when "claude" then Claude.new.complete(prompt)
        else
          raise ArgumentError.new("unknown backend: #{@backend} (set #{ENV_KEY}=ollama|claude)")
        end
      end
    end
  end
end
