require "./pb"

module Quartz
  module RPC
    enum CommandStatus : UInt32
      OK                                   =  0
      ERROR                                =  1
      ERROR_DECODE                         =  2
      ERROR_NOT_IMPLEMENTED                =  3
      ERROR_BUSY                           =  4
      ERROR_STORAGE_NOT_READY              =  5
      ERROR_STORAGE_EXIST                  =  6
      ERROR_STORAGE_NOT_EXIST              =  7
      ERROR_STORAGE_INVALID_PARAMETER      =  8
      ERROR_STORAGE_DENIED                 =  9
      ERROR_STORAGE_INVALID_NAME           = 10
      ERROR_STORAGE_INTERNAL               = 11
      ERROR_STORAGE_NOT_IMPLEMENTED        = 12
      ERROR_STORAGE_ALREADY_OPEN           = 13
      ERROR_CONTINUOUS_COMMAND_INTERRUPTED = 14
      ERROR_INVALID_PARAMETERS             = 15
      ERROR_APP_CANT_START                 = 16
      ERROR_APP_SYSTEM_LOCKED              = 17
      ERROR_STORAGE_DIR_NOT_EMPTY          = 18
      ERROR_VIRTUAL_DISPLAY_ALREADY_STARTED = 19
      ERROR_VIRTUAL_DISPLAY_NOT_STARTED    = 20
      ERROR_APP_NOT_RUNNING                = 21
      ERROR_APP_CMD_ERROR                  = 22
      ERROR_GPIO_MODE_INCORRECT            = 58
      ERROR_GPIO_UNKNOWN_PIN_MODE          = 59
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

      struct RebootRequest
        enum Mode : UInt32
          OS     = 0
          DFU    = 1
          UPDATE = 2
        end

        property mode : Mode

        def initialize(@mode : Mode = Mode::OS)
        end

        def encode : Bytes
          io = IO::Memory.new
          PB.write_uint32(io, 1, @mode.value)
          io.to_slice.dup
        end
      end

      struct DeviceInfoRequest
        def encode : Bytes
          Bytes.empty
        end
      end

      struct DeviceInfoResponse
        property key : String
        property value : String

        def initialize(@key : String = "", @value : String = "")
        end

        def self.decode(bytes : Bytes) : DeviceInfoResponse
          io = IO::Memory.new(bytes)
          msg = DeviceInfoResponse.new
          while tag = PB.read_tag(io)
            field, wire = tag
            case field
            when 1 then msg.key = String.new(PB.read_bytes(io))
            when 2 then msg.value = String.new(PB.read_bytes(io))
            else        PB.skip(io, wire)
            end
          end
          msg
        end
      end

    end

    module Gui
      enum InputKey : UInt32
        UP    = 0
        DOWN  = 1
        RIGHT = 2
        LEFT  = 3
        OK    = 4
        BACK  = 5
      end

      enum InputType : UInt32
        PRESS   = 0
        RELEASE = 1
        SHORT   = 2
        LONG    = 3
        REPEAT  = 4
      end

      struct StartScreenStreamRequest
        def encode : Bytes
          Bytes.empty
        end
      end

      struct StopScreenStreamRequest
        def encode : Bytes
          Bytes.empty
        end
      end

      struct ScreenFrame
        property data : Bytes
        property orientation : UInt32

        def initialize(@data : Bytes = Bytes.empty, @orientation : UInt32 = 0_u32)
        end

        def self.decode(bytes : Bytes) : ScreenFrame
          io = IO::Memory.new(bytes)
          msg = ScreenFrame.new
          while tag = PB.read_tag(io)
            field, wire = tag
            case field
            when 1 then msg.data = PB.read_bytes(io)
            when 2 then msg.orientation = Varint.read(io).to_u32
            else        PB.skip(io, wire)
            end
          end
          msg
        end
      end

      struct SendInputEventRequest
        property key : InputKey
        property type : InputType

        def initialize(@key : InputKey = InputKey::OK, @type : InputType = InputType::SHORT)
        end

        def encode : Bytes
          io = IO::Memory.new
          PB.write_uint32(io, 1, @key.value) if @key.value != 0
          PB.write_uint32(io, 2, @type.value) if @type.value != 0
          io.to_slice.dup
        end
      end
    end

    module Storage
      enum FileType : UInt32
        FILE = 0
        DIR  = 1
      end

      struct File
        property type : FileType
        property name : String
        property size : UInt32
        property data : Bytes

        def initialize(@type : FileType = FileType::FILE, @name : String = "", @size : UInt32 = 0_u32, @data : Bytes = Bytes.empty)
        end

        def self.decode(bytes : Bytes) : File
          io = IO::Memory.new(bytes)
          msg = File.new
          while tag = PB.read_tag(io)
            field, wire = tag
            case field
            when 1 then msg.type = FileType.new(Varint.read(io).to_u32)
            when 2 then msg.name = String.new(PB.read_bytes(io))
            when 3 then msg.size = Varint.read(io).to_u32
            when 4 then msg.data = PB.read_bytes(io)
            else        PB.skip(io, wire)
            end
          end
          msg
        end
      end

      struct ListRequest
        property path : String
        def initialize(@path : String = "/")
        end

        def encode : Bytes
          io = IO::Memory.new
          PB.write_bytes(io, 1, @path.to_slice) unless @path.empty?
          io.to_slice.dup
        end
      end

      struct InfoRequest
        property path : String
        def initialize(@path : String = "/ext")
        end

        def encode : Bytes
          io = IO::Memory.new
          PB.write_bytes(io, 1, @path.to_slice) unless @path.empty?
          io.to_slice.dup
        end
      end

      struct InfoResponse
        property total_space : UInt64 = 0_u64
        property free_space : UInt64 = 0_u64

        def self.decode(bytes : Bytes) : InfoResponse
          io = IO::Memory.new(bytes)
          msg = InfoResponse.new
          while tag = PB.read_tag(io)
            field, wire = tag
            case field
            when 1 then msg.total_space = Varint.read(io)
            when 2 then msg.free_space = Varint.read(io)
            else        PB.skip(io, wire)
            end
          end
          msg
        end
      end

      struct StatRequest
        property path : String
        def initialize(@path : String = "")
        end

        def encode : Bytes
          io = IO::Memory.new
          PB.write_bytes(io, 1, @path.to_slice) unless @path.empty?
          io.to_slice.dup
        end
      end

      struct StatResponse
        property file : File?

        def self.decode(bytes : Bytes) : StatResponse
          io = IO::Memory.new(bytes)
          msg = StatResponse.new
          while tag = PB.read_tag(io)
            field, wire = tag
            case field
            when 1 then msg.file = File.decode(PB.read_bytes(io))
            else        PB.skip(io, wire)
            end
          end
          msg
        end
      end

      struct ReadRequest
        property path : String
        def initialize(@path : String = "")
        end

        def encode : Bytes
          io = IO::Memory.new
          PB.write_bytes(io, 1, @path.to_slice) unless @path.empty?
          io.to_slice.dup
        end
      end

      struct ReadResponse
        property file : File?

        def self.decode(bytes : Bytes) : ReadResponse
          io = IO::Memory.new(bytes)
          msg = ReadResponse.new
          while tag = PB.read_tag(io)
            field, wire = tag
            case field
            when 1 then msg.file = File.decode(PB.read_bytes(io))
            else        PB.skip(io, wire)
            end
          end
          msg
        end
      end

      struct WriteRequest
        property path : String
        property file : File

        def initialize(@path : String = "", @file : File = File.new)
        end

        def encode : Bytes
          io = IO::Memory.new
          PB.write_bytes(io, 1, @path.to_slice) unless @path.empty?
          # Encode File inline as a message (type/name/size/data).
          file_io = IO::Memory.new
          PB.write_uint32(file_io, 1, @file.type.value) if @file.type.value != 0
          PB.write_bytes(file_io, 2, @file.name.to_slice) unless @file.name.empty?
          PB.write_uint32(file_io, 3, @file.size) if @file.size != 0
          PB.write_bytes(file_io, 4, @file.data) unless @file.data.empty?
          PB.write_message(io, 2, file_io.to_slice.dup)
          io.to_slice.dup
        end
      end

      struct DeleteRequest
        property path : String
        property recursive : Bool

        def initialize(@path : String = "", @recursive : Bool = false)
        end

        def encode : Bytes
          io = IO::Memory.new
          PB.write_bytes(io, 1, @path.to_slice) unless @path.empty?
          PB.write_bool(io, 2, @recursive)
          io.to_slice.dup
        end
      end

      struct MkdirRequest
        property path : String
        def initialize(@path : String = "")
        end

        def encode : Bytes
          io = IO::Memory.new
          PB.write_bytes(io, 1, @path.to_slice) unless @path.empty?
          io.to_slice.dup
        end
      end

      struct RenameRequest
        property old_path : String
        property new_path : String

        def initialize(@old_path : String = "", @new_path : String = "")
        end

        def encode : Bytes
          io = IO::Memory.new
          PB.write_bytes(io, 1, @old_path.to_slice) unless @old_path.empty?
          PB.write_bytes(io, 2, @new_path.to_slice) unless @new_path.empty?
          io.to_slice.dup
        end
      end

      struct Md5sumRequest
        property path : String
        def initialize(@path : String = "")
        end

        def encode : Bytes
          io = IO::Memory.new
          PB.write_bytes(io, 1, @path.to_slice) unless @path.empty?
          io.to_slice.dup
        end
      end

      struct Md5sumResponse
        property md5sum : String = ""

        def self.decode(bytes : Bytes) : Md5sumResponse
          io = IO::Memory.new(bytes)
          msg = Md5sumResponse.new
          while tag = PB.read_tag(io)
            field, wire = tag
            case field
            when 1 then msg.md5sum = String.new(PB.read_bytes(io))
            else        PB.skip(io, wire)
            end
          end
          msg
        end
      end

      struct ListResponse
        property files : Array(File) = [] of File

        def self.decode(bytes : Bytes) : ListResponse
          io = IO::Memory.new(bytes)
          msg = ListResponse.new
          while tag = PB.read_tag(io)
            field, wire = tag
            case field
            when 1 then msg.files << File.decode(PB.read_bytes(io))
            else        PB.skip(io, wire)
            end
          end
          msg
        end
      end
    end

    module System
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

    module App
      struct StartRequest
        property name : String
        property args : String

        def initialize(@name : String, @args : String = "")
        end

        def encode : Bytes
          io = IO::Memory.new
          PB.write_string(io, 1, @name) unless @name.empty?
          PB.write_string(io, 2, @args) unless @args.empty?
          io.to_slice.dup
        end
      end

      struct ExitRequest
        def encode : Bytes; Bytes.empty; end
      end

      struct LoadFileRequest
        property path : String

        def initialize(@path : String)
        end

        def encode : Bytes
          io = IO::Memory.new
          PB.write_string(io, 1, @path) unless @path.empty?
          io.to_slice.dup
        end
      end

      struct LockStatusRequest
        def encode : Bytes; Bytes.empty; end
      end

      struct LockStatusResponse
        property locked : Bool

        def initialize(@locked : Bool = false)
        end

        def self.decode(bytes : Bytes) : LockStatusResponse
          io = IO::Memory.new(bytes)
          msg = LockStatusResponse.new
          while tag = PB.read_tag(io)
            field, wire = tag
            case field
            when 1 then msg.locked = Varint.read(io) != 0
            else        PB.skip(io, wire)
            end
          end
          msg
        end
      end

      struct ButtonPressReleaseRequest
        property args : String
        property index : Int32

        def initialize(@args : String = "", @index : Int32 = 0)
        end

        def encode : Bytes
          io = IO::Memory.new
          PB.write_string(io, 1, @args) unless @args.empty?
          PB.write_uint32(io, 2, @index.to_u32) unless @index == 0
          io.to_slice.dup
        end
      end
    end

    module System
      struct DateTime
        property hour : UInt32
        property minute : UInt32
        property second : UInt32
        property day : UInt32
        property month : UInt32
        property year : UInt32
        property weekday : UInt32

        def initialize(@hour = 0_u32, @minute = 0_u32, @second = 0_u32,
                       @day = 1_u32, @month = 1_u32, @year = 2000_u32,
                       @weekday = 1_u32)
        end

        def encode : Bytes
          io = IO::Memory.new
          PB.write_uint32(io, 1, @hour)
          PB.write_uint32(io, 2, @minute)
          PB.write_uint32(io, 3, @second)
          PB.write_uint32(io, 4, @day)
          PB.write_uint32(io, 5, @month)
          PB.write_uint32(io, 6, @year)
          PB.write_uint32(io, 7, @weekday)
          io.to_slice.dup
        end

        def self.decode(bytes : Bytes) : DateTime
          io = IO::Memory.new(bytes)
          msg = DateTime.new
          while tag = PB.read_tag(io)
            field, wire = tag
            case field
            when 1 then msg.hour    = Varint.read(io).to_u32
            when 2 then msg.minute  = Varint.read(io).to_u32
            when 3 then msg.second  = Varint.read(io).to_u32
            when 4 then msg.day     = Varint.read(io).to_u32
            when 5 then msg.month   = Varint.read(io).to_u32
            when 6 then msg.year    = Varint.read(io).to_u32
            when 7 then msg.weekday = Varint.read(io).to_u32
            else        PB.skip(io, wire)
            end
          end
          msg
        end
      end

      struct GetDateTimeRequest
        def encode : Bytes; Bytes.empty; end
      end

      struct GetDateTimeResponse
        property datetime : DateTime

        def initialize(@datetime : DateTime = DateTime.new)
        end

        def self.decode(bytes : Bytes) : GetDateTimeResponse
          io = IO::Memory.new(bytes)
          msg = GetDateTimeResponse.new
          while tag = PB.read_tag(io)
            field, wire = tag
            case field
            when 1 then msg.datetime = DateTime.decode(PB.read_bytes(io))
            else        PB.skip(io, wire)
            end
          end
          msg
        end
      end

      struct SetDateTimeRequest
        property datetime : DateTime

        def initialize(@datetime : DateTime)
        end

        def encode : Bytes
          io = IO::Memory.new
          PB.write_message(io, 1, @datetime.encode)
          io.to_slice.dup
        end
      end

      struct PlayAudiovisualAlertRequest
        def encode : Bytes; Bytes.empty; end
      end

      struct PowerInfoRequest
        def encode : Bytes; Bytes.empty; end
      end

      struct PowerInfoResponse
        property key : String
        property value : String

        def initialize(@key : String = "", @value : String = "")
        end

        def self.decode(bytes : Bytes) : PowerInfoResponse
          io = IO::Memory.new(bytes)
          msg = PowerInfoResponse.new
          while tag = PB.read_tag(io)
            field, wire = tag
            case field
            when 1 then msg.key   = String.new(PB.read_bytes(io))
            when 2 then msg.value = String.new(PB.read_bytes(io))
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
      FIELD_SYSTEM_PING_REQUEST         = 5
      FIELD_SYSTEM_PING_RESPONSE        = 6
      FIELD_SYSTEM_REBOOT_REQUEST       = 31
      FIELD_SYSTEM_DEVICE_INFO_REQUEST  = 32
      FIELD_SYSTEM_DEVICE_INFO_RESPONSE = 33
      FIELD_GUI_START_SCREEN_STREAM_REQUEST = 20
      FIELD_GUI_STOP_SCREEN_STREAM_REQUEST  = 21
      FIELD_GUI_SCREEN_FRAME                = 22
      FIELD_GUI_SEND_INPUT_EVENT_REQUEST = 23
      FIELD_STORAGE_LIST_REQUEST        = 7
      FIELD_STORAGE_LIST_RESPONSE       = 8
      FIELD_STORAGE_READ_REQUEST        = 9
      FIELD_STORAGE_READ_RESPONSE       = 10
      FIELD_STORAGE_WRITE_REQUEST       = 11
      FIELD_STORAGE_DELETE_REQUEST      = 12
      FIELD_STORAGE_MKDIR_REQUEST       = 13
      FIELD_STORAGE_RENAME_REQUEST      = 30
      FIELD_STORAGE_MD5SUM_REQUEST      = 14
      FIELD_STORAGE_MD5SUM_RESPONSE     = 15
      FIELD_STORAGE_STAT_REQUEST        = 24
      FIELD_STORAGE_STAT_RESPONSE       = 25
      FIELD_STORAGE_INFO_REQUEST        = 28
      FIELD_STORAGE_INFO_RESPONSE       = 29
      FIELD_APP_START_REQUEST              = 16
      FIELD_APP_LOCK_STATUS_REQUEST        = 17
      FIELD_APP_LOCK_STATUS_RESPONSE       = 18
      FIELD_APP_EXIT_REQUEST               = 47
      FIELD_APP_LOAD_FILE_REQUEST          = 48
      FIELD_APP_BUTTON_PRESS_RELEASE_REQUEST = 75
      FIELD_SYSTEM_GET_DATETIME_REQUEST    = 35
      FIELD_SYSTEM_GET_DATETIME_RESPONSE   = 36
      FIELD_SYSTEM_SET_DATETIME_REQUEST    = 37
      FIELD_SYSTEM_PLAY_ALERT_REQUEST      = 38
      FIELD_SYSTEM_POWER_INFO_REQUEST      = 44
      FIELD_SYSTEM_POWER_INFO_RESPONSE     = 45

      property command_id : UInt32
      property command_status : CommandStatus
      property has_next : Bool
      property system_ping_request : System::PingRequest?
      property system_ping_response : System::PingResponse?
      property system_reboot_request : System::RebootRequest?
      property system_device_info_request : System::DeviceInfoRequest?
      property system_device_info_response : System::DeviceInfoResponse?
      property gui_send_input_event_request : Gui::SendInputEventRequest?
      property gui_start_screen_stream_request : Gui::StartScreenStreamRequest?
      property gui_stop_screen_stream_request : Gui::StopScreenStreamRequest?
      property gui_screen_frame : Gui::ScreenFrame?
      property storage_list_request : Storage::ListRequest?
      property storage_list_response : Storage::ListResponse?
      property storage_info_request : Storage::InfoRequest?
      property storage_info_response : Storage::InfoResponse?
      property storage_stat_request : Storage::StatRequest?
      property storage_stat_response : Storage::StatResponse?
      property storage_md5sum_request : Storage::Md5sumRequest?
      property storage_md5sum_response : Storage::Md5sumResponse?
      property storage_read_request : Storage::ReadRequest?
      property storage_read_response : Storage::ReadResponse?
      property storage_write_request : Storage::WriteRequest?
      property storage_delete_request : Storage::DeleteRequest?
      property storage_mkdir_request : Storage::MkdirRequest?
      property storage_rename_request : Storage::RenameRequest?
      property app_start_request : App::StartRequest?
      property app_exit_request : App::ExitRequest?
      property app_load_file_request : App::LoadFileRequest?
      property app_lock_status_request : App::LockStatusRequest?
      property app_lock_status_response : App::LockStatusResponse?
      property app_button_press_release_request : App::ButtonPressReleaseRequest?
      property system_get_datetime_request : System::GetDateTimeRequest?
      property system_get_datetime_response : System::GetDateTimeResponse?
      property system_set_datetime_request : System::SetDateTimeRequest?
      property system_play_alert_request : System::PlayAudiovisualAlertRequest?
      property system_power_info_request : System::PowerInfoRequest?
      property system_power_info_response : System::PowerInfoResponse?

      def initialize(
        @command_id : UInt32 = 0_u32,
        @command_status : CommandStatus = CommandStatus::OK,
        @has_next : Bool = false,
        @system_ping_request : System::PingRequest? = nil,
        @system_ping_response : System::PingResponse? = nil,
        @system_reboot_request : System::RebootRequest? = nil,
        @system_device_info_request : System::DeviceInfoRequest? = nil,
        @system_device_info_response : System::DeviceInfoResponse? = nil,
        @gui_send_input_event_request : Gui::SendInputEventRequest? = nil,
        @gui_start_screen_stream_request : Gui::StartScreenStreamRequest? = nil,
        @gui_stop_screen_stream_request : Gui::StopScreenStreamRequest? = nil,
        @gui_screen_frame : Gui::ScreenFrame? = nil,
        @storage_list_request : Storage::ListRequest? = nil,
        @storage_list_response : Storage::ListResponse? = nil,
        @storage_info_request : Storage::InfoRequest? = nil,
        @storage_info_response : Storage::InfoResponse? = nil,
        @storage_stat_request : Storage::StatRequest? = nil,
        @storage_stat_response : Storage::StatResponse? = nil,
        @storage_md5sum_request : Storage::Md5sumRequest? = nil,
        @storage_md5sum_response : Storage::Md5sumResponse? = nil,
        @storage_read_request : Storage::ReadRequest? = nil,
        @storage_read_response : Storage::ReadResponse? = nil,
        @storage_write_request : Storage::WriteRequest? = nil,
        @storage_delete_request : Storage::DeleteRequest? = nil,
        @storage_mkdir_request : Storage::MkdirRequest? = nil,
        @storage_rename_request : Storage::RenameRequest? = nil,
        @app_start_request : App::StartRequest? = nil,
        @app_exit_request : App::ExitRequest? = nil,
        @app_load_file_request : App::LoadFileRequest? = nil,
        @app_lock_status_request : App::LockStatusRequest? = nil,
        @app_lock_status_response : App::LockStatusResponse? = nil,
        @app_button_press_release_request : App::ButtonPressReleaseRequest? = nil,
        @system_get_datetime_request : System::GetDateTimeRequest? = nil,
        @system_get_datetime_response : System::GetDateTimeResponse? = nil,
        @system_set_datetime_request : System::SetDateTimeRequest? = nil,
        @system_play_alert_request : System::PlayAudiovisualAlertRequest? = nil,
        @system_power_info_request : System::PowerInfoRequest? = nil,
        @system_power_info_response : System::PowerInfoResponse? = nil,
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
        if r = @system_reboot_request
          PB.write_message(io, FIELD_SYSTEM_REBOOT_REQUEST, r.encode)
        end
        if r = @system_device_info_request
          PB.write_message(io, FIELD_SYSTEM_DEVICE_INFO_REQUEST, r.encode)
        end
        if r = @gui_send_input_event_request
          PB.write_message(io, FIELD_GUI_SEND_INPUT_EVENT_REQUEST, r.encode)
        end
        if r = @gui_start_screen_stream_request
          PB.write_message(io, FIELD_GUI_START_SCREEN_STREAM_REQUEST, r.encode)
        end
        if r = @gui_stop_screen_stream_request
          PB.write_message(io, FIELD_GUI_STOP_SCREEN_STREAM_REQUEST, r.encode)
        end
        if r = @storage_list_request
          PB.write_message(io, FIELD_STORAGE_LIST_REQUEST, r.encode)
        end
        if r = @storage_info_request
          PB.write_message(io, FIELD_STORAGE_INFO_REQUEST, r.encode)
        end
        if r = @storage_stat_request
          PB.write_message(io, FIELD_STORAGE_STAT_REQUEST, r.encode)
        end
        if r = @storage_md5sum_request
          PB.write_message(io, FIELD_STORAGE_MD5SUM_REQUEST, r.encode)
        end
        if r = @storage_read_request
          PB.write_message(io, FIELD_STORAGE_READ_REQUEST, r.encode)
        end
        if r = @storage_write_request
          PB.write_message(io, FIELD_STORAGE_WRITE_REQUEST, r.encode)
        end
        if r = @storage_delete_request
          PB.write_message(io, FIELD_STORAGE_DELETE_REQUEST, r.encode)
        end
        if r = @storage_mkdir_request
          PB.write_message(io, FIELD_STORAGE_MKDIR_REQUEST, r.encode)
        end
        if r = @storage_rename_request
          PB.write_message(io, FIELD_STORAGE_RENAME_REQUEST, r.encode)
        end
        if r = @app_start_request
          PB.write_message(io, FIELD_APP_START_REQUEST, r.encode)
        end
        if r = @app_exit_request
          PB.write_message(io, FIELD_APP_EXIT_REQUEST, r.encode)
        end
        if r = @app_load_file_request
          PB.write_message(io, FIELD_APP_LOAD_FILE_REQUEST, r.encode)
        end
        if r = @app_lock_status_request
          PB.write_message(io, FIELD_APP_LOCK_STATUS_REQUEST, r.encode)
        end
        if r = @app_button_press_release_request
          PB.write_message(io, FIELD_APP_BUTTON_PRESS_RELEASE_REQUEST, r.encode)
        end
        if r = @system_get_datetime_request
          PB.write_message(io, FIELD_SYSTEM_GET_DATETIME_REQUEST, r.encode)
        end
        if r = @system_set_datetime_request
          PB.write_message(io, FIELD_SYSTEM_SET_DATETIME_REQUEST, r.encode)
        end
        if r = @system_play_alert_request
          PB.write_message(io, FIELD_SYSTEM_PLAY_ALERT_REQUEST, r.encode)
        end
        if r = @system_power_info_request
          PB.write_message(io, FIELD_SYSTEM_POWER_INFO_REQUEST, r.encode)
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
          when FIELD_SYSTEM_DEVICE_INFO_RESPONSE
            msg.system_device_info_response = System::DeviceInfoResponse.decode(PB.read_bytes(io))
          when FIELD_GUI_SCREEN_FRAME
            msg.gui_screen_frame = Gui::ScreenFrame.decode(PB.read_bytes(io))
          when FIELD_STORAGE_LIST_RESPONSE
            msg.storage_list_response = Storage::ListResponse.decode(PB.read_bytes(io))
          when FIELD_STORAGE_INFO_RESPONSE
            msg.storage_info_response = Storage::InfoResponse.decode(PB.read_bytes(io))
          when FIELD_STORAGE_STAT_RESPONSE
            msg.storage_stat_response = Storage::StatResponse.decode(PB.read_bytes(io))
          when FIELD_STORAGE_MD5SUM_RESPONSE
            msg.storage_md5sum_response = Storage::Md5sumResponse.decode(PB.read_bytes(io))
          when FIELD_STORAGE_READ_RESPONSE
            msg.storage_read_response = Storage::ReadResponse.decode(PB.read_bytes(io))
          when FIELD_APP_LOCK_STATUS_RESPONSE
            msg.app_lock_status_response = App::LockStatusResponse.decode(PB.read_bytes(io))
          when FIELD_SYSTEM_GET_DATETIME_RESPONSE
            msg.system_get_datetime_response = System::GetDateTimeResponse.decode(PB.read_bytes(io))
          when FIELD_SYSTEM_POWER_INFO_RESPONSE
            msg.system_power_info_response = System::PowerInfoResponse.decode(PB.read_bytes(io))
          else
            PB.skip(io, wire)
          end
        end
        msg
      end
    end
  end
end
