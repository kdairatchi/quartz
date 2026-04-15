require "../spec_helper"

describe Quartz::Build::SdkOpts do
  fixture = File.join(__DIR__, "..", "fixtures", "sdk", "sdk.opts")

  it "loads a real sdk.opts fixture" do
    opts = Quartz::Build::SdkOpts.load(fixture)
    opts.hardware.should eq "7"
    opts.linker_libs.should eq ["m", "gcc", "stdc++", "supc++"]
    opts.cc_args.should contain "-mcpu=cortex-m4"
    opts.cc_args.should contain "-mfpu=fpv4-sp-d16"
    opts.cpp_args.should contain "-std=c++20"
  end

  it "preserves quoted defines with embedded spaces" do
    opts = Quartz::Build::SdkOpts.load(fixture)
    # sdk.opts defines e.g. -D"M_MEMORY_FULL(x)=abort()" — must stay one arg.
    memory_full = opts.cc_args.find { |a| a.includes?("M_MEMORY_FULL") }
    memory_full.should_not be_nil
    memory_full.not_nil!.should contain "abort()"
  end

  it "substitutes SDK_ROOT_DIR in cc_args_for" do
    opts = Quartz::Build::SdkOpts.load(fixture)
    resolved = opts.cc_args_for("/tmp/my-sdk")
    resolved.any?(&.includes?("SDK_ROOT_DIR")).should be_false
    resolved.any?(&.includes?("/tmp/my-sdk")).should be_true
  end

  it "substitutes entrypoint and map file in linker_args_for" do
    opts = Quartz::Build::SdkOpts.load(fixture)
    resolved = opts.linker_args_for("/sdk", "app_entry_point", "/tmp/out.map")
    resolved.any?(&.includes?("SDK_APP_EP_SUBST")).should be_false
    resolved.any?(&.includes?("SDK_MAP_FILE_SUBST")).should be_false
    resolved.any?(&.includes?("app_entry_point")).should be_true
    resolved.any?(&.includes?("/tmp/out.map")).should be_true
  end

  it "resolves sdk_symbols_path" do
    opts = Quartz::Build::SdkOpts.load(fixture)
    opts.sdk_symbols_path("/sdk").should eq "/sdk/f7_sdk/targets/f7/api_symbols.csv"
  end

  it "raises Build::Error on malformed JSON" do
    expect_raises(Quartz::Build::Error, /not valid JSON/) do
      Quartz::Build::SdkOpts.parse("{ not json")
    end
  end

  it "raises Build::Error on missing required key" do
    expect_raises(Quartz::Build::Error, /missing key/) do
      Quartz::Build::SdkOpts.parse(%({"cc_args": "-x"}))
    end
  end

  it "raises when file is absent" do
    expect_raises(Quartz::Build::Error, /not found/) do
      Quartz::Build::SdkOpts.load("/nonexistent/sdk.opts")
    end
  end
end
