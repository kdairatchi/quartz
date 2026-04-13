require "./fff"

module Quartz
  module Signal
    # Parser for Flipper Zero `.sub` Sub-GHz capture files.
    #
    # DATA ONLY. This parser reads and round-trips file contents. It does NOT
    # decode rolling codes, generate replay frames, emit RF, or derive keys.
    # RF transmission on most Sub-GHz bands is regulated (FCC Part 15,
    # ETSI EN 300 220, etc.) and replay of third-party captures may be illegal
    # depending on jurisdiction. Phase 4 replay features will ship behind an
    # explicit legal gate.
    module SubGhz
      struct File
        property filetype : String
        property version : String
        property frequency : UInt32
        property preset : String?
        property protocol : String?
        property extra : Array({String, String})

        def initialize(@filetype, @version, @frequency,
                       @preset = nil, @protocol = nil,
                       @extra = [] of {String, String})
        end

        def dump : String
          pairs = [] of {String, String}
          pairs << {"Filetype", filetype}
          pairs << {"Version", version}
          pairs << {"Frequency", frequency.to_s}
          if p = preset
            pairs << {"Preset", p}
          end
          if pr = protocol
            pairs << {"Protocol", pr}
          end
          pairs.concat(extra)
          FFF.dump(pairs)
        end
      end

      def self.parse(source : String | IO) : File
        pairs = FFF.parse(source.is_a?(String) ? IO::Memory.new(source) : source)
        raise FFF::ParseError.new("empty .sub file") if pairs.empty?

        filetype = pairs[0]
        raise FFF::ParseError.new("expected Filetype header, got #{filetype[0].inspect}") unless filetype[0] == "Filetype"

        version = pairs[1]? || raise FFF::ParseError.new("missing Version")
        raise FFF::ParseError.new("expected Version line") unless version[0] == "Version"

        freq = pairs[2]? || raise FFF::ParseError.new("missing Frequency")
        raise FFF::ParseError.new("expected Frequency line") unless freq[0] == "Frequency"
        frequency = freq[1].to_u32

        preset = nil
        protocol = nil
        extra = [] of {String, String}
        pairs[3..].each do |(k, v)|
          case k
          when "Preset"   then preset = v
          when "Protocol" then protocol = v
          else
            extra << {k, v}
          end
        end

        File.new(filetype[1], version[1], frequency, preset, protocol, extra)
      end

      def self.load(path : String) : File
        ::File.open(path) { |f| parse(f) }
      end
    end
  end
end
