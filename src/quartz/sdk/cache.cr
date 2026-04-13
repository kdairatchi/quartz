require "http/client"
require "digest/sha256"
require "file_utils"

module Quartz
  module SDK
    # Represents one extracted SDK on disk.
    struct InstalledSdk
      getter variant : Variant
      getter channel : String
      getter path : Path

      def initialize(@variant, @channel, @path)
      end
    end

    # Manages on-disk cache of Flipper SDKs.
    #
    # Layout: <root>/<variant>/<channel>/ contains the extracted SDK tree
    # (with sdk.opts at the root for stock-style layouts).
    class Cache
      DEFAULT_ROOT = Path[Path.home, ".quartz", "sdk"]

      VALID_CHANNELS = %w[dev rc release latest]

      getter root : Path

      def initialize(@root : Path = DEFAULT_ROOT)
      end

      # Returns the local path for a variant+channel, downloading it if not already present.
      # In this phase we do not actually implement the download flow for non-stock variants
      # (GitHub releases API is left to a later increment) — we validate inputs and error
      # cleanly so callers can surface a real message instead of hanging.
      def resolve(variant : Variant, channel : String = "release") : Path
        validate_channel!(channel)
        dest = path_for(variant, channel)
        return dest if cached?(variant, channel)

        FileUtils.mkdir_p(dest.to_s)
        download(variant, channel, dest)
        dest
      end

      def list : Array(InstalledSdk)
        results = [] of InstalledSdk
        return results unless Dir.exists?(@root.to_s)
        Dir.each_child(@root.to_s) do |vdir|
          vpath = @root / vdir
          next unless Dir.exists?(vpath.to_s)
          variant = begin
            Variant.parse(vdir)
          rescue
            next
          end
          Dir.each_child(vpath.to_s) do |cdir|
            cpath = vpath / cdir
            next unless Dir.exists?(cpath.to_s)
            results << InstalledSdk.new(variant, cdir, cpath)
          end
        end
        results
      end

      def clear(variant : Variant, channel : String) : Nil
        validate_channel!(channel)
        target = path_for(variant, channel)
        FileUtils.rm_rf(target.to_s) if Dir.exists?(target.to_s)
      end

      def path_for(variant : Variant, channel : String) : Path
        @root / variant.metadata.name / channel
      end

      def cached?(variant : Variant, channel : String) : Bool
        p = path_for(variant, channel)
        Dir.exists?(p.to_s) && !Dir.empty?(p.to_s)
      end

      # Hook for tests: subclasses may override to inject fake downloads.
      protected def download(variant : Variant, channel : String, dest : Path) : Nil
        url = resolve_url(variant, channel)
        raise Quartz::SDK::DownloadFailed.new(
          "SDK download not yet implemented for variant=#{variant.metadata.name} channel=#{channel}; " \
          "expected source: #{url}"
        )
      end

      def resolve_url(variant : Variant, channel : String) : String
        variant.metadata.download_url_pattern.gsub("{channel}", channel)
      end

      private def validate_channel!(channel : String)
        unless VALID_CHANNELS.includes?(channel)
          raise Quartz::SDK::Error.new("invalid channel: #{channel} (expected one of #{VALID_CHANNELS.join(", ")})")
        end
      end

      # Verifies a file against a hex SHA256 digest. Returns true/false.
      def self.verify_sha256(path : String | Path, expected_hex : String) : Bool
        actual = Digest::SHA256.hexdigest(File.read(path.to_s))
        actual.downcase == expected_hex.downcase
      end
    end
  end
end
