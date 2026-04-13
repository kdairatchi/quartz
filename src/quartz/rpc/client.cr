require "../errors"
require "../transport"
require "./frame"
require "./messages"

module Quartz
  module RPC
    class Error < Quartz::Error
      getter status : CommandStatus

      def initialize(@status : CommandStatus, message : String? = nil)
        super(message || "rpc error: #{@status}")
      end
    end

    class Client
      @next_id : UInt32 = 1_u32

      def initialize(@transport : Transport)
      end

      def ping(payload : Bytes = Random::Secure.random_bytes(8)) : Bytes
        req = Main.new(
          command_id: next_id,
          system_ping_request: System::PingRequest.new(payload)
        )
        Frame.write(@transport, req.encode)
        reply = Main.decode(Frame.read(@transport))
        if reply.command_status != CommandStatus::OK
          raise Error.new(reply.command_status)
        end
        resp = reply.system_ping_response
        raise Error.new(CommandStatus::ERROR_DECODE, "ping: missing PingResponse") unless resp
        resp.data
      end

      private def next_id : UInt32
        id = @next_id
        @next_id &+= 1_u32
        id
      end
    end
  end
end
