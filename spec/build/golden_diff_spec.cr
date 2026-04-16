require "../spec_helper"
require "file_utils"

# End-to-end native compile validation.
#
# Compiles a minimal C stub through the full Driver.compile_native pipeline
# (Compiler → Linker → FapPacker) with the real arm-none-eabi toolchain, then
# reads back the .fapmeta section from the output .fap and asserts byte layout.
#
# Uses a stripped-down sdk.opts (no Flipper headers, `-r` partial link) so the
# test runs without a downloaded SDK — just the cross-compiler on PATH.
#
# Skipped when arm-none-eabi-gcc is not on PATH.
describe "native pipeline end-to-end (golden-byte diff)" do
  toolchain_present = !Process.find_executable("arm-none-eabi-gcc").nil?

  it "produces a .fap whose .fapmeta section has the correct byte layout" do
    pending! "arm-none-eabi-gcc not on PATH — run: sudo apt install gcc-arm-none-eabi" unless toolchain_present

    tmp = File.tempname("quartz-golden", "")
    begin
      # ── Minimal SDK tree ──────────────────────────────────────────────────
      # Cache root layout: <root>/<variant>/<channel>/sdk_headers/sdk.opts
      # No Flipper headers — cc_args omit -I include paths.
      # Linker uses `-r` (relocatable ELF) so no linker script is required.
      sdk_cache_root = Path[tmp] / "sdk"
      sdk_headers    = sdk_cache_root / "stock" / "release" / "sdk_headers"
      FileUtils.mkdir_p(sdk_headers.to_s)
      File.write((sdk_headers / "sdk.opts").to_s, <<-JSON)
        {
          "sdk_symbols": "SDK_ROOT_DIR/api_symbols.csv",
          "cc_args": "-mcpu=cortex-m4 -mfloat-abi=hard -mfpu=fpv4-sp-d16 -mthumb -fno-common -nostdlib",
          "cpp_args": "-mcpu=cortex-m4 -mfloat-abi=hard -mfpu=fpv4-sp-d16 -mthumb -fno-common -nostdlib",
          "linker_args": "-mcpu=cortex-m4 -mthumb -r",
          "linker_libs": "",
          "hardware": "7"
        }
        JSON

      # ── Minimal app ───────────────────────────────────────────────────────
      app_dir = Path[tmp] / "hello_test"
      FileUtils.mkdir_p(app_dir.to_s)
      File.write((app_dir / "application.fam").to_s, <<-FAM)
        App(
            appid="hello_test",
            name="Hello Test",
            apptype=FlipperAppType.EXTERNAL,
            entry_point="hello_test_app",
        )
        FAM
      # Strictly conformant C — no Flipper headers, no warnings.
      File.write((app_dir / "hello_test.c").to_s, <<-C)
        int hello_test_app(void *p) {
            (void)p;
            return 0;
        }
        C

      # ── Run the full native pipeline ──────────────────────────────────────
      cache  = Quartz::SDK::Cache.new(sdk_cache_root)
      driver = Quartz::Build::Driver.new(app_dir, cache: cache)
      result = driver.compile_native

      result.fap_path.to_s.should end_with("hello_test.fap")
      File.exists?(result.fap_path.to_s).should be_true

      # ── Extract .fapmeta section ──────────────────────────────────────────
      meta_tmp = Path[tmp] / "meta.bin"
      extract = Process.run(
        "arm-none-eabi-objcopy",
        ["--dump-section", ".fapmeta=#{meta_tmp}", result.fap_path.to_s],
        output: Process::Redirect::Inherit,
        error:  Process::Redirect::Inherit,
      )
      extract.success?.should be_true
      File.exists?(meta_tmp.to_s).should be_true

      meta = File.read(meta_tmp.to_s).to_slice

      # ── Byte-layout assertions ────────────────────────────────────────────
      # See FapManifest packed layout comment; all offsets are 0-based.
      meta.size.should eq Quartz::Build::FapManifest::SERIALIZED_SIZE # 85

      # Magic 0x52474448 little-endian → 48 44 47 52
      meta[0].should eq 0x48_u8
      meta[1].should eq 0x44_u8
      meta[2].should eq 0x47_u8
      meta[3].should eq 0x52_u8

      # manifest_version = 1 (u32 LE) → 01 00 00 00
      meta[4].should eq 0x01_u8
      meta[5].should eq 0x00_u8
      meta[6].should eq 0x00_u8
      meta[7].should eq 0x00_u8

      # hardware_target at offset 12 (from sdk.opts hardware:"7")
      # u16 LE: 07 00
      meta[12].should eq 0x07_u8
      meta[13].should eq 0x00_u8

      # name[32] at offset 20: "Hello Test\0..."
      app_name = "Hello Test"
      app_name.bytes.each_with_index do |byte, i|
        meta[20 + i].should eq byte.to_u8
      end
      meta[20 + app_name.size].should eq 0_u8 # null terminator

      # has_icon at offset 52 — no icon in this build
      meta[52].should eq 0_u8

    ensure
      FileUtils.rm_rf(tmp)
    end
  end
end
