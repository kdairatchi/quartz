require "./spec_helper"
require "file_utils"

describe Quartz::CLI do
  it "returns 0 for --version" do
    Quartz::CLI.run(["--version"]).should eq 0
  end

  it "returns 0 for --help" do
    Quartz::CLI.run(["--help"]).should eq 0
  end

  it "returns 1 for unknown subcommand" do
    Quartz::CLI.run(["nope-xyz"]).should eq 1
  end

  it "accepts init with a path" do
    dir = ::File.tempname("quartz-init")
    begin
      Quartz::CLI.run(["init", dir]).should eq 0
      ::File.exists?(::File.join(dir, "application.fam")).should be_true
    ensure
      FileUtils.rm_rf(dir) if ::Dir.exists?(dir)
    end
  end

  it "prints todo for unfinished subcommands" do
    Quartz::CLI.run(["sim"]).should eq 0
  end

  it "returns 1 when rpc is called without a subaction" do
    Quartz::CLI.run(["rpc"]).should eq 1
  end
end
