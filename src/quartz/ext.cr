module Quartz
  # Extension-point registry. Lets downstream code register custom
  # transports, SDK sources, signal decoders, and build drivers without
  # forking Quartz. Registration is in-process only — on-disk plugins under
  # ~/.config/quartz/ext/*.cr are enumerated for discovery but never
  # evaluated (Crystal is compiled, not scripted).
  module Ext
    extend self

    KINDS = {:transport, :sdk_source, :signal_decoder, :build_driver}

    class DuplicateName < Exception
    end

    class UnknownKind < Exception
    end

    # Opaque wrapper so the registry can hold anything (classes, procs,
    # instances) through a single value type.
    # The registry stores each plugin as a Proc that, when called, returns
    # the registered class's name string. The actual class pointer is
    # recovered via a parallel lookup keyed by object_id since Crystal
    # forbids `Class` as a generic-argument type.
    alias Slot = Proc(String)

    @@registry = {} of Symbol => Hash(String, Slot)
    @@names = {} of Symbol => Hash(String, String)

    def register(kind : Symbol, name : String, impl : T.class) forall T
      raise UnknownKind.new("unknown kind: #{kind}") unless KINDS.includes?(kind)
      bucket = @@registry[kind] ||= {} of String => Slot
      if bucket.has_key?(name)
        raise DuplicateName.new("#{kind}/#{name} already registered")
      end
      bucket[name] = -> { T.name }
      nbucket = @@names[kind] ||= {} of String => String
      nbucket[name] = T.name
      nil
    end

    # Returns the registered class name string, or nil if absent.
    # Using the class name avoids Crystal's restrictions on storing
    # `Class` values in generic containers.
    def get(kind : Symbol, name : String) : String?
      nbucket = @@names[kind]?
      nbucket ? nbucket[name]? : nil
    end

    def list(kind : Symbol) : Array(String)
      bucket = @@registry[kind]?
      bucket ? bucket.keys.sort! : [] of String
    end

    # Clears all registrations. Intended for tests.
    def clear! : Nil
      @@registry.clear
    end

    # Returns absolute paths of Crystal source files under
    # ~/.config/quartz/ext/ that a developer would `require` from their
    # own binary. Quartz never evaluates these.
    def discover_paths : Array(String)
      base = ENV["XDG_CONFIG_HOME"]? || File.join(Path.home.to_s, ".config")
      dir = File.join(base, "quartz", "ext")
      return [] of String unless Dir.exists?(dir)
      Dir.entries(dir).compact_map do |entry|
        next nil if entry == "." || entry == ".."
        next nil unless entry.ends_with?(".cr")
        File.join(dir, entry)
      end.sort!
    end
  end
end
