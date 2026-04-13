require "json"
require "file_utils"
require "./trust"

module Quartz
  module Signal
    # Federated tap record. A tap is a remote source of signal captures
    # identified by URL and authenticated by a TOFU-pinned HMAC key.
    class Tap
      include JSON::Serializable

      property url : String
      property pubkey : String
      property last_seen_sha : String?
      property pinned_id : String?

      def initialize(@url : String, @pubkey : String,
                     @last_seen_sha : String? = nil,
                     @pinned_id : String? = nil)
      end

      def verify(manifest : Hash(String, String), tag : String) : Bool
        Trust.verify(manifest, @pubkey, tag)
      end

      def pin(manifest : Hash(String, String))
        @pinned_id = Trust.content_id(manifest)
        @last_seen_sha = @pinned_id
      end

      # Local TOFU keystore. Stored at:
      #   ENV["QUARTZ_TRUST_HOME"] (if set) / trust.json
      # else ~/.config/quartz/taps/trust.json
      class Store
        include JSON::Serializable

        property taps : Hash(String, Tap)

        def initialize
          @taps = {} of String => Tap
        end

        def self.default_path : String
          if custom = ENV["QUARTZ_TRUST_HOME"]?
            ::File.join(custom, "trust.json")
          else
            home = ENV["HOME"]? || "/tmp"
            ::File.join(home, ".config", "quartz", "taps", "trust.json")
          end
        end

        def self.load(path : String = default_path) : Store
          return new unless ::File.exists?(path)
          from_json(::File.read(path))
        end

        def save(path : String = Store.default_path)
          FileUtils.mkdir_p(::File.dirname(path))
          ::File.write(path, to_pretty_json)
          ::File.chmod(path, 0o600)
        end

        # Trust on first use. If the URL is unknown, pin the provided key.
        # If the URL is known, the stored key must match or an error is raised.
        def tofu(url : String, pubkey : String) : Tap
          if existing = @taps[url]?
            if existing.pubkey != pubkey
              raise Trust::TrustError.new(
                "tap #{url} key mismatch: pinned #{existing.pubkey[0, 8]}... " \
                "got #{pubkey[0, 8]}...; call untrust to rotate"
              )
            end
            existing
          else
            tap = Tap.new(url: url, pubkey: pubkey)
            @taps[url] = tap
            tap
          end
        end

        def untrust(url : String) : Bool
          !@taps.delete(url).nil?
        end

        def [](url : String) : Tap
          @taps[url]
        end

        def []?(url : String) : Tap?
          @taps[url]?
        end
      end
    end

    module Trust
      class TrustError < Exception
      end
    end
  end
end
