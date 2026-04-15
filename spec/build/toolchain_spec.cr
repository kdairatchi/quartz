require "../spec_helper"
require "file_utils"

describe Quartz::Build::Toolchain do
  it "returns nil when bin dir has no gcc" do
    tmp = File.tempname("quartz-tc", "")
    Dir.mkdir_p(tmp)
    begin
      Quartz::Build::Toolchain.from_bin_dir(tmp, Quartz::Build::Toolchain::Source::System).should be_nil
    ensure
      FileUtils.rm_rf(tmp)
    end
  end

  it "builds a Toolchain from a directory with a fake gcc" do
    tmp = File.tempname("quartz-tc", "")
    Dir.mkdir_p(tmp)
    begin
      gcc = File.join(tmp, "arm-none-eabi-gcc")
      File.write(gcc, "#!/bin/sh\necho 12.3.1\n")
      File.chmod(gcc, 0o755)

      tc = Quartz::Build::Toolchain.from_bin_dir(tmp, Quartz::Build::Toolchain::Source::Quartz)
      tc.should_not be_nil
      tc = tc.not_nil!
      tc.gcc.should eq gcc
      tc.gpp.should eq File.join(tmp, "arm-none-eabi-g++")
      tc.objcopy.should eq File.join(tmp, "arm-none-eabi-objcopy")
      tc.source.should eq Quartz::Build::Toolchain::Source::Quartz
      tc.version.should eq "12.3.1"
    ensure
      FileUtils.rm_rf(tmp)
    end
  end

  it "System resolver returns nil when arm-none-eabi-gcc is not on PATH" do
    # On the CI/dev box for this repo, arm-none-eabi-gcc is not installed.
    # If it ever becomes installed, this spec will (correctly) start
    # returning a real toolchain — update accordingly.
    if Process.find_executable("arm-none-eabi-gcc")
      tc = Quartz::Build::Toolchain::Resolver::System.try
      tc.should_not be_nil
    else
      Quartz::Build::Toolchain::Resolver::System.try.should be_nil
    end
  end

  it "resolve raises ToolchainMissing when nothing is available" do
    # Only assert this when none of the strategies can find anything; skip
    # otherwise so contributors with a real toolchain don't hit false fails.
    has_ufbt = Dir.exists?(File.join(Path.home.to_s, ".ufbt", "current", "toolchain"))
    has_quartz_tc = Dir.exists?(File.join(Path.home.to_s, ".quartz", "toolchain"))
    has_system = !Process.find_executable("arm-none-eabi-gcc").nil?
    if has_ufbt || has_quartz_tc || has_system
      pending! "toolchain is installed locally — cannot assert missing path"
    else
      expect_raises(Quartz::Build::ToolchainMissing) do
        Quartz::Build::Toolchain.resolve
      end
    end
  end
end
