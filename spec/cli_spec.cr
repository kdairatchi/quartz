require "./spec_helper"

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
    Quartz::CLI.run(["init", "tmpdir"]).should eq 0
  end

  it "prints todo for unfinished subcommands" do
    Quartz::CLI.run(["build"]).should eq 0
  end

  it "returns 1 when rpc is called without a subaction" do
    Quartz::CLI.run(["rpc"]).should eq 1
  end
end
