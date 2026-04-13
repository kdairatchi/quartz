module Quartz
  module SDK
    # Parsed sdk.opts from a Flipper SDK tarball.
    #
    # sdk.opts is a plain text key=value file shipped at the root of
    # flipper-z-f7-sdk-<channel>.zip. Values may be quoted; comments (#...) are ignored.
    struct Manifest
      getter api_version : String
      getter hardware_target : String
      getter sdk_symbols : String
      getter cc_args : String?
      getter linker_args : String?
      getter raw : Hash(String, String)

      def initialize(@api_version, @hardware_target, @sdk_symbols, @cc_args = nil, @linker_args = nil, @raw = {} of String => String)
      end

      def self.parse(source : String) : Manifest
        raw = {} of String => String
        source.each_line do |line|
          stripped = line.strip
          next if stripped.empty?
          next if stripped.starts_with?('#')
          eq = stripped.index('=')
          next unless eq
          key = stripped[0...eq].strip
          value = stripped[(eq + 1)..].strip
          value = unquote(value)
          raw[key] = value
        end

        api_version = raw["SDK_API_VERSION"]? || raw["API_VERSION"]? || raw["api_version"]? || ""
        hw = raw["HARDWARE_TARGET"]? || raw["hardware_target"]? || ""
        syms = raw["SDK_SYMBOLS"]? || raw["sdk_symbols"]? || ""
        cc = raw["CC_ARGS"]? || raw["cc_args"]?
        ld = raw["LINKER_ARGS"]? || raw["linker_args"]?

        Manifest.new(api_version, hw, syms, cc, ld, raw)
      end

      private def self.unquote(s : String) : String
        return s if s.size < 2
        if (s.starts_with?('"') && s.ends_with?('"')) ||
           (s.starts_with?('\'') && s.ends_with?('\''))
          s[1...-1]
        else
          s
        end
      end
    end
  end
end
