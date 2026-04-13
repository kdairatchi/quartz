module Quartz
  module AI
    # TODO: OAuth device flow against console.anthropic.com, token cache in
    # ~/.config/quartz/claude.json, refresh on 401. Not wired yet.
    class Claude
      def complete(prompt : String) : String
        raise NotImplementedError.new("Claude backend pending OAuth device flow")
      end
    end
  end
end
