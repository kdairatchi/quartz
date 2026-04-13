require "../spec_helper"
require "file_utils"

describe Quartz::TUI::Views::DevicesView do
  it "renders empty-state hint when no devices" do
    tmp = File.join(Dir.tempdir, "quartz-tui-dv-empty-#{Random.rand(10_000)}")
    Dir.mkdir_p(tmp)
    begin
      Quartz::Device::Enumerator.dev_root = tmp
      v = Quartz::TUI::Views::DevicesView.new
      v.refresh
      lines = v.render_lines(60)
      lines.any?(&.includes?("no devices")).should be_true
      v.selected.should be_nil
    ensure
      Quartz::Device::Enumerator.dev_root = nil
      FileUtils.rm_rf(tmp)
    end
  end

  it "cursor wraps on move_up / move_down" do
    tmp = File.join(Dir.tempdir, "quartz-tui-dv-cursor-#{Random.rand(10_000)}")
    Dir.mkdir_p(tmp)
    begin
      File.write(File.join(tmp, "ttyACM0"), "")
      File.write(File.join(tmp, "ttyACM1"), "")
      Quartz::Device::Enumerator.dev_root = tmp
      v = Quartz::TUI::Views::DevicesView.new
      v.refresh
      v.devices.size.should eq(2)
      v.cursor.should eq(0)
      v.move_down
      v.cursor.should eq(1)
      v.move_down
      v.cursor.should eq(0)
      v.move_up
      v.cursor.should eq(1)
    ensure
      Quartz::Device::Enumerator.dev_root = nil
      FileUtils.rm_rf(tmp)
    end
  end

  it "renders selected marker on cursor row" do
    tmp = File.join(Dir.tempdir, "quartz-tui-dv-marker-#{Random.rand(10_000)}")
    Dir.mkdir_p(tmp)
    begin
      File.write(File.join(tmp, "ttyACM0"), "")
      Quartz::Device::Enumerator.dev_root = tmp
      v = Quartz::TUI::Views::DevicesView.new
      v.refresh
      lines = v.render_lines(80)
      lines.any? { |l| l.starts_with?("> ") && l.includes?("ttyACM0") }.should be_true
    ensure
      Quartz::Device::Enumerator.dev_root = nil
      FileUtils.rm_rf(tmp)
    end
  end
end
