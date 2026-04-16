module Quartz
  module Build
    # Parses the firmware's `api_symbols.csv`.
    #
    # Format (header row + entries):
    #
    #   entry,status,name,type,params
    #   Version,+,87.1,,
    #   Header,+,applications/services/bt/bt_service/bt.h,,
    #   Function,+,furi_record_open,,
    #   Variable,+,furi_hal_rtc_datetime,,
    #
    # status "+" = available; "-" = deprecated/removed (excluded from stubs).
    struct ApiSymbols
      getter api_major : UInt16
      getter api_minor : UInt16
      # Names of exported firmware functions (status "+" only).
      getter functions : Array(String)
      # Names of exported firmware variables (status "+" only).
      getter variables : Array(String)

      def initialize(@api_major : UInt16, @api_minor : UInt16,
                     @functions : Array(String) = [] of String,
                     @variables : Array(String) = [] of String)
      end

      # True when the CSV contained at least one Function or Variable entry.
      def has_symbols? : Bool
        !@functions.empty? || !@variables.empty?
      end

      def self.load(path : String) : ApiSymbols
        unless ::File.exists?(path)
          raise Quartz::Build::Error.new("api_symbols.csv not found: #{path}")
        end
        parse(::File.read(path))
      end

      def self.parse(raw : String) : ApiSymbols
        api_major = nil.as(UInt16?)
        api_minor = nil.as(UInt16?)
        functions = [] of String
        variables = [] of String

        raw.each_line do |line|
          cells = line.split(',', 5)
          next if cells.size < 3
          entry  = cells[0]
          status = cells[1]
          name   = cells[2].strip
          next if name.empty?

          case entry
          when "Version"
            parts = name.split('.', 2)
            raise Quartz::Build::Error.new("malformed Version row: #{line.inspect}") if parts.size != 2
            api_major = parts[0].to_u16? || raise Quartz::Build::Error.new("non-numeric api_major: #{parts[0].inspect}")
            api_minor = parts[1].to_u16? || raise Quartz::Build::Error.new("non-numeric api_minor: #{parts[1].inspect}")
          when "Function"
            functions << name if status == "+"
          when "Variable"
            variables << name if status == "+"
          end
        end

        raise Quartz::Build::Error.new("no Version row in api_symbols.csv") unless api_major && api_minor
        new(api_major.not_nil!, api_minor.not_nil!, functions, variables)
      end
    end
  end
end
