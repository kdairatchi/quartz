require "../spec_helper"
require "file_utils"

describe Quartz::Build::Sources do
  it "resolves the default *.c* glob when patterns are empty" do
    tmp = File.tempname("quartz-src", "")
    Dir.mkdir_p(tmp)
    begin
      File.write(File.join(tmp, "a.c"), "x")
      File.write(File.join(tmp, "b.cpp"), "x")
      File.write(File.join(tmp, "c.cc"), "x")
      File.write(File.join(tmp, "ignored.txt"), "x")

      files = Quartz::Build::Sources.new(tmp).resolve
      files.map { |f| File.basename(f.path) }.sort.should eq ["a.c", "b.cpp", "c.cc"]
    ensure
      FileUtils.rm_rf(tmp)
    end
  end

  it "classifies sources by kind" do
    tmp = File.tempname("quartz-src", "")
    Dir.mkdir_p(tmp)
    begin
      File.write(File.join(tmp, "a.c"), "x")
      File.write(File.join(tmp, "b.cpp"), "x")
      File.write(File.join(tmp, "boot.s"), "x")

      groups = Quartz::Build::Sources.new(tmp, ["*.c", "*.cpp", "*.s"]).by_kind
      groups[0].map { |f| File.basename(f.path) }.should eq ["a.c"]
      groups[1].map { |f| File.basename(f.path) }.should eq ["b.cpp"]
      groups[2].map { |f| File.basename(f.path) }.should eq ["boot.s"]
    ensure
      FileUtils.rm_rf(tmp)
    end
  end

  it "dedupes files matched by multiple patterns" do
    tmp = File.tempname("quartz-src", "")
    Dir.mkdir_p(tmp)
    begin
      File.write(File.join(tmp, "a.c"), "x")
      files = Quartz::Build::Sources.new(tmp, ["*.c", "a.c"]).resolve
      files.size.should eq 1
    ensure
      FileUtils.rm_rf(tmp)
    end
  end

  it "rejects absolute paths and parent traversal in patterns" do
    tmp = File.tempname("quartz-src", "")
    Dir.mkdir_p(tmp)
    begin
      File.write(File.join(tmp, "a.c"), "x")
      bad = Quartz::Build::Sources.new(tmp, ["/etc/*.c", "../*.c"]).resolve
      bad.should be_empty
    ensure
      FileUtils.rm_rf(tmp)
    end
  end

  it "recurses with ** globs" do
    tmp = File.tempname("quartz-src", "")
    Dir.mkdir_p(File.join(tmp, "sub"))
    begin
      File.write(File.join(tmp, "a.c"), "x")
      File.write(File.join(tmp, "sub", "b.c"), "x")
      files = Quartz::Build::Sources.new(tmp, ["**/*.c"]).resolve
      files.map { |f| File.basename(f.path) }.sort.should eq ["a.c", "b.c"]
    ensure
      FileUtils.rm_rf(tmp)
    end
  end

  it "sorts output for reproducibility" do
    tmp = File.tempname("quartz-src", "")
    Dir.mkdir_p(tmp)
    begin
      %w[z.c a.c m.c].each { |n| File.write(File.join(tmp, n), "x") }
      paths = Quartz::Build::Sources.new(tmp).resolve.map(&.path)
      paths.should eq paths.sort
    ensure
      FileUtils.rm_rf(tmp)
    end
  end
end
