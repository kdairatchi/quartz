module Quartz
  module Build
    # Parses the firmware's `api_symbols.csv`, the file ufbt uses to derive
    # the API version a .fap is built against.
    #
    # Format (header row + entries):
    #
    #   entry,status,name,type,params
    #   Version,+,87.1,,
    #   Header,+,applications/services/bt/bt_service/bt.h,,
    #   ...
    #
    # We only need the `Version` row — the `name` column holds `MAJOR.MINOR`.
    # Symbol/header resolution is a separate problem (milestone 4).
    struct ApiSymbols
      getter api_major : UInt16
      getter api_minor : UInt16

      def initialize(@api_major : UInt16, @api_minor : UInt16)
      end

      def self.load(path : String) : ApiSymbols
        unless ::File.exists?(path)
          raise Quartz::Build::Error.new("api_symbols.csv not found: #{path}")
        end
        parse(::File.read(path))
      end

      def self.parse(raw : String) : ApiSymbols
        raw.each_line do |line|
          # First column is `entry`. Versioned fields live in row whose first
          # cell == "Version". Bail on the first match — there's only one.
          cells = line.split(',', 5)
          next if cells.size < 3
          next unless cells[0] == "Version"

          version = cells[2].strip
          parts = version.split('.', 2)
          raise Quartz::Build::Error.new("malformed Version row: #{line.inspect}") if parts.size != 2
          major = parts[0].to_u16? || raise Quartz::Build::Error.new("non-numeric api_major: #{parts[0].inspect}")
          minor = parts[1].to_u16? || raise Quartz::Build::Error.new("non-numeric api_minor: #{parts[1].inspect}")
          return new(major, minor)
        end
        raise Quartz::Build::Error.new("no Version row in api_symbols.csv")
      end
    end
  end
end
