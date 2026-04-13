require "spec"
require "../src/quartz/log"
require "../src/quartz/cli/verbose"

describe Quartz::QLog do
  it "maps verbosity counts to levels" do
    Quartz::QLog.verbosity_to_level(0).should eq(::Log::Severity::Info)
    Quartz::QLog.verbosity_to_level(1).should eq(::Log::Severity::Info)
    Quartz::QLog.verbosity_to_level(2).should eq(::Log::Severity::Debug)
    Quartz::QLog.verbosity_to_level(3).should eq(::Log::Severity::Trace)
    Quartz::QLog.verbosity_to_level(7).should eq(::Log::Severity::Trace)
  end

  it "parses env levels" do
    Quartz::QLog.parse_env_level("debug").should eq(::Log::Severity::Debug)
    Quartz::QLog.parse_env_level("WARN").should eq(::Log::Severity::Warn)
    Quartz::QLog.parse_env_level("bogus").should be_nil
    Quartz::QLog.parse_env_level(nil).should be_nil
  end

  it "configures Log with the chosen level and writes formatted output" do
    io = IO::Memory.new
    Quartz::QLog.setup(verbosity: 2, io: io)
    Quartz::Log.info { "hello kdai" }
    io.to_s.should contain("hello kdai")
    io.to_s.should contain("INFO")
  end
end

describe Quartz::CLI::Verbose do
  it "extracts -v / -vv / -vvv" do
    argv = ["-v", "connect"]
    Quartz::CLI::Verbose.extract!(argv).should eq(1)
    argv.should eq(["connect"])

    argv = ["-vv", "connect", "/dev/ttyACM0"]
    Quartz::CLI::Verbose.extract!(argv).should eq(2)
    argv.should eq(["connect", "/dev/ttyACM0"])

    argv = ["-vvv"]
    Quartz::CLI::Verbose.extract!(argv).should eq(3)
    argv.empty?.should be_true

    argv = ["--verbose", "devices"]
    Quartz::CLI::Verbose.extract!(argv).should eq(1)
    argv.should eq(["devices"])

    argv = ["devices"]
    Quartz::CLI::Verbose.extract!(argv).should eq(0)
  end
end
