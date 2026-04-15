require "process"

module Quartz
  module Build
    # Locates the arm-none-eabi toolchain on the host. Three strategies tried
    # in order; the first that yields a working `arm-none-eabi-gcc` wins:
    #
    #   1. Reuse ufbt's cached toolchain under `~/.ufbt/current/toolchain/*/bin/`
    #   2. Use Quartz's own cached toolchain at `~/.quartz/toolchain/*/bin/`
    #   3. Fall back to whatever `arm-none-eabi-gcc` is on PATH
    #
    # Strategy 2 isn't populated by anything yet — it's a hook for a future
    # `quartz sdk toolchain install` subcommand that mirrors ufbt's download.
    # Until then, strategies 1 and 3 cover realistic users.
    struct Toolchain
      getter gcc : String
      getter gpp : String
      getter ld : String
      getter objcopy : String
      getter ar : String
      getter strip : String
      getter version : String
      getter source : Source

      enum Source
        Ufbt
        Quartz
        System
      end

      def initialize(@gcc, @gpp, @ld, @objcopy, @ar, @strip, @version, @source)
      end

      # Resolve the best available toolchain. Raises `ToolchainMissing` if none
      # of the strategies produce a usable `arm-none-eabi-gcc`.
      def self.resolve : Toolchain
        [Resolver::Ufbt, Resolver::Quartz, Resolver::System].each do |r|
          if tc = r.try
            return tc
          end
        end
        raise Quartz::Build::ToolchainMissing.new
      end

      # Exposed for testing — resolution strategies returning `nil` when their
      # preconditions aren't met, or a `Toolchain` when they are.
      module Resolver
        extend self

        module Ufbt
          extend self

          def try : ::Quartz::Build::Toolchain?
            root = Path.home / ".ufbt" / "current" / "toolchain"
            return nil unless Dir.exists?(root.to_s)
            platform_dir = ::Quartz::Build::Toolchain.first_subdir(root.to_s)
            return nil unless platform_dir
            bin = File.join(platform_dir, "bin")
            ::Quartz::Build::Toolchain.from_bin_dir(bin, Source::Ufbt)
          end
        end

        module Quartz
          extend self

          def try : ::Quartz::Build::Toolchain?
            root = Path.home / ".quartz" / "toolchain"
            return nil unless Dir.exists?(root.to_s)
            platform_dir = ::Quartz::Build::Toolchain.first_subdir(root.to_s)
            return nil unless platform_dir
            bin = File.join(platform_dir, "bin")
            ::Quartz::Build::Toolchain.from_bin_dir(bin, Source::Quartz)
          end
        end

        module System
          extend self

          def try : ::Quartz::Build::Toolchain?
            gcc = Process.find_executable("arm-none-eabi-gcc")
            return nil unless gcc
            bin = File.dirname(gcc)
            ::Quartz::Build::Toolchain.from_bin_dir(bin, Source::System)
          end
        end
      end

      # :nodoc:
      def self.first_subdir(root : String) : String?
        Dir.each_child(root) do |name|
          next if name.starts_with?('.')
          full = File.join(root, name)
          return full if Dir.exists?(full)
        end
        nil
      rescue
        nil
      end

      # Build a Toolchain from a `bin/` directory that contains the usual
      # arm-none-eabi-* tools. Returns nil if the required tools are missing.
      def self.from_bin_dir(bin : String, source : Source) : Toolchain?
        gcc = File.join(bin, "arm-none-eabi-gcc")
        return nil unless File.exists?(gcc) && File::Info.executable?(gcc)
        tc = new(
          gcc: gcc,
          gpp: File.join(bin, "arm-none-eabi-g++"),
          ld: File.join(bin, "arm-none-eabi-ld"),
          objcopy: File.join(bin, "arm-none-eabi-objcopy"),
          ar: File.join(bin, "arm-none-eabi-ar"),
          strip: File.join(bin, "arm-none-eabi-strip"),
          version: probe_version(gcc),
          source: source,
        )
        tc
      end

      private def self.probe_version(gcc : String) : String
        io = IO::Memory.new
        status = Process.run(gcc, ["-dumpversion"], output: io, error: Process::Redirect::Close)
        return "unknown" unless status.success?
        io.to_s.strip
      rescue
        "unknown"
      end
    end
  end
end
