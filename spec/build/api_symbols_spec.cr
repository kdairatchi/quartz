require "../spec_helper"

describe Quartz::Build::ApiSymbols do
  it "parses MAJOR.MINOR from the Version row" do
    raw = "entry,status,name,type,params\nVersion,+,87.1,,\nHeader,+,foo.h,,\n"
    api = Quartz::Build::ApiSymbols.parse(raw)
    api.api_major.should eq 87_u16
    api.api_minor.should eq 1_u16
  end

  it "loads the real fixture" do
    api = Quartz::Build::ApiSymbols.load("spec/fixtures/sdk/api_symbols.csv")
    api.api_major.should eq 87_u16
    api.api_minor.should eq 1_u16
  end

  it "ignores non-Version rows even if they precede it" do
    raw = "entry,status,name,type,params\nHeader,+,a.h,,\nVersion,+,12.34,,\n"
    api = Quartz::Build::ApiSymbols.parse(raw)
    api.api_major.should eq 12_u16
    api.api_minor.should eq 34_u16
  end

  it "raises when no Version row is present" do
    expect_raises(Quartz::Build::Error, /no Version row/) do
      Quartz::Build::ApiSymbols.parse("entry,status,name,type,params\nHeader,+,a.h,,\n")
    end
  end

  it "raises on malformed version field" do
    expect_raises(Quartz::Build::Error, /malformed Version/) do
      Quartz::Build::ApiSymbols.parse("entry,status,name,type,params\nVersion,+,87,,\n")
    end
  end

  it "raises when the file is missing" do
    expect_raises(Quartz::Build::Error, /not found/) do
      Quartz::Build::ApiSymbols.load("spec/fixtures/sdk/does_not_exist.csv")
    end
  end

  it "parses Function entries with status +" do
    raw = "entry,status,name,type,params\nVersion,+,1.0,,\n" \
          "Function,+,furi_record_open,,\nFunction,+,furi_mutex_alloc,,\n"
    api = Quartz::Build::ApiSymbols.parse(raw)
    api.functions.should eq ["furi_record_open", "furi_mutex_alloc"]
    api.variables.should be_empty
  end

  it "excludes Function entries with status -" do
    raw = "entry,status,name,type,params\nVersion,+,1.0,,\n" \
          "Function,-,furi_old_removed,,\n"
    api = Quartz::Build::ApiSymbols.parse(raw)
    api.functions.should be_empty
  end

  it "parses Variable entries with status +" do
    raw = "entry,status,name,type,params\nVersion,+,1.0,,\n" \
          "Variable,+,furi_hal_rtc_datetime,,\n"
    api = Quartz::Build::ApiSymbols.parse(raw)
    api.variables.should eq ["furi_hal_rtc_datetime"]
  end

  it "has_symbols? is true when functions or variables present" do
    api = Quartz::Build::ApiSymbols.new(1_u16, 0_u16, ["func_a"], [] of String)
    api.has_symbols?.should be_true
    api2 = Quartz::Build::ApiSymbols.new(1_u16, 0_u16)
    api2.has_symbols?.should be_false
  end

  it "loads Function and Variable entries from the fixture" do
    api = Quartz::Build::ApiSymbols.load("spec/fixtures/sdk/api_symbols.csv")
    api.functions.should contain "furi_record_open"
    api.functions.should contain "furi_record_close"
    api.functions.should_not contain "furi_old_removed_api"  # status "-"
    api.variables.should contain "furi_hal_rtc_datetime"
    api.variables.should_not contain "furi_deprecated_var"   # status "-"
  end
end
