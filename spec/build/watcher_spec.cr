require "../spec_helper"
require "file_utils"

describe Quartz::Build::Watcher do
  it "tick returns false when nothing changed" do
    tmp = File.tempname("quartz-watch", "")
    Dir.mkdir_p(tmp)
    File.write(File.join(tmp, "application.fam"), %(App(appid="x", name="X", apptype=FlipperAppType.APP)))
    File.write(File.join(tmp, "main.c"), "int main(){return 0;}")

    begin
      driver = Quartz::Build::Driver.new(tmp)
      watcher = Quartz::Build::Watcher.new(driver)
      snap = watcher.scan
      snap.size.should eq 2
      changed, _ = watcher.tick(snap)
      changed.should be_false
    ensure
      FileUtils.rm_rf(tmp)
    end
  end

  it "tick detects modification" do
    tmp = File.tempname("quartz-watch", "")
    Dir.mkdir_p(tmp)
    fam = File.join(tmp, "application.fam")
    src = File.join(tmp, "main.c")
    File.write(fam, %(App(appid="x", name="X", apptype=FlipperAppType.APP)))
    File.write(src, "v1")

    begin
      watcher = Quartz::Build::Watcher.new(Quartz::Build::Driver.new(tmp))
      snap = watcher.scan
      File.touch(src, Time.local + 2.seconds)
      changed, new_snap = watcher.tick(snap)
      changed.should be_true
      new_snap[src].should_not eq snap[src]
    ensure
      FileUtils.rm_rf(tmp)
    end
  end

  it "scan skips dist/ and hidden dirs" do
    tmp = File.tempname("quartz-watch", "")
    Dir.mkdir_p(File.join(tmp, "dist"))
    Dir.mkdir_p(File.join(tmp, ".cache"))
    File.write(File.join(tmp, "application.fam"), %(App(appid="x")))
    File.write(File.join(tmp, "dist", "x.fap"), "fap")
    File.write(File.join(tmp, ".cache", "junk.c"), "x")
    File.write(File.join(tmp, "a.c"), "x")

    begin
      watcher = Quartz::Build::Watcher.new(Quartz::Build::Driver.new(tmp))
      paths = watcher.scan.keys.map { |p| File.basename(p) }
      paths.sort.should eq ["a.c", "application.fam"]
    ensure
      FileUtils.rm_rf(tmp)
    end
  end
end
