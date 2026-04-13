module Quartz
  module Device
    struct DeviceInfo
      getter port : String
      getter name : String?
      getter serial : String?
      getter firmware_variant : String?

      def initialize(@port : String, @name : String? = nil,
                     @serial : String? = nil, @firmware_variant : String? = nil)
      end
    end

    module Enumerator
      extend self

      # Overridable for tests: set to nil to use platform default.
      class_property dev_root : String? = nil

      def list : Array(DeviceInfo)
        root = @@dev_root
        if root
          scan(root, linux_glob_patterns + darwin_glob_patterns)
        else
          {% if flag?(:linux) %}
            scan("/dev", linux_glob_patterns)
          {% elsif flag?(:darwin) %}
            scan("/dev", darwin_glob_patterns)
          {% elsif flag?(:win32) %}
            raise NotImplementedError.new("Windows device enumeration not implemented yet")
          {% else %}
            [] of DeviceInfo
          {% end %}
        end
      end

      private def linux_glob_patterns : Array(String)
        %w[ttyACM]
      end

      private def darwin_glob_patterns : Array(String)
        %w[cu.usbmodem]
      end

      private def scan(root : String, prefixes : Array(String)) : Array(DeviceInfo)
        results = [] of DeviceInfo
        return results unless Dir.exists?(root)
        Dir.each_child(root) do |entry|
          next unless prefixes.any? { |p| entry.starts_with?(p) }
          results << DeviceInfo.new(port: File.join(root, entry))
        end
        results.sort_by!(&.port)
        results
      end
    end
  end
end
