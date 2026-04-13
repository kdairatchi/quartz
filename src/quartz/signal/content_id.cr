require "digest/sha256"

module Quartz
  module Signal
    # Content-addressed identifier for signal captures.
    #
    # Canonical form:
    #   * read bytes as UTF-8 text
    #   * normalize line endings (\r\n and \r → \n)
    #   * strip trailing whitespace from every line
    #   * strip trailing blank lines
    #   * ensure the result ends with a single \n if it had any content
    #
    # Two semantically equal FFF captures with different trailing whitespace
    # or CRLF/LF endings yield the same ContentId. This is the foundation for
    # federated taps (content-addressed sharing).
    module ContentId
      PREFIX = "q1:"

      def self.of(path : String) : String
        of_bytes(::File.read(path).to_slice)
      end

      def self.of_io(io : IO) : String
        of_bytes(io.gets_to_end.to_slice)
      end

      def self.of_bytes(bytes : Bytes) : String
        canonical = canonicalize(String.new(bytes))
        digest = Digest::SHA256.hexdigest(canonical)
        PREFIX + digest
      end

      def self.canonicalize(text : String) : String
        normalized = text.gsub("\r\n", "\n").gsub('\r', '\n')
        lines = normalized.split('\n').map(&.rstrip)
        while !lines.empty? && lines.last.empty?
          lines.pop
        end
        return "" if lines.empty?
        lines.join('\n') + "\n"
      end
    end
  end
end
