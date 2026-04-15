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

describe Quartz::Build::Compiler do
  it "builds command_for a C source with cc_args and -c/-MD/-MF/-o" do
    tmp = File.tempname("quartz-cc", "")
    Dir.mkdir_p(tmp)
    begin
      tc = fake_toolchain(File.join(tmp, "bin"))
      obj_dir = File.join(tmp, "obj")
      comp = Quartz::Build::Compiler.new(tc, fixture_opts, "/sdk", obj_dir)
      src = Quartz::Build::Sources::File.new(File.join(tmp, "main.c"), Quartz::Build::Sources::Kind::C)

      prog, args = comp.command_for(src)
      prog.should eq tc.gcc
      args.should contain "-c"
      args.should contain "-MD"
      args.should contain "-MF"
      args.should contain "-o"
      args.last.should eq src.path
      args.any?(&.includes?("-mcpu=cortex-m4")).should be_true
      # SDK_ROOT_DIR placeholders must be resolved
      args.any?(&.includes?("SDK_ROOT_DIR")).should be_false
      args.any?(&.includes?("/sdk")).should be_true
    ensure
      FileUtils.rm_rf(tmp)
    end
  end

  it "uses g++ with cpp_args for .cpp sources" do
    tmp = File.tempname("quartz-cc", "")
    Dir.mkdir_p(tmp)
    begin
      tc = fake_toolchain(File.join(tmp, "bin"))
      comp = Quartz::Build::Compiler.new(tc, fixture_opts, "/sdk", File.join(tmp, "obj"))
      src = Quartz::Build::Sources::File.new(File.join(tmp, "x.cpp"), Quartz::Build::Sources::Kind::Cpp)

      prog, args = comp.command_for(src)
      prog.should eq tc.gpp
      args.any?(&.== "-std=c++20").should be_true
    ensure
      FileUtils.rm_rf(tmp)
    end
  end

  it "invokes the injected runner and writes the args sidecar on success" do
    tmp = File.tempname("quartz-cc", "")
    Dir.mkdir_p(tmp)
    begin
      tc = fake_toolchain(File.join(tmp, "bin"))
      obj_dir = File.join(tmp, "obj")
      src_path = File.join(tmp, "main.c")
      File.write(src_path, "int main(){return 0;}")

      captured_prog : String? = nil
      runner = Quartz::Build::Compiler::Runner.new do |prog, args|
        captured_prog = prog
        # Simulate gcc emitting an object file.
        obj = args[args.index("-o").not_nil! + 1]
        File.write(obj, "\x7fELF")
        {0, ""}
      end

      comp = Quartz::Build::Compiler.new(tc, fixture_opts, "/sdk", obj_dir, runner)
      src = Quartz::Build::Sources::File.new(src_path, Quartz::Build::Sources::Kind::C)
      obj = comp.compile(src)

      File.exists?(obj).should be_true
      File.exists?("#{obj}.args").should be_true
      captured_prog.should eq tc.gcc
    ensure
      FileUtils.rm_rf(tmp)
    end
  end

  it "skips recompile when object is fresh and args match" do
    tmp = File.tempname("quartz-cc", "")
    Dir.mkdir_p(tmp)
    begin
      tc = fake_toolchain(File.join(tmp, "bin"))
      src_path = File.join(tmp, "main.c")
      File.write(src_path, "x")

      calls = 0
      runner = Quartz::Build::Compiler::Runner.new do |_, args|
        calls += 1
        obj = args[args.index("-o").not_nil! + 1]
        File.write(obj, "\x7fELF")
        {0, ""}
      end

      comp = Quartz::Build::Compiler.new(tc, fixture_opts, "/sdk", File.join(tmp, "obj"), runner)
      src = Quartz::Build::Sources::File.new(src_path, Quartz::Build::Sources::Kind::C)
      comp.compile(src)
      comp.compile(src)
      calls.should eq 1
    ensure
      FileUtils.rm_rf(tmp)
    end
  end

  it "rebuilds when the source is newer than the object" do
    tmp = File.tempname("quartz-cc", "")
    Dir.mkdir_p(tmp)
    begin
      tc = fake_toolchain(File.join(tmp, "bin"))
      src_path = File.join(tmp, "main.c")
      File.write(src_path, "v1")

      calls = 0
      runner = Quartz::Build::Compiler::Runner.new do |_, args|
        calls += 1
        obj = args[args.index("-o").not_nil! + 1]
        File.write(obj, "\x7fELF")
        {0, ""}
      end

      comp = Quartz::Build::Compiler.new(tc, fixture_opts, "/sdk", File.join(tmp, "obj"), runner)
      src = Quartz::Build::Sources::File.new(src_path, Quartz::Build::Sources::Kind::C)
      comp.compile(src)
      File.touch(src_path, Time.local + 2.seconds)
      comp.compile(src)
      calls.should eq 2
    ensure
      FileUtils.rm_rf(tmp)
    end
  end

  it "raises CompileFailed when the runner returns non-zero" do
    tmp = File.tempname("quartz-cc", "")
    Dir.mkdir_p(tmp)
    begin
      tc = fake_toolchain(File.join(tmp, "bin"))
      src_path = File.join(tmp, "broken.c")
      File.write(src_path, "")

      runner = Quartz::Build::Compiler::Runner.new { |_, _| {1, "error: bad thing"} }
      comp = Quartz::Build::Compiler.new(tc, fixture_opts, "/sdk", File.join(tmp, "obj"), runner)
      src = Quartz::Build::Sources::File.new(src_path, Quartz::Build::Sources::Kind::C)

      expect_raises(Quartz::Build::CompileFailed, /bad thing/) do
        comp.compile(src)
      end
    ensure
      FileUtils.rm_rf(tmp)
    end
  end

  it "gives distinct object paths to same-name sources in different dirs" do
    tmp = File.tempname("quartz-cc", "")
    Dir.mkdir_p(tmp)
    begin
      tc = fake_toolchain(File.join(tmp, "bin"))
      comp = Quartz::Build::Compiler.new(tc, fixture_opts, "/sdk", File.join(tmp, "obj"))
      a = Quartz::Build::Sources::File.new("/x/foo/util.c", Quartz::Build::Sources::Kind::C)
      b = Quartz::Build::Sources::File.new("/x/bar/util.c", Quartz::Build::Sources::Kind::C)
      comp.object_path_for(a).should_not eq comp.object_path_for(b)
    ensure
      FileUtils.rm_rf(tmp)
    end
  end
end
