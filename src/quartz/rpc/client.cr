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

      # Streams DeviceInfoResponse key/value pairs until has_next=false.
      def device_info(& : String, String ->) : Nil
        req = Main.new(
          command_id: next_id,
          system_device_info_request: System::DeviceInfoRequest.new
        )
        Frame.write(@transport, req.encode)
        loop do
          reply = Main.decode(Frame.read(@transport))
          if reply.command_status != CommandStatus::OK
            raise Error.new(reply.command_status)
          end
          if resp = reply.system_device_info_response
            yield resp.key, resp.value
          end
          break unless reply.has_next
        end
      end

      # Streams files under `path`. Yields each File entry across chunks
      # until has_next=false.
      def storage_list(path : String, & : Storage::File ->) : Nil
        req = Main.new(
          command_id: next_id,
          storage_list_request: Storage::ListRequest.new(path)
        )
        Frame.write(@transport, req.encode)
        loop do
          reply = Main.decode(Frame.read(@transport))
          if reply.command_status != CommandStatus::OK
            raise Error.new(reply.command_status)
          end
          reply.storage_list_response.try(&.files.each { |f| yield f })
          break unless reply.has_next
        end
      end

      def storage_info(path : String) : Storage::InfoResponse
        req = Main.new(
          command_id: next_id,
          storage_info_request: Storage::InfoRequest.new(path)
        )
        Frame.write(@transport, req.encode)
        reply = Main.decode(Frame.read(@transport))
        raise Error.new(reply.command_status) if reply.command_status != CommandStatus::OK
        reply.storage_info_response || raise Error.new(CommandStatus::ERROR_DECODE, "missing InfoResponse")
      end

      def storage_stat(path : String) : Storage::File
        req = Main.new(
          command_id: next_id,
          storage_stat_request: Storage::StatRequest.new(path)
        )
        Frame.write(@transport, req.encode)
        reply = Main.decode(Frame.read(@transport))
        raise Error.new(reply.command_status) if reply.command_status != CommandStatus::OK
        f = reply.storage_stat_response.try(&.file)
        f || raise Error.new(CommandStatus::ERROR_DECODE, "missing StatResponse.file")
      end

      def storage_md5(path : String) : String
        req = Main.new(
          command_id: next_id,
          storage_md5sum_request: Storage::Md5sumRequest.new(path)
        )
        Frame.write(@transport, req.encode)
        reply = Main.decode(Frame.read(@transport))
        raise Error.new(reply.command_status) if reply.command_status != CommandStatus::OK
        reply.storage_md5sum_response.try(&.md5sum) || ""
      end

      # Reads a file; firmware may stream chunks via has_next. Concatenates data.
      def storage_read(path : String) : Bytes
        req = Main.new(
          command_id: next_id,
          storage_read_request: Storage::ReadRequest.new(path)
        )
        Frame.write(@transport, req.encode)
        buf = IO::Memory.new
        loop do
          reply = Main.decode(Frame.read(@transport))
          raise Error.new(reply.command_status) if reply.command_status != CommandStatus::OK
          reply.storage_read_response.try(&.file).try { |f| buf.write(f.data) }
          break unless reply.has_next
        end
        buf.to_slice
      end

      # Writes a file to the device, chunking `data` into frames.
      # All chunks except the last carry has_next=true and share one command_id.
      def storage_write(path : String, data : Bytes, chunk : Int32 = 512) : Nil
        cid = next_id
        offset = 0
        if data.empty?
          req = Main.new(
            command_id: cid,
            storage_write_request: Storage::WriteRequest.new(path, Storage::File.new(data: Bytes.empty))
          )
          Frame.write(@transport, req.encode)
        else
          while offset < data.size
            slice_end = {offset + chunk, data.size}.min
            has_more = slice_end < data.size
            part = data[offset, slice_end - offset]
            req = Main.new(
              command_id: cid,
              has_next: has_more,
              storage_write_request: Storage::WriteRequest.new(path, Storage::File.new(data: part))
            )
            Frame.write(@transport, req.encode)
            offset = slice_end
          end
        end
        reply = Main.decode(Frame.read(@transport))
        raise Error.new(reply.command_status) if reply.command_status != CommandStatus::OK
      end

      def storage_delete(path : String, recursive : Bool = false) : Nil
        req = Main.new(
          command_id: next_id,
          storage_delete_request: Storage::DeleteRequest.new(path, recursive)
        )
        expect_ok(req)
      end

      def storage_mkdir(path : String) : Nil
        req = Main.new(
          command_id: next_id,
          storage_mkdir_request: Storage::MkdirRequest.new(path)
        )
        expect_ok(req)
      end

      def storage_rename(old_path : String, new_path : String) : Nil
        req = Main.new(
          command_id: next_id,
          storage_rename_request: Storage::RenameRequest.new(old_path, new_path)
        )
        expect_ok(req)
      end

      private def expect_ok(req : Main) : Nil
        Frame.write(@transport, req.encode)
        reply = Main.decode(Frame.read(@transport))
        raise Error.new(reply.command_status) if reply.command_status != CommandStatus::OK
      end

      # Starts a screen stream; yields each ScreenFrame until the block
      # raises, the transport errors, or stop_screen_stream is called.
      def screen_stream(& : Gui::ScreenFrame ->) : Nil
        start = Main.new(
          command_id: next_id,
          gui_start_screen_stream_request: Gui::StartScreenStreamRequest.new
        )
        Frame.write(@transport, start.encode)
        # Firmware acks the start with an OK Main, then pushes ScreenFrame Mains.
        loop do
          reply = Main.decode(Frame.read(@transport))
          if frame = reply.gui_screen_frame
            yield frame
          elsif reply.command_status != CommandStatus::OK
            raise Error.new(reply.command_status)
          end
        end
      end

      def screen_stream_stop : Nil
        req = Main.new(
          command_id: next_id,
          gui_stop_screen_stream_request: Gui::StopScreenStreamRequest.new
        )
        Frame.write(@transport, req.encode)
      end

      def gui_send_input(key : Gui::InputKey, type : Gui::InputType) : Nil
        req = Main.new(
          command_id: next_id,
          gui_send_input_event_request: Gui::SendInputEventRequest.new(key, type)
        )
        expect_ok(req)
      end

      def app_start(name : String, args : String = "") : Nil
        req = Main.new(
          command_id: next_id,
          app_start_request: App::StartRequest.new(name, args)
        )
        expect_ok(req)
      end

      def app_exit : Nil
        req = Main.new(command_id: next_id, app_exit_request: App::ExitRequest.new)
        expect_ok(req)
      end

      def app_load_file(path : String) : Nil
        req = Main.new(
          command_id: next_id,
          app_load_file_request: App::LoadFileRequest.new(path)
        )
        expect_ok(req)
      end

      def app_lock_status : Bool
        req = Main.new(
          command_id: next_id,
          app_lock_status_request: App::LockStatusRequest.new
        )
        Frame.write(@transport, req.encode)
        reply = Main.decode(Frame.read(@transport))
        raise Error.new(reply.command_status) if reply.command_status != CommandStatus::OK
        reply.app_lock_status_response.try(&.locked) || false
      end

      def app_button(args : String, index : Int32 = 0) : Nil
        req = Main.new(
          command_id: next_id,
          app_button_press_release_request: App::ButtonPressReleaseRequest.new(args, index)
        )
        expect_ok(req)
      end

      def get_datetime : System::DateTime
        req = Main.new(
          command_id: next_id,
          system_get_datetime_request: System::GetDateTimeRequest.new
        )
        Frame.write(@transport, req.encode)
        reply = Main.decode(Frame.read(@transport))
        raise Error.new(reply.command_status) if reply.command_status != CommandStatus::OK
        reply.system_get_datetime_response.try(&.datetime) ||
          raise Error.new(CommandStatus::ERROR_DECODE, "missing datetime")
      end

      def set_datetime(dt : System::DateTime) : Nil
        req = Main.new(
          command_id: next_id,
          system_set_datetime_request: System::SetDateTimeRequest.new(dt)
        )
        expect_ok(req)
      end

      def play_alert : Nil
        req = Main.new(
          command_id: next_id,
          system_play_alert_request: System::PlayAudiovisualAlertRequest.new
        )
        expect_ok(req)
      end

      # Streams PowerInfoResponse key/value pairs until has_next=false.
      def power_info(& : String, String ->) : Nil
        req = Main.new(
          command_id: next_id,
          system_power_info_request: System::PowerInfoRequest.new
        )
        Frame.write(@transport, req.encode)
        loop do
          reply = Main.decode(Frame.read(@transport))
          raise Error.new(reply.command_status) if reply.command_status != CommandStatus::OK
          if resp = reply.system_power_info_response
            yield resp.key, resp.value
          end
          break unless reply.has_next
        end
      end

      # Fire-and-forget reboot; firmware does not reply.
      def reboot(mode : System::RebootRequest::Mode = System::RebootRequest::Mode::OS) : Nil
        req = Main.new(
          command_id: next_id,
          system_reboot_request: System::RebootRequest.new(mode)
        )
        Frame.write(@transport, req.encode)
      end

      private def next_id : UInt32
        id = @next_id
        @next_id &+= 1_u32
        id
      end
    end
  end
end
