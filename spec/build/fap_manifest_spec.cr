require "../spec_helper"

describe Quartz::Build::FapManifest do
  it "serializes to exactly 85 bytes" do
    m = Quartz::Build::FapManifest.new(
      name: "Hello", api_major: 86_u16, api_minor: 1_u16,
      hardware_target: 7_u16,
    )
    m.to_bytes.size.should eq 85
  end

  it "starts with the FAP magic 0x52474448 little-endian" do
    m = Quartz::Build::FapManifest.new(
      name: "X", api_major: 0_u16, api_minor: 0_u16, hardware_target: 0_u16,
    )
    b = m.to_bytes
    # 0x52474448 little-endian = 48 44 47 52
    b[0].should eq 0x48_u8
    b[1].should eq 0x44_u8
    b[2].should eq 0x47_u8
    b[3].should eq 0x52_u8
  end

  it "places manifest_version=1 at offset 4" do
    m = Quartz::Build::FapManifest.new(name: "X", api_major: 0_u16, api_minor: 0_u16, hardware_target: 0_u16)
    b = m.to_bytes
    b[4].should eq 1_u8
    b[5].should eq 0_u8
  end

  it "writes api_version as (minor, major) u16s at offset 8" do
    m = Quartz::Build::FapManifest.new(
      name: "X", api_major: 0x8600_u16, api_minor: 0x1234_u16, hardware_target: 0x0007_u16,
    )
    b = m.to_bytes
    # minor @ 8..9
    b[8].should eq 0x34_u8
    b[9].should eq 0x12_u8
    # major @ 10..11
    b[10].should eq 0x00_u8
    b[11].should eq 0x86_u8
    # hardware_target @ 12..13
    b[12].should eq 0x07_u8
    b[13].should eq 0x00_u8
  end

  it "null-terminates and zero-pads the name field" do
    m = Quartz::Build::FapManifest.new(name: "abc", api_major: 0_u16, api_minor: 0_u16, hardware_target: 0_u16)
    b = m.to_bytes
    # name starts at offset 14 + 2 (stack_size) + 4 (app_version) = 20
    b[20].should eq 'a'.ord.to_u8
    b[21].should eq 'b'.ord.to_u8
    b[22].should eq 'c'.ord.to_u8
    b[23].should eq 0_u8
    b[51].should eq 0_u8 # still within name (20..51 = 32 bytes)
  end

  it "truncates over-long names to 31 bytes + null" do
    long = "x" * 100
    m = Quartz::Build::FapManifest.new(name: long, api_major: 0_u16, api_minor: 0_u16, hardware_target: 0_u16)
    b = m.to_bytes
    (20..50).each { |i| b[i].should eq 'x'.ord.to_u8 }
    b[51].should eq 0_u8 # 32nd byte of name = null terminator
  end

  it "sets has_icon=0 when no icon, pads icon field with zeros" do
    m = Quartz::Build::FapManifest.new(name: "X", api_major: 0_u16, api_minor: 0_u16, hardware_target: 0_u16)
    b = m.to_bytes
    # has_icon at offset 52 (20 + 32)
    b[52].should eq 0_u8
    # icon bytes 53..84 all zero
    (53..84).each { |i| b[i].should eq 0_u8 }
  end

  it "writes icon bytes when present" do
    icon = Bytes.new(32) { |i| i.to_u8 }
    m = Quartz::Build::FapManifest.new(
      name: "X", api_major: 0_u16, api_minor: 0_u16, hardware_target: 0_u16, icon: icon,
    )
    b = m.to_bytes
    b[52].should eq 1_u8
    b[53].should eq 0_u8
    b[54].should eq 1_u8
    b[84].should eq 31_u8
  end

  it "rejects oversized icons" do
    icon = Bytes.new(33)
    expect_raises(Quartz::Build::Error, /icon too big/) do
      Quartz::Build::FapManifest.new(
        name: "X", api_major: 0_u16, api_minor: 0_u16, hardware_target: 0_u16, icon: icon,
      )
    end
  end
end

describe Quartz::Build::FapPacker do
  it "invokes objcopy with --add-section .fapmeta and --set-section-flags" do
    tmp = File.tempname("quartz-pack", "")
    Dir.mkdir_p(tmp)
    begin
      bin = File.join(tmp, "bin")
      Dir.mkdir_p(bin)
      gcc = File.join(bin, "arm-none-eabi-gcc")
      File.write(gcc, "#!/bin/sh\necho 12.3.1\n")
      File.chmod(gcc, 0o755)
      tc = Quartz::Build::Toolchain.from_bin_dir(bin, Quartz::Build::Toolchain::Source::System).not_nil!

      elf = File.join(tmp, "app.elf")
      fap = File.join(tmp, "app.fap")
      File.write(elf, "\x7fELF-partial")

      captured_args : Array(String)? = nil
      meta_seen_size = 0
      runner = Quartz::Build::FapPacker::Runner.new do |_, args|
        captured_args = args
        section_arg = args[args.index("--add-section").not_nil! + 1]
        meta_path = section_arg.split("=", 2)[1]
        meta_seen_size = File.size(meta_path).to_i
        File.write(fap, "\x7fELF-with-meta")
        {0, ""}
      end

      packer = Quartz::Build::FapPacker.new(tc, runner)
      manifest = Quartz::Build::FapManifest.new(name: "Hi", api_major: 86_u16, api_minor: 0_u16, hardware_target: 7_u16)
      result = packer.pack(elf, manifest, fap)

      result.should eq fap
      File.exists?(fap).should be_true
      captured_args.not_nil!.should contain "--add-section"
      captured_args.not_nil!.should contain "--set-section-flags"
      meta_seen_size.should eq 85
      # Temp manifest should be cleaned up.
      File.exists?("#{fap}.fapmeta.bin").should be_false
    ensure
      FileUtils.rm_rf(tmp)
    end
  end

  it "raises CompileFailed when objcopy exits non-zero" do
    tmp = File.tempname("quartz-pack", "")
    Dir.mkdir_p(tmp)
    begin
      bin = File.join(tmp, "bin")
      Dir.mkdir_p(bin)
      gcc = File.join(bin, "arm-none-eabi-gcc")
      File.write(gcc, "#!/bin/sh\necho 1.0\n")
      File.chmod(gcc, 0o755)
      tc = Quartz::Build::Toolchain.from_bin_dir(bin, Quartz::Build::Toolchain::Source::System).not_nil!

      elf = File.join(tmp, "app.elf")
      File.write(elf, "\x7fELF")

      runner = Quartz::Build::FapPacker::Runner.new { |_, _| {1, "bad elf"} }
      packer = Quartz::Build::FapPacker.new(tc, runner)
      manifest = Quartz::Build::FapManifest.new(name: "X", api_major: 0_u16, api_minor: 0_u16, hardware_target: 0_u16)

      expect_raises(Quartz::Build::CompileFailed, /bad elf/) do
        packer.pack(elf, manifest, File.join(tmp, "a.fap"))
      end
    ensure
      FileUtils.rm_rf(tmp)
    end
  end
end
