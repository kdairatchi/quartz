require "../spec_helper"
require "file_utils"

private def fake_toolchain(dir : String) : Quartz::Build::Toolchain
  Dir.mkdir_p(dir)
  gcc = File.join(dir, "arm-none-eabi-gcc")
  File.write(gcc, "#!/bin/sh\necho 12.3.1\n")
  File.chmod(gcc, 0o755)
  Quartz::Build::Toolchain.from_bin_dir(dir, Quartz::Build::Toolchain::Source::System).not_nil!
end

private def fixture_opts : Quartz::Build::SdkOpts
  Quartz::Build::SdkOpts.load(File.join(__DIR__, "..", "fixtures", "sdk", "sdk.opts"))
end

describe Quartz::Build::Linker do
  it "composes a link command with flags, objects, libs, and -o" do
    tmp = File.tempname("quartz-ln", "")
    Dir.mkdir_p(tmp)
    begin
      tc = fake_toolchain(File.join(tmp, "bin"))
      linker = Quartz::Build::Linker.new(tc, fixture_opts, "/sdk")
      prog, args = linker.command_for(["a.o", "b.o"], "/tmp/app.elf", "app_entry_point")

      prog.should eq tc.gcc
      args.should contain "-o"
      args.should contain "/tmp/app.elf"
      args.should contain "a.o"
      args.should contain "b.o"
      args.should contain "-lm"
      args.should contain "-lgcc"
      args.any?(&.includes?("app_entry_point")).should be_true
      args.any?(&.includes?("/tmp/app.map")).should be_true
      args.any?(&.includes?("SDK_ROOT_DIR")).should be_false
    ensure
      FileUtils.rm_rf(tmp)
    end
  end

  it "writes the ELF via the injected runner" do
    tmp = File.tempname("quartz-ln", "")
    Dir.mkdir_p(tmp)
    begin
      tc = fake_toolchain(File.join(tmp, "bin"))
      output = File.join(tmp, "app.elf")
      runner = Quartz::Build::Linker::Runner.new do |_, args|
        dest = args[args.index("-o").not_nil! + 1]
        File.write(dest, "\x7fELF-partial")
        {0, ""}
      end
      linker = Quartz::Build::Linker.new(tc, fixture_opts, "/sdk", runner)
      File.write(File.join(tmp, "x.o"), "")

      result = linker.link([File.join(tmp, "x.o")], output, "app_main")
      result.should eq output
      File.exists?(output).should be_true
    ensure
      FileUtils.rm_rf(tmp)
    end
  end

  it "raises when no objects are given" do
    tmp = File.tempname("quartz-ln", "")
    Dir.mkdir_p(tmp)
    begin
      tc = fake_toolchain(File.join(tmp, "bin"))
      linker = Quartz::Build::Linker.new(tc, fixture_opts, "/sdk")
      expect_raises(Quartz::Build::Error, /no object/) do
        linker.link([] of String, "/tmp/x.elf", "ep")
      end
    ensure
      FileUtils.rm_rf(tmp)
    end
  end

  it "raises CompileFailed when the runner returns non-zero" do
    tmp = File.tempname("quartz-ln", "")
    Dir.mkdir_p(tmp)
    begin
      tc = fake_toolchain(File.join(tmp, "bin"))
      runner = Quartz::Build::Linker::Runner.new { |_, _| {1, "undefined reference to `foo'"} }
      linker = Quartz::Build::Linker.new(tc, fixture_opts, "/sdk", runner)

      expect_raises(Quartz::Build::CompileFailed, /undefined reference/) do
        linker.link(["x.o"], File.join(tmp, "a.elf"), "ep")
      end
    ensure
      FileUtils.rm_rf(tmp)
    end
  end
end
