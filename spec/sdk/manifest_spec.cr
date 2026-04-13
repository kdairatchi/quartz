require "../spec_helper"

describe Quartz::SDK::Manifest do
  it "parses key=value sdk.opts lines" do
    src = <<-OPTS
      # Flipper SDK opts sample
      SDK_API_VERSION=86.0
      HARDWARE_TARGET=f7
      SDK_SYMBOLS="targets/f7/api_symbols.csv"
      CC_ARGS='-mcpu=cortex-m4 -DSTM32WB55xx'
      LINKER_ARGS=-Tlinker.ld
      OPTS

    m = Quartz::SDK::Manifest.parse(src)
    m.api_version.should eq "86.0"
    m.hardware_target.should eq "f7"
    m.sdk_symbols.should eq "targets/f7/api_symbols.csv"
    m.cc_args.should eq "-mcpu=cortex-m4 -DSTM32WB55xx"
    m.linker_args.should eq "-Tlinker.ld"
    m.raw.size.should be >= 5
  end

  it "tolerates blank lines and unknown keys" do
    m = Quartz::SDK::Manifest.parse("\n\nFOO=bar\nSDK_API_VERSION=1.2\n")
    m.api_version.should eq "1.2"
    m.raw["FOO"]?.should eq "bar"
  end

  it "returns empty defaults when fields missing" do
    m = Quartz::SDK::Manifest.parse("")
    m.api_version.should eq ""
    m.hardware_target.should eq ""
    m.sdk_symbols.should eq ""
  end
end
