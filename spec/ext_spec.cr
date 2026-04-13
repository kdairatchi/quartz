require "spec"
require "../src/quartz/ext"

class DummyImpl
end

describe Quartz::Ext do
  before_each { Quartz::Ext.clear! }

  it "registers and retrieves by kind+name" do
    Quartz::Ext.register(:transport, "dummy", DummyImpl)
    Quartz::Ext.get(:transport, "dummy").should eq "DummyImpl"
  end

  it "lists registered names sorted" do
    Quartz::Ext.register(:sdk_source, "beta", DummyImpl)
    Quartz::Ext.register(:sdk_source, "alpha", DummyImpl)
    Quartz::Ext.list(:sdk_source).should eq ["alpha", "beta"]
  end

  it "returns nil for missing names" do
    Quartz::Ext.get(:transport, "ghost").should be_nil
  end

  it "returns empty list for empty kinds" do
    Quartz::Ext.list(:signal_decoder).should eq [] of String
  end

  it "raises DuplicateName when re-registering the same pair" do
    Quartz::Ext.register(:build_driver, "ufbt", DummyImpl)
    expect_raises(Quartz::Ext::DuplicateName) do
      Quartz::Ext.register(:build_driver, "ufbt", DummyImpl)
    end
  end

  it "raises UnknownKind for an unsupported kind" do
    expect_raises(Quartz::Ext::UnknownKind) do
      Quartz::Ext.register(:bogus, "x", DummyImpl)
    end
  end

  it "isolates names per kind" do
    Quartz::Ext.register(:transport, "same", DummyImpl)
    Quartz::Ext.register(:build_driver, "same", DummyImpl)
    Quartz::Ext.list(:transport).should contain "same"
    Quartz::Ext.list(:build_driver).should contain "same"
  end

  it "returns an array of strings for discover_paths" do
    Quartz::Ext.discover_paths.should be_a(Array(String))
  end
end
