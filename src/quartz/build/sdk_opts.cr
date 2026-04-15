require "json"

module Quartz
  module Build
    # Parses the `sdk.opts` JSON file shipped with every Flipper SDK bundle.
    # This is the source of truth for every compile/link flag — we never
    # hardcode cortex-M4 CFLAGS in Crystal; we read them from here so that
    # SDK version bumps just work.
    #
    # Path substitutions the SDK uses inside the flag strings:
    #   SDK_ROOT_DIR           → resolved SDK root (replaced at expand time)
    #   SDK_APP_EP_SUBST       → app entrypoint symbol name
    #   SDK_MAP_FILE_SUBST     → path for the linker .map output
    struct SdkOpts
      getter cc_args : Array(String)
      getter cpp_args : Array(String)
      getter linker_args : Array(String)
      getter linker_libs : Array(String)
      getter sdk_symbols_rel : String
      getter hardware : String
      getter app_ep_subst : String
      getter sdk_path_subst : String
      getter map_file_subst : String

      def initialize(@cc_args, @cpp_args, @linker_args, @linker_libs,
                     @sdk_symbols_rel, @hardware,
                     @app_ep_subst, @sdk_path_subst, @map_file_subst)
      end

      # Parse a sdk.opts file from disk.
      def self.load(path : String | Path) : SdkOpts
        raise Quartz::Build::Error.new("sdk.opts not found: #{path}") unless File.exists?(path.to_s)
        parse(File.read(path.to_s))
      end

      # Parse from an in-memory JSON string. Raises Build::Error on malformed input.
      def self.parse(raw : String) : SdkOpts
        json = JSON.parse(raw).as_h
        new(
          cc_args: split_flags(fetch(json, "cc_args")),
          cpp_args: split_flags(fetch(json, "cpp_args")),
          linker_args: split_flags(fetch(json, "linker_args")),
          linker_libs: fetch(json, "linker_libs").split.reject(&.empty?),
          sdk_symbols_rel: fetch(json, "sdk_symbols"),
          hardware: fetch(json, "hardware"),
          app_ep_subst: json["app_ep_subst"]?.try(&.as_s) || "SDK_APP_EP_SUBST",
          sdk_path_subst: json["sdk_path_subst"]?.try(&.as_s) || "SDK_ROOT_DIR",
          map_file_subst: json["map_file_subst"]?.try(&.as_s) || "SDK_MAP_FILE_SUBST",
        )
      rescue ex : JSON::ParseException
        raise Quartz::Build::Error.new("sdk.opts is not valid JSON: #{ex.message}")
      rescue ex : KeyError
        raise Quartz::Build::Error.new("sdk.opts missing key: #{ex.message}")
      end

      # Return cc_args with SDK_ROOT_DIR replaced by `sdk_root`. The entrypoint
      # and map-file substitutions only apply to linker_args — we handle those
      # separately in `linker_args_for`.
      def cc_args_for(sdk_root : String | Path) : Array(String)
        substitute_root(@cc_args, sdk_root.to_s)
      end

      def cpp_args_for(sdk_root : String | Path) : Array(String)
        substitute_root(@cpp_args, sdk_root.to_s)
      end

      # Linker args resolved for a concrete build: app entrypoint symbol and
      # output .map file path are substituted in addition to the SDK root.
      def linker_args_for(sdk_root : String | Path, app_ep : String, map_file : String) : Array(String)
        @linker_args.map do |a|
          a.gsub(@sdk_path_subst, sdk_root.to_s)
            .gsub(@app_ep_subst, app_ep)
            .gsub(@map_file_subst, map_file)
        end
      end

      # Absolute path to the API symbols CSV for this SDK.
      def sdk_symbols_path(sdk_root : String | Path) : String
        @sdk_symbols_rel.gsub(@sdk_path_subst, sdk_root.to_s)
      end

      private def substitute_root(args : Array(String), sdk_root : String) : Array(String)
        args.map(&.gsub(@sdk_path_subst, sdk_root))
      end

      # sdk.opts stores multi-word flag strings. Splitting on whitespace is
      # almost right — but flags like `-D"M_MEMORY_FULL(x)=abort()"` embed
      # quoted spaces. This walker respects quoting so those survive intact.
      private def self.split_flags(raw : String) : Array(String)
        out = [] of String
        buf = String::Builder.new
        quote : Char? = nil
        escape = false
        raw.each_char do |c|
          if escape
            buf << c
            escape = false
          elsif c == '\\'
            buf << c
            escape = true
          elsif quote
            buf << c
            quote = nil if c == quote
          elsif c == '"' || c == '\''
            buf << c
            quote = c
          elsif c.whitespace?
            s = buf.to_s
            out << s unless s.empty?
            buf = String::Builder.new
          else
            buf << c
          end
        end
        tail = buf.to_s
        out << tail unless tail.empty?
        out
      end

      private def self.fetch(json : Hash(String, JSON::Any), key : String) : String
        raise KeyError.new(key) unless json.has_key?(key)
        json[key].as_s
      end
    end
  end
end
