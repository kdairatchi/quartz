# signal-dump — parse a Flipper signal file, print fields, verify round-trip.
#
# usage:
#   crystal run examples/signal-dump/main.cr -- spec/fixtures/sub_ghz/synthetic_princeton.sub
#
# This is equivalent to `quartz signal info <path>` plus a parse→dump→reparse
# equality check. DATA ONLY — no replay.

require "../../src/quartz/signal"

path = ARGV.first?
unless path
  STDERR.puts "usage: signal-dump <file.sub|.nfc|.ir|.ibtn|.rfid>"
  exit 1
end

ext = File.extname(path).downcase

case ext
when ".sub"
  f = Quartz::Signal::SubGhz.load(path)
  puts "sub_ghz: freq=#{f.frequency} preset=#{f.preset} protocol=#{f.protocol}"
  dumped = f.dump
  reparsed = Quartz::Signal::SubGhz.parse(dumped)
  puts "roundtrip ok: #{reparsed.frequency == f.frequency}"
when ".nfc"
  f = Quartz::Signal::NFC.load(path)
  puts "nfc: device=#{f.device_type} uid=#{Quartz::Signal::FFF.dump_hex(f.uid)} blocks=#{f.blocks.size}"
  reparsed = Quartz::Signal::NFC.parse(f.dump)
  puts "roundtrip ok: #{reparsed.uid == f.uid && reparsed.blocks == f.blocks}"
when ".ir"
  f = Quartz::Signal::Infrared.load(path)
  puts "ir: signals=#{f.signals.size}"
  f.signals.each { |s| puts "  - #{s.name} (#{s.type})" }
  reparsed = Quartz::Signal::Infrared.parse(f.dump)
  puts "roundtrip ok: #{reparsed.signals.size == f.signals.size}"
when ".ibtn"
  f = Quartz::Signal::IButton.load(path)
  puts "ibutton: #{f.key_type} #{Quartz::Signal::FFF.dump_hex(f.data)}"
when ".rfid"
  f = Quartz::Signal::RFID.load(path)
  puts "rfid: #{f.key_type} #{Quartz::Signal::FFF.dump_hex(f.data)}"
else
  STDERR.puts "signal-dump: unknown ext: #{ext}"
  exit 1
end

puts "content_id: #{Quartz::Signal::ContentId.of(path)}"
