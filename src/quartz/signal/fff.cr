module Quartz
  module Signal
    # Flipper File Format (FFF) — line-oriented `Key: value` KV store.
    # Comments start with `#`. Blank lines are skipped.
    # Spec: https://github.com/flipperdevices/flipperzero-firmware (docs/file_formats)
    module FFF
      class ParseError < Exception; end

      # Parses into an ordered list of [key, value] pairs (keys may repeat).
      def self.parse(io : IO) : Array({String, String})
        pairs = [] of {String, String}
        io.each_line do |raw|
          line = raw.chomp
          next if line.empty?
          next if line.starts_with?("#")
          idx = line.index(':')
          raise ParseError.new("missing ':' in line: #{line.inspect}") unless idx
          key = line[0...idx].strip
          value = line[(idx + 1)..].lstrip
          pairs << {key, value}
        end
        pairs
      end

      def self.parse(source : String) : Array({String, String})
        parse(IO::Memory.new(source))
      end

      # Serialize ordered pairs back to FFF text.
      def self.dump(pairs : Array({String, String})) : String
        String.build do |io|
          pairs.each { |(k, v)| io << k << ": " << v << '\n' }
        end
      end

      # Parse hex-byte string ("AA BB 01") into Bytes.
      def self.hex_bytes(value : String) : Bytes
        parts = value.split.reject(&.empty?)
        Bytes.new(parts.size) do |i|
          p = parts[i]
          raise ParseError.new("bad hex byte: #{p.inspect}") unless p.size == 2
          p.to_u8(16)
        end
      end

      def self.dump_hex(bytes : Bytes) : String
        bytes.map { |b| "%02X" % b }.join(' ')
      end
    end
  end
end
