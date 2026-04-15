module Quartz
  module Build
    # Serializes a FAP manifest header matching the firmware's
    # `FlipperApplicationManifestV1` struct byte-for-byte.
    #
    # Reference: flipperzero-firmware/lib/flipper_application/application_manifest.h
    #
    #   #define FAP_MANIFEST_MAGIC               0x52474448
    #   #define FAP_MANIFEST_SUPPORTED_VERSION   1
    #   #define FAP_MANIFEST_MAX_APP_NAME_LENGTH 32
    #   #define FAP_MANIFEST_MAX_ICON_SIZE       32
    #
    # Packed layout (little-endian, `#pragma pack(push, 1)`):
    #   u32 manifest_magic          (4)
    #   u32 manifest_version        (4)
    #   u16 api_minor               (2)
    #   u16 api_major               (2)
    #   u16 hardware_target_id      (2)
    #   u16 stack_size              (2)
    #   u32 app_version             (4)
    #   char name[32]               (32)
    #   char has_icon               (1)
    #   char icon[32]               (32)
    #                              = 85 bytes
    struct FapManifest
      MAGIC              = 0x52474448_u32
      VERSION            = 1_u32
      MAX_NAME_LENGTH    = 32
      MAX_ICON_SIZE      = 32
      SERIALIZED_SIZE    = 85

      getter name : String
      getter api_major : UInt16
      getter api_minor : UInt16
      getter hardware_target : UInt16
      getter stack_size : UInt16
      getter app_version : UInt32
      getter icon : Bytes?

      def initialize(@name : String,
                     @api_major : UInt16,
                     @api_minor : UInt16,
                     @hardware_target : UInt16,
                     @stack_size : UInt16 = 2048_u16,
                     @app_version : UInt32 = 0x00010000_u32,
                     @icon : Bytes? = nil)
        if icon = @icon
          raise Quartz::Build::Error.new("icon too big: #{icon.size} > #{MAX_ICON_SIZE}") if icon.size > MAX_ICON_SIZE
        end
      end

      # Serialize to the exact 85-byte blob the firmware loader expects.
      def to_bytes : Bytes
        io = IO::Memory.new(SERIALIZED_SIZE)
        io.write_bytes(MAGIC, IO::ByteFormat::LittleEndian)
        io.write_bytes(VERSION, IO::ByteFormat::LittleEndian)
        io.write_bytes(@api_minor, IO::ByteFormat::LittleEndian)
        io.write_bytes(@api_major, IO::ByteFormat::LittleEndian)
        io.write_bytes(@hardware_target, IO::ByteFormat::LittleEndian)
        io.write_bytes(@stack_size, IO::ByteFormat::LittleEndian)
        io.write_bytes(@app_version, IO::ByteFormat::LittleEndian)
        io.write(fixed_string(@name, MAX_NAME_LENGTH))
        if icon = @icon
          io.write_byte(1_u8)
          io.write(icon)
          pad = MAX_ICON_SIZE - icon.size
          (0...pad).each { io.write_byte(0_u8) }
        else
          io.write_byte(0_u8)
          (0...MAX_ICON_SIZE).each { io.write_byte(0_u8) }
        end
        io.to_slice
      end

      # Null-terminated char array: truncate to `max-1` so there's always a
      # terminator even for over-long names.
      private def fixed_string(s : String, max : Int32) : Bytes
        bytes = s.to_slice
        buf = Bytes.new(max, 0_u8)
        len = bytes.size > max - 1 ? max - 1 : bytes.size
        bytes[0, len].copy_to(buf[0, len])
        buf
      end
    end
  end
end
