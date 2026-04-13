require "./spec_helper"

describe Quartz::Signal::Legal do
  before_each do
    ENV.delete("QUARTZ_REPLAY_ACK")
    Quartz::Signal::Legal.clear_confirm
  end

  after_all do
    ENV.delete("QUARTZ_REPLAY_ACK")
    Quartz::Signal::Legal.clear_confirm
  end

  it "refuses replay without the ACK env" do
    Quartz::Signal::Legal.on_confirm { |_, _| true }
    Quartz::Signal::Legal.replay_allowed?(:sub_ghz).should be_false
    expect_raises(Quartz::Signal::LegalError, /QUARTZ_REPLAY_ACK/) do
      Quartz::Signal::Legal.replay!(:sub_ghz)
    end
  end

  it "refuses replay without a confirm callback even with ACK" do
    ENV["QUARTZ_REPLAY_ACK"] = "I_OWN_THIS_SIGNAL"
    Quartz::Signal::Legal.replay_allowed?(:nfc).should be_false
    expect_raises(Quartz::Signal::LegalError, /confirmation callback/) do
      Quartz::Signal::Legal.replay!(:nfc)
    end
  end

  it "refuses when confirm callback returns false" do
    ENV["QUARTZ_REPLAY_ACK"] = "I_OWN_THIS_SIGNAL"
    Quartz::Signal::Legal.on_confirm { |_, _| false }
    Quartz::Signal::Legal.replay_allowed?(:rfid).should be_false
    expect_raises(Quartz::Signal::LegalError, /denied/) do
      Quartz::Signal::Legal.replay!(:rfid)
    end
  end

  it "permits replay when ACK + confirm both pass" do
    ENV["QUARTZ_REPLAY_ACK"] = "I_OWN_THIS_SIGNAL"
    seen = [] of Symbol
    Quartz::Signal::Legal.on_confirm do |kind, _opts|
      seen << kind
      true
    end
    Quartz::Signal::Legal.replay_allowed?(:infrared).should be_true
    Quartz::Signal::Legal.replay!(:infrared, {"name" => "tv-power"}).should be_true
    seen.should eq [:infrared, :infrared]
  end

  it "rejects unknown kinds" do
    ENV["QUARTZ_REPLAY_ACK"] = "I_OWN_THIS_SIGNAL"
    Quartz::Signal::Legal.on_confirm { |_, _| true }
    Quartz::Signal::Legal.replay_allowed?(:bluetooth).should be_false
    expect_raises(Quartz::Signal::LegalError, /unknown replay kind/) do
      Quartz::Signal::Legal.replay!(:bluetooth)
    end
  end

  it "rejects a wrong ACK token" do
    ENV["QUARTZ_REPLAY_ACK"] = "yes"
    Quartz::Signal::Legal.on_confirm { |_, _| true }
    Quartz::Signal::Legal.replay_allowed?(:ibutton).should be_false
  end
end
