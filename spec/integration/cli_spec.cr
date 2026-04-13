require "./integration_helper_spec"

describe "integration: CLI" do
  it "exits 0 on --version" do
    Quartz::CLI.run(["--version"]).should eq 0
  end

  it "exits 0 on -h" do
    Quartz::CLI.run(["-h"]).should eq 0
  end

  it "exits 0 on empty argv and prints help" do
    Quartz::CLI.run([] of String).should eq 0
  end

  it "exits 1 on unknown subcommand" do
    Quartz::CLI.run(["does-not-exist"]).should eq 1
  end

  it "exits 1 on rpc with no action" do
    Quartz::CLI.run(["rpc"]).should eq 1
  end

  it "exits 0 on sim with no action (prints usage)" do
    Quartz::CLI.run(["sim"]).should eq 0
  end
end
