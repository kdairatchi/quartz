require "./pb"

module Quartz
  module RPC
    enum CommandStatus : UInt32
      OK                                    =  0
      ERROR                                 =  1
      ERROR_DECODE                          =  2
      ERROR_NOT_IMPLEMENTED                 =  3
      ERROR_BUSY                            =  4
      ERROR_CONTINUOUS_COMMAND_INTERRUPTED  = 14
      ERROR_INVALID_PARAMETERS              = 15
    end

    module System
      struct PingRequest
        property data : Bytes

        def initialize(@data : Bytes = Bytes.empty)
        end

        def encode : Bytes
          io = IO::Memory.new
          PB.write_bytes(io, 1, @data) unless @data.empty?
          io.to_slice.dup
        end

        def self.decode(bytes : Bytes) : PingRequest
          io = IO::Memory.new(bytes)
          msg = PingRequest.new
          while tag = PB.read_tag(io)
            field, wire = tag
            case field
            when 1 then msg.data = PB.read_bytes(io)
            else        PB.skip(io, wire)
            end
          end
          msg
        end
      end

      struct PingResponse
        property data : Bytes

        def initialize(@data : Bytes = Bytes.empty)
        end

        def encode : Bytes
          io = IO::Memory.new
          PB.write_bytes(io, 1, @data) unless @data.empty?
          io.to_slice.dup
        end

        def self.decode(bytes : Bytes) : PingResponse
          io = IO::Memory.new(bytes)
          msg = PingResponse.new
          while tag = PB.read_tag(io)
            field, wire = tag
            case field
            when 1 then msg.data = PB.read_bytes(io)
            else        PB.skip(io, wire)
            end
          end
          msg
        end
      end
    end

    # Main envelope. Oneof `content` is modeled as a sum type via nilable fields;
    # encode writes whichever is set (caller sets exactly one).
    # Field numbers per vendor/proto/flipper.proto @ 1c84fa4.
    struct Main
      FIELD_SYSTEM_PING_REQUEST  = 5
      FIELD_SYSTEM_PING_RESPONSE = 6

      property command_id : UInt32
      property command_status : CommandStatus
      property has_next : Bool
      property system_ping_request : System::PingRequest?
      property system_ping_response : System::PingResponse?

      def initialize(
        @command_id : UInt32 = 0_u32,
        @command_status : CommandStatus = CommandStatus::OK,
        @has_next : Bool = false,
        @system_ping_request : System::PingRequest? = nil,
        @system_ping_response : System::PingResponse? = nil
      )
      end

      def encode : Bytes
        io = IO::Memory.new
        PB.write_uint32(io, 1, @command_id)
        PB.write_uint32(io, 2, @command_status.value)
        PB.write_bool(io, 3, @has_next)
        if req = @system_ping_request
          PB.write_message(io, FIELD_SYSTEM_PING_REQUEST, req.encode)
        end
        if resp = @system_ping_response
          PB.write_message(io, FIELD_SYSTEM_PING_RESPONSE, resp.encode)
        end
        io.to_slice.dup
      end

      def self.decode(bytes : Bytes) : Main
        io = IO::Memory.new(bytes)
        msg = Main.new
        while tag = PB.read_tag(io)
          field, wire = tag
          case field
          when 1 then msg.command_id = Varint.read(io).to_u32
          when 2 then msg.command_status = CommandStatus.new(Varint.read(io).to_u32)
          when 3 then msg.has_next = Varint.read(io) != 0
          when FIELD_SYSTEM_PING_REQUEST
            msg.system_ping_request = System::PingRequest.decode(PB.read_bytes(io))
          when FIELD_SYSTEM_PING_RESPONSE
            msg.system_ping_response = System::PingResponse.decode(PB.read_bytes(io))
          else
            PB.skip(io, wire)
          end
        end
        msg
      end
    end
  end
end
