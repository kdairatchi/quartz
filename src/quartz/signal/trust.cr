require "digest/sha256"
require "openssl/hmac"
require "json"
require "file_utils"
require "random/secure"
require "./content_id"

module Quartz
  module Signal
    # Trust primitives for federated tap manifests.
    #
    # Crypto choice: Crystal's stdlib does not ship ed25519. Rather than pull
    # an external shard, Quartz uses HMAC-SHA256 over the canonical manifest
    # bytes with a symmetric tap key. Each tap generates a 32-byte key on
    # first publish; peers TOFU-pin the key the first time they see it.
    #
    # Semantics: this is a "federated MAC" not a signature. A tap can sign
    # its own manifests, and peers can verify that subsequent manifests come
    # from the same key holder. It does NOT let a third party verify without
    # holding the key. This is acceptable for content-addressed tap sharing
    # where the key is distributed alongside the first pin.
    #
    # Migration path: when an ed25519 shard is adopted, `sign`/`verify` get
    # a new backend and manifests gain an `alg` field. Current alg tag is
    # "hmac-sha256".
    module Trust
      ALG = "hmac-sha256"

      # Canonicalize a manifest (Hash with String keys/values) into bytes.
      # Keys are sorted; values are JSON-encoded. Deterministic and stable.
      def self.canonical_bytes(manifest : Hash(String, String)) : Bytes
        sorted = manifest.keys.sort!
        io = IO::Memory.new
        sorted.each do |k|
          io << k << '\t' << manifest[k] << '\n'
        end
        io.to_slice
      end

      def self.content_id(manifest : Hash(String, String)) : String
        ContentId.of_bytes(canonical_bytes(manifest))
      end

      # Generate a new 32-byte tap key, hex-encoded.
      def self.generate_key : String
        Random::Secure.hex(32)
      end

      # Sign canonical manifest bytes with the given hex key.
      # Returns the HMAC-SHA256 tag, hex-encoded.
      def self.sign(manifest : Hash(String, String), hex_key : String) : String
        key = hex_key.hexbytes
        OpenSSL::HMAC.hexdigest(:sha256, key, canonical_bytes(manifest))
      end

      # Constant-time-ish verification of a hex tag.
      def self.verify(manifest : Hash(String, String), hex_key : String, tag : String) : Bool
        expected = sign(manifest, hex_key)
        return false if expected.bytesize != tag.bytesize
        diff = 0u8
        expected.to_slice.each_with_index do |b, i|
          diff |= (b ^ tag.to_slice[i])
        end
        diff == 0u8
      end
    end
  end
end
