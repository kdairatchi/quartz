require "../spec_helper"

describe Quartz::AI::Router do
  it "defaults to ollama when env unset" do
    ENV.delete("QUARTZ_AI")
    Quartz::AI::Router.new.backend.should eq "ollama"
  end

  it "reads QUARTZ_AI=claude" do
    ENV["QUARTZ_AI"] = "claude"
    Quartz::AI::Router.new.backend.should eq "claude"
  ensure
    ENV.delete("QUARTZ_AI")
  end

  it "raises on unknown backend" do
    r = Quartz::AI::Router.new(backend: "wat")
    expect_raises(ArgumentError) { r.complete("hi") }
  end

  it "raises NotImplementedError through claude backend" do
    r = Quartz::AI::Router.new(backend: "claude")
    expect_raises(NotImplementedError) { r.complete("hi") }
  end
end
