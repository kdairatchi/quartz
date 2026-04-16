require "../spec_helper"
require "file_utils"

describe Quartz::Build::StubGenerator do
  it "asm_for emits .weak + bx lr for functions" do
    api = Quartz::Build::ApiSymbols.new(
      87_u16, 1_u16,
      functions: ["furi_record_open", "furi_mutex_alloc"],
      variables: [] of String,
    )
    tc_dummy = Quartz::Build::Toolchain.new(
      gcc: "arm-none-eabi-gcc", gpp: "arm-none-eabi-g++",
      ld: "arm-none-eabi-ld", objcopy: "arm-none-eabi-objcopy",
      ar: "arm-none-eabi-ar", strip: "arm-none-eabi-strip",
      version: "14.2", source: Quartz::Build::Toolchain::Source::System,
    )
    gen = Quartz::Build::StubGenerator.new(tc_dummy)
    stub_asm = gen.asm_for(api)

    stub_asm.should contain ".weak furi_record_open"
    stub_asm.should contain "furi_record_open: bx lr"
    stub_asm.should contain ".weak furi_mutex_alloc"
    stub_asm.should_not contain ".section .bss"  # no variables
  end

  it "asm_for emits .section .bss for variables" do
    api = Quartz::Build::ApiSymbols.new(
      87_u16, 1_u16,
      functions: [] of String,
      variables: ["furi_hal_rtc_datetime"],
    )
    tc_dummy = Quartz::Build::Toolchain.new(
      gcc: "arm-none-eabi-gcc", gpp: "arm-none-eabi-g++",
      ld: "arm-none-eabi-ld", objcopy: "arm-none-eabi-objcopy",
      ar: "arm-none-eabi-ar", strip: "arm-none-eabi-strip",
      version: "14.2", source: Quartz::Build::Toolchain::Source::System,
    )
    gen = Quartz::Build::StubGenerator.new(tc_dummy)
    stub_asm = gen.asm_for(api)

    stub_asm.should contain ".section .bss"
    stub_asm.should contain ".weak furi_hal_rtc_datetime"
    stub_asm.should contain "furi_hal_rtc_datetime: .word 0"
  end

  it "generate produces libflipperapi.a with real toolchain", tags: "integration" do
    pending! "arm-none-eabi-gcc not on PATH — install gcc-arm-none-eabi" unless Process.find_executable("arm-none-eabi-gcc")

    tc = Quartz::Build::Toolchain.resolve
    api = Quartz::Build::ApiSymbols.new(
      87_u16, 1_u16,
      functions: ["furi_record_open", "furi_mutex_alloc"],
      variables: ["furi_hal_rtc_datetime"],
    )

    tmp = File.tempname("quartz-stubs", "")
    begin
      gen = Quartz::Build::StubGenerator.new(tc)
      lib_path = gen.generate(api, tmp)

      File.exists?(lib_path).should be_true
      lib_path.should end_with("libflipperapi.a")

      # Verify the archive contains the expected symbols
      nm_out = IO::Memory.new
      Process.run("arm-none-eabi-nm", [lib_path], output: nm_out, error: Process::Redirect::Inherit)
      symbols = nm_out.to_s
      symbols.should contain "furi_record_open"
      symbols.should contain "furi_mutex_alloc"
      symbols.should contain "furi_hal_rtc_datetime"
    ensure
      FileUtils.rm_rf(tmp)
    end
  end

  it "generate is idempotent — second call with same symbols reuses cache", tags: "integration" do
    pending! "arm-none-eabi-gcc not on PATH — install gcc-arm-none-eabi" unless Process.find_executable("arm-none-eabi-gcc")

    tc = Quartz::Build::Toolchain.resolve
    api = Quartz::Build::ApiSymbols.new(
      87_u16, 1_u16,
      functions: ["furi_record_open"],
      variables: [] of String,
    )

    tmp = File.tempname("quartz-stubs-cache", "")
    begin
      gen = Quartz::Build::StubGenerator.new(tc)
      lp1 = gen.generate(api, tmp)
      mtime1 = File.info(lp1).modification_time

      # Sleep just enough for mtime to differ if the file were regenerated
      sleep 10.milliseconds

      lp2 = gen.generate(api, tmp)
      mtime2 = File.info(lp2).modification_time

      lp1.should eq lp2
      mtime1.should eq mtime2  # cached — not rebuilt
    ensure
      FileUtils.rm_rf(tmp)
    end
  end
end
