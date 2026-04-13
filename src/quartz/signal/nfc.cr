require "./fff"

module Quartz
  module Signal
    # Parser for Flipper Zero `.nfc` files (FFF format).
    #
    # DATA ONLY. Parses dumps; does not emulate, clone, or bypass any
    # authentication/encryption. Cloning credential-bearing NFC tags you do
    # not own is illegal in many jurisdictions.
    module NFC
      struct File
        property filetype : String
        property version : String
        property device_type : String
        property uid : Bytes
        property atqa : Bytes?
        property sak : UInt8?
        property blocks : Hash(Int32, Bytes)
        property extra : Array({String, String})

        def initialize(@filetype, @version, @device_type, @uid,
                       @atqa = nil, @sak = nil,
                       @blocks = {} of Int32 => Bytes,
                       @extra = [] of {String, String})
        end

        def dump : String
          pairs = [] of {String, String}
          pairs << {"Filetype", filetype}
          pairs << {"Version", version}
          pairs << {"Device type", device_type}
          pairs << {"UID", FFF.dump_hex(uid)}
          if a = atqa
            pairs << {"ATQA", FFF.dump_hex(a)}
          end
          if s = sak
            pairs << {"SAK", "%02X" % s}
          end
          blocks.keys.sort!.each do |idx|
            pairs << {"Block #{idx}", FFF.dump_hex(blocks[idx])}
          end
          pairs.concat(extra)
          FFF.dump(pairs)
        end
      end

      BLOCK_RE = /^Block\s+(\d+)$/

      def self.parse(source : String | IO) : File
        pairs = FFF.parse(source.is_a?(String) ? IO::Memory.new(source) : source)
        raise FFF::ParseError.new("empty .nfc file") if pairs.size < 3

        filetype = pairs[0][1]
        version = pairs[1][1]
        device_type = ""
        uid = Bytes.empty
        atqa = nil
        sak = nil
        blocks = {} of Int32 => Bytes
        extra = [] of {String, String}

        pairs[2..].each do |(k, v)|
          case k
          when "Device type" then device_type = v
          when "UID"         then uid = FFF.hex_bytes(v)
          when "ATQA"        then atqa = FFF.hex_bytes(v)
          when "SAK"         then sak = v.strip.to_u8(16)
          else
            if m = BLOCK_RE.match(k)
              blocks[m[1].to_i] = FFF.hex_bytes(v)
            else
              extra << {k, v}
            end
          end
        end

        File.new(filetype, version, device_type, uid, atqa, sak, blocks, extra)
      end

      def self.load(path : String) : File
        ::File.open(path) { |f| parse(f) }
      end
    end
  end
end
