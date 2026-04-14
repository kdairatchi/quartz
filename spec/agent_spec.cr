require "./spec_helper"

# Poke the private JSON extractor via a tiny harness.
module Quartz::Agent
  def self.__extract_json_for_spec(s : String) : String?
    extract_json(s)
  end
end

describe Quartz::Agent do
  it "extracts a bare JSON object" do
    Quartz::Agent.__extract_json_for_spec(%({"tool":"press","args":{"key":"ok"}}))
      .should eq %({"tool":"press","args":{"key":"ok"}})
  end

  it "extracts JSON inside prose" do
    reply = "Sure thing! here is my step:\n{\"think\":\"go\",\"done\":true,\"result\":\"ok\"}\nhope that helps"
    Quartz::Agent.__extract_json_for_spec(reply)
      .should eq %({"think":"go","done":true,"result":"ok"})
  end

  it "handles JSON with nested braces inside strings" do
    reply = %(prefix {"tool":"press","args":{"key":"{fake}"}} suffix)
    Quartz::Agent.__extract_json_for_spec(reply)
      .should eq %({"tool":"press","args":{"key":"{fake}"}})
  end

  it "returns nil for input with no JSON" do
    Quartz::Agent.__extract_json_for_spec("no json here").should be_nil
  end

  it "parses a Step from a valid JSON string" do
    step = Quartz::Agent::Step.from_json(%({"tool":"press","args":{"key":"ok"}}))
    step.tool.should eq "press"
    step.done.should be_nil
  end

  it "parses a done step" do
    step = Quartz::Agent::Step.from_json(%({"done":true,"result":"finished"}))
    step.done.should be_true
    step.result.should eq "finished"
  end
end
