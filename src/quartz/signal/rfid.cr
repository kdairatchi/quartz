require "./fff"

module Quartz
  module Signal
    # Parser for Flipper Zero `.rfid` (125 kHz LF RFID) files.
    #
    # DATA ONLY. No emulation or write-to-tag helpers.
    module RFID
      struct File
        property filetype : String
        property version : String
        property key_type : String
        property data : Bytes
        property extra : Array({String, String})

        def initialize(@filetype, @version, @key_type, @data,
                       @extra = [] of {String, String})
        end

        def dump : String
          pairs = [] of {String, String}
          pairs << {"Filetype", filetype}
          pairs << {"Version", version}
          pairs << {"Key type", key_type}
          pairs << {"Data", FFF.dump_hex(data)}
          pairs.concat(extra)
          FFF.dump(pairs)
        end
      end

      def self.parse(source : String | IO) : File
        pairs = FFF.parse(source.is_a?(String) ? IO::Memory.new(source) : source)
        filetype = ""
        version = ""
        key_type = ""
        data = Bytes.empty
        extra = [] of {String, String}
        pairs.each do |(k, v)|
          case k
          when "Filetype" then filetype = v
          when "Version"  then version = v
          when "Key type" then key_type = v
          when "Data"     then data = FFF.hex_bytes(v)
          else                 extra << {k, v}
          end
        end
        File.new(filetype, version, key_type, data, extra)
      end

      def self.load(path : String) : File
        ::File.open(path) { |f| parse(f) }
      end
    end
  end
end
