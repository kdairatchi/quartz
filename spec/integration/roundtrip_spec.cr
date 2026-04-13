require "./integration_helper_spec"

# Mock build driver: consumes an app dir containing application.fam,
# parses it via Quartz::FAM::Parser, and emits a fake .fap file.
class MockBuildDriver
  getter app_dir : String
  getter out_path : String

  def initialize(@app_dir : String)
    @out_path = File.join(@app_dir, "dist", "mock.fap")
  end

  def compile : String
    fam_path = File.join(@app_dir, "application.fam")
    raise "no application.fam in #{@app_dir}" unless File.exists?(fam_path)
    entries = Quartz::FAM::Parser.parse(File.read(fam_path))
    raise "no App() entries" if entries.empty?
    Dir.mkdir_p(File.dirname(@out_path))
    File.write(@out_path, "MOCK-FAP\n#{entries.first.appid}\n")
    @out_path
  end
end

describe "integration: fam -> build -> fap roundtrip" do
  before_each { Quartz::Ext.clear! }

  it "parses fam, drives a mock build, discovers the fap" do
    tmp = File.tempname("quartz-rt")
    Dir.mkdir_p(tmp)
    begin
      File.write(File.join(tmp, "application.fam"), <<-FAM)
      App(
          appid="rt_app",
          name="Roundtrip",
          apptype=FlipperAppType.EXTERNAL,
          entry_point="rt_main",
      )
      FAM

      Quartz::Ext.register(:build_driver, "mock", MockBuildDriver)
      impl = Quartz::Ext.get(:build_driver, "mock")
      impl.should eq "MockBuildDriver"

      driver = MockBuildDriver.new(tmp)
      fap = driver.compile
      File.exists?(fap).should be_true

      discovered = Dir.glob(File.join(tmp, "dist", "*.fap"))
      discovered.size.should eq 1
      File.read(discovered.first).should contain("rt_app")
    ensure
      FileUtils.rm_rf(tmp) if Dir.exists?(tmp)
    end
  end
end
