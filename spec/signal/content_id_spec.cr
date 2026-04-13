require "./spec_helper"

describe Quartz::Signal::ContentId do
  it "produces stable ids with the q1: prefix" do
    id = Quartz::Signal::ContentId.of_bytes("hello\n".to_slice)
    id.should start_with("q1:")
    id.size.should eq 3 + 64
  end

  it "is insensitive to trailing whitespace and CRLF" do
    a = Quartz::Signal::ContentId.of_bytes("Filetype: X\nVersion: 1\n".to_slice)
    b = Quartz::Signal::ContentId.of_bytes("Filetype: X   \r\nVersion: 1\r\n\r\n".to_slice)
    a.should eq b
  end

  it "differentiates on meaningful content" do
    a = Quartz::Signal::ContentId.of_bytes("Frequency: 433920000\n".to_slice)
    b = Quartz::Signal::ContentId.of_bytes("Frequency: 868350000\n".to_slice)
    a.should_not eq b
  end

  it "matches known vector for empty canonical form" do
    id = Quartz::Signal::ContentId.of_bytes("\n\n  \n".to_slice)
    id.should eq "q1:" + "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
  end
end
