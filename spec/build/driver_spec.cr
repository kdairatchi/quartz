require "../spec_helper"
require "file_utils"

describe Quartz::Build::Driver do
  it "invokes ufbt and discovers a .fap by appid" do
    tmp = File.tempname("quartz-build", "")
    Dir.mkdir_p(tmp)
    bin_dir = File.join(tmp, "bin")
    app_dir = File.join(tmp, "app")
    Dir.mkdir_p(bin_dir)
    Dir.mkdir_p(app_dir)

    File.write(File.join(app_dir, "application.fam"), <<-FAM)
      App(
          appid="quartz_test",
          name="Quartz Test",
          apptype=FlipperAppType.EXTERNAL,
          entry_point="quartz_test_app",
      )
      FAM

    # Fake ufbt: create dist/quartz_test.fap + dist/older.fap, print on both streams.
    ufbt_script = File.join(bin_dir, "ufbt")
    File.write(ufbt_script, <<-SH)
      #!/usr/bin/env sh
      if [ "$1" = "--help" ]; then
        echo "usage: ufbt [--no-vscode] build"
        exit 0
      fi
      echo "ufbt: building"
      echo "ufbt: warning ok" 1>&2
      mkdir -p dist
      echo fap_content > dist/older.fap
      sleep 0.01
      echo fap_content > dist/quartz_test.fap
      exit 0
      SH
    File.chmod(ufbt_script, 0o755)

    original_path = ENV["PATH"]
    ENV["PATH"] = "#{bin_dir}:#{original_path}"

    begin
      driver = Quartz::Build::Driver.new(app_dir)
      result = driver.compile
      File.basename(result.fap_path.to_s).should eq "quartz_test.fap"
    ensure
      ENV["PATH"] = original_path
      FileUtils.rm_rf(tmp)
    end
  end

  it "raises CompileFailed when ufbt exits non-zero" do
    tmp = File.tempname("quartz-build-fail", "")
    Dir.mkdir_p(tmp)
    bin_dir = File.join(tmp, "bin")
    app_dir = File.join(tmp, "app")
    Dir.mkdir_p(bin_dir)
    Dir.mkdir_p(app_dir)
    File.write(File.join(app_dir, "application.fam"), %(App(appid="x", name="X", apptype=FlipperAppType.APP)))

    ufbt_script = File.join(bin_dir, "ufbt")
    File.write(ufbt_script, <<-SH)
      #!/usr/bin/env sh
      if [ "$1" = "--help" ]; then echo "ufbt"; exit 0; fi
      echo "compile error: boom" 1>&2
      exit 1
      SH
    File.chmod(ufbt_script, 0o755)

    original_path = ENV["PATH"]
    ENV["PATH"] = "#{bin_dir}:#{original_path}"

    begin
      driver = Quartz::Build::Driver.new(app_dir)
      expect_raises(Quartz::Build::CompileFailed, /boom/) do
        driver.compile
      end
    ensure
      ENV["PATH"] = original_path
      FileUtils.rm_rf(tmp)
    end
  end
end
