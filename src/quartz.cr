module Quartz
  VERSION = {{ `shards version "#{__DIR__}/.."`.chomp.stringify }}
end

require "./quartz/transport"
require "./quartz/transport/serial"
require "./quartz/transport/ble"
require "./quartz/transport/sim"
require "./quartz/rpc/varint"
require "./quartz/rpc/frame"
require "./quartz/rpc/pb"
require "./quartz/rpc/messages"
require "./quartz/rpc/client"
require "./quartz/ai/router"
require "./quartz/ai/ollama"
require "./quartz/ai/claude"
require "./quartz/cli"

exit Quartz::CLI.run(ARGV) if PROGRAM_NAME.ends_with?("/quartz") || File.basename(PROGRAM_NAME) == "quartz"
