require "spec"
require "file_utils"
require "../../src/quartz/device/enumerator"

describe Quartz::Device::Enumerator do
  it "lists entries in a mocked /dev root" do
    tmp = File.join(Dir.tempdir, "quartz-dev-#{Random.rand(10_000)}")
    Dir.mkdir_p(tmp)
    begin
      File.write(File.join(tmp, "ttyACM0"), "")
      File.write(File.join(tmp, "ttyACM1"), "")
      File.write(File.join(tmp, "cu.usbmodem14201"), "")
      File.write(File.join(tmp, "null"), "")
      File.write(File.join(tmp, "random-noise"), "")

      Quartz::Device::Enumerator.dev_root = tmp
      list = Quartz::Device::Enumerator.list
      ports = list.map(&.port)
      ports.should contain(File.join(tmp, "ttyACM0"))
      ports.should contain(File.join(tmp, "ttyACM1"))
      ports.should contain(File.join(tmp, "cu.usbmodem14201"))
      ports.any? { |p| p.ends_with?("null") }.should be_false
      ports.any? { |p| p.ends_with?("random-noise") }.should be_false
    ensure
      Quartz::Device::Enumerator.dev_root = nil
      FileUtils.rm_rf(tmp)
    end
  end

  it "returns an empty array when root has no devices" do
    tmp = File.join(Dir.tempdir, "quartz-dev-empty-#{Random.rand(10_000)}")
    Dir.mkdir_p(tmp)
    begin
      Quartz::Device::Enumerator.dev_root = tmp
      Quartz::Device::Enumerator.list.should eq([] of Quartz::Device::DeviceInfo)
    ensure
      Quartz::Device::Enumerator.dev_root = nil
      FileUtils.rm_rf(tmp)
    end
  end

  it "captures metadata fields on DeviceInfo" do
    info = Quartz::Device::DeviceInfo.new(
      port: "/dev/ttyACM9",
      name: "Flipper kdai",
      serial: "DEADBEEF",
      firmware_variant: "rm",
    )
    info.port.should eq("/dev/ttyACM9")
    info.name.should eq("Flipper kdai")
    info.serial.should eq("DEADBEEF")
    info.firmware_variant.should eq("rm")
  end
end
