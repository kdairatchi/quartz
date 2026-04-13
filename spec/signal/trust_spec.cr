require "./spec_helper"
require "file_utils"

describe Quartz::Signal::Trust do
  it "produces stable content ids for equal manifests" do
    a = {"url" => "https://t.example/a", "pub" => "ff00"}
    b = {"pub" => "ff00", "url" => "https://t.example/a"}
    Quartz::Signal::Trust.content_id(a).should eq Quartz::Signal::Trust.content_id(b)
    Quartz::Signal::Trust.content_id(a).should start_with("q1:")
  end

  it "changes content id on meaningful change" do
    a = {"url" => "https://t.example/a"}
    b = {"url" => "https://t.example/b"}
    Quartz::Signal::Trust.content_id(a).should_not eq Quartz::Signal::Trust.content_id(b)
  end

  it "signs and verifies a manifest round-trip" do
    key = Quartz::Signal::Trust.generate_key
    manifest = {"url" => "https://t.example", "captures" => "42"}
    tag = Quartz::Signal::Trust.sign(manifest, key)
    Quartz::Signal::Trust.verify(manifest, key, tag).should be_true
  end

  it "rejects a tampered manifest" do
    key = Quartz::Signal::Trust.generate_key
    manifest = {"url" => "https://t.example", "captures" => "42"}
    tag = Quartz::Signal::Trust.sign(manifest, key)
    tampered = {"url" => "https://t.example", "captures" => "43"}
    Quartz::Signal::Trust.verify(tampered, key, tag).should be_false
  end

  it "rejects a wrong key" do
    k1 = Quartz::Signal::Trust.generate_key
    k2 = Quartz::Signal::Trust.generate_key
    manifest = {"url" => "https://t.example"}
    tag = Quartz::Signal::Trust.sign(manifest, k1)
    Quartz::Signal::Trust.verify(manifest, k2, tag).should be_false
  end
end

describe Quartz::Signal::Tap::Store do
  it "TOFU-pins on first use and rejects key mismatch" do
    tmp = ::File.tempname("quartz-trust")
    ::Dir.mkdir_p(tmp)
    ENV["QUARTZ_TRUST_HOME"] = tmp
    begin
      path = Quartz::Signal::Tap::Store.default_path
      store = Quartz::Signal::Tap::Store.load(path)
      key1 = Quartz::Signal::Trust.generate_key
      key2 = Quartz::Signal::Trust.generate_key

      tap = store.tofu("https://peer.example", key1)
      tap.pubkey.should eq key1

      # Same url + same key is fine
      store.tofu("https://peer.example", key1).pubkey.should eq key1

      # Different key for same url must raise
      expect_raises(Quartz::Signal::Trust::TrustError, /key mismatch/) do
        store.tofu("https://peer.example", key2)
      end

      store.save(path)

      # Round-trip through disk
      loaded = Quartz::Signal::Tap::Store.load(path)
      loaded["https://peer.example"].pubkey.should eq key1

      # Untrust + re-pin with a new key
      loaded.untrust("https://peer.example").should be_true
      loaded.tofu("https://peer.example", key2).pubkey.should eq key2
    ensure
      ENV.delete("QUARTZ_TRUST_HOME")
      FileUtils.rm_rf(tmp)
    end
  end

  it "pins a manifest by content id on a tap" do
    key = Quartz::Signal::Trust.generate_key
    tap = Quartz::Signal::Tap.new(url: "https://peer.example", pubkey: key)
    manifest = {"url" => "https://peer.example", "captures" => "3"}
    tap.pinned_id.should be_nil
    tap.pin(manifest)
    tap.pinned_id.should eq Quartz::Signal::Trust.content_id(manifest)
    tap.last_seen_sha.should eq tap.pinned_id
  end

  it "verifies manifests through the Tap wrapper" do
    key = Quartz::Signal::Trust.generate_key
    tap = Quartz::Signal::Tap.new(url: "https://peer.example", pubkey: key)
    manifest = {"k" => "v"}
    tag = Quartz::Signal::Trust.sign(manifest, key)
    tap.verify(manifest, tag).should be_true
    tap.verify({"k" => "x"}, tag).should be_false
  end
end
