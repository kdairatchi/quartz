require "./fff"

module Quartz
  module Signal
    # Parser for Flipper Zero `.ir` infrared remote files.
    # An `.ir` file contains a 2-line FFF header followed by N signal blocks.
    # Each block starts with `name: <...>` and is either:
    #   * parsed: `type: parsed` + `protocol:` + `address:` + `command:`
    #   * raw:    `type: raw`    + `frequency:` + `duty_cycle:` + `data:`
    #
    # DATA ONLY. No IR emission helpers here.
    module Infrared
      struct Signal
        property name : String
        property type : String
        property fields : Array({String, String})

        def initialize(@name, @type, @fields = [] of {String, String})
        end

        def [](key : String) : String?
          fields.find { |(k, _)| k == key }.try(&.[1])
        end
      end

      struct File
        property filetype : String
        property version : String
        property signals : Array(Signal)

        def initialize(@filetype, @version, @signals = [] of Signal)
        end

        def dump : String
          pairs = [] of {String, String}
          pairs << {"Filetype", filetype}
          pairs << {"Version", version}
          signals.each do |sig|
            pairs << {"name", sig.name}
            pairs << {"type", sig.type}
            pairs.concat(sig.fields)
          end
          FFF.dump(pairs)
        end
      end

      def self.parse(source : String | IO) : File
        pairs = FFF.parse(source.is_a?(String) ? IO::Memory.new(source) : source)
        raise FFF::ParseError.new("empty .ir file") if pairs.size < 2

        filetype = pairs[0][1]
        version = pairs[1][1]
        signals = [] of Signal
        current : Signal? = nil

        pairs[2..].each do |(k, v)|
          if k == "name"
            signals << current.not_nil! if current
            current = Signal.new(v, "")
          elsif k == "type" && current
            current = Signal.new(current.name, v, current.fields)
          elsif current
            updated = current
            updated.fields << {k, v}
            current = updated
          else
            raise FFF::ParseError.new("field #{k.inspect} before any `name:`")
          end
        end
        signals << current.not_nil! if current

        File.new(filetype, version, signals)
      end

      def self.load(path : String) : File
        ::File.open(path) { |f| parse(f) }
      end
    end
  end
end
