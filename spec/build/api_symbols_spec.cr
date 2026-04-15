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
end
