require "./spec_helper"

describe Quartz::Error do
  it "is caught by rescuing Quartz::Error for Quartz-domain errors" do
    errs = [
      Quartz::Transport::Error.new("t"),
      Quartz::Transport::Timeout.new("to"),
      Quartz::SDK::Error.new("s"),
      Quartz::SDK::DownloadFailed.new("dl"),
      Quartz::Build::Error.new("b"),
      Quartz::Build::UfbtMissing.new,
      Quartz::Build::CompileFailed.new("stderr line"),
    ] of Quartz::Error

    errs.each do |e|
      caught = false
      begin
        raise e
      rescue Quartz::Error
        caught = true
      end
      caught.should be_true
    end
  end

  it "RPC::Error and RPC::StatusError are catchable as Exception" do
    # RPC::Error predates this hierarchy (defined in rpc/client.cr with a
    # CommandStatus field) and inherits from Exception, not Quartz::Error.
    ex1 = Quartz::RPC::Error.new(Quartz::RPC::CommandStatus::ERROR_DECODE, "r")
    ex1.should be_a(Exception)

    ex2 = Quartz::RPC::StatusError.new(7, "nope")
    ex2.should be_a(Exception)
    ex2.status.should eq 7
  end

  it "RPC::StatusError carries the status code" do
    err = Quartz::RPC::StatusError.new(42)
    err.status.should eq 42
    err.message.to_s.should contain "42"
  end

  it "Build::CompileFailed carries stderr" do
    err = Quartz::Build::CompileFailed.new("boom")
    err.stderr.should eq "boom"
  end

  it "Build::UfbtMissing mentions ufbt" do
    err = Quartz::Build::UfbtMissing.new
    err.message.to_s.downcase.should contain "ufbt"
  end
end
