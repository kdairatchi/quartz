require "c/termios"
require "../transport"

# Fallback constants for lib_c builds that ship an incomplete termios binding.
# Values are Linux asm-generic/termbits.h canonical integers.
lib LibC
  {% unless LibC.has_constant?(:VMIN) %}
    VMIN = 6
  {% end %}
  {% unless LibC.has_constant?(:VTIME) %}
    VTIME = 5
  {% end %}
  {% unless LibC.has_constant?(:B115200) %}
    B115200 = 0o010002
  {% end %}
  {% unless LibC.has_method?(:cfsetispeed) %}
    fun cfsetispeed(termios_p : Termios*, speed : SpeedT) : Int
    fun cfsetospeed(termios_p : Termios*, speed : SpeedT) : Int
  {% end %}
end

module Quartz
  class Serial < Transport
    DEFAULT_PATH = "/dev/ttyACM0"
    DEFAULT_BAUD = LibC::SpeedT.new(LibC::B115200)

    getter path : String
    @io : File?

    def initialize(@path : String = DEFAULT_PATH, @baud : LibC::SpeedT = DEFAULT_BAUD)
    end

    def open : Nil
      io = File.open(@path, "r+")
      configure_raw(io.fd)
      @io = io
    end

    def close : Nil
      @io.try(&.close)
      @io = nil
    end

    def read(n : Int32) : Bytes
      io = @io || raise IO::Error.new("serial: not open")
      buf = Bytes.new(n)
      total = 0
      while total < n
        r = io.read(buf[total, n - total])
        break if r == 0
        total += r
      end
      total == n ? buf : buf[0, total]
    end

    def write(bytes : Bytes) : Nil
      io = @io || raise IO::Error.new("serial: not open")
      io.write(bytes)
      io.flush
    end

    private def configure_raw(fd : Int32) : Nil
      t = uninitialized LibC::Termios
      if LibC.tcgetattr(fd, pointerof(t)) != 0
        raise IO::Error.from_errno("tcgetattr")
      end

      # cfmakeraw equivalent — disable ICANON, ECHO, ICRNL, OPOST, etc.
      t.c_iflag &= ~(LibC::IGNBRK | LibC::BRKINT | LibC::PARMRK |
                     LibC::ISTRIP | LibC::INLCR | LibC::IGNCR |
                     LibC::ICRNL | LibC::IXON)
      t.c_oflag &= ~LibC::OPOST
      t.c_lflag &= ~(LibC::ECHO | LibC::ECHONL | LibC::ICANON |
                     LibC::ISIG | LibC::IEXTEN)
      t.c_cflag &= ~(LibC::CSIZE | LibC::PARENB | LibC::CSTOPB)
      t.c_cflag |= LibC::CS8 | LibC::CREAD | LibC::CLOCAL

      # blocking read of at least 1 byte, no inter-byte timer
      t.c_cc[LibC::VMIN] = 1_u8
      t.c_cc[LibC::VTIME] = 0_u8

      if LibC.cfsetispeed(pointerof(t), @baud) != 0
        raise IO::Error.from_errno("cfsetispeed")
      end
      if LibC.cfsetospeed(pointerof(t), @baud) != 0
        raise IO::Error.from_errno("cfsetospeed")
      end

      if LibC.tcsetattr(fd, LibC::TCSANOW, pointerof(t)) != 0
        raise IO::Error.from_errno("tcsetattr")
      end
    end
  end
end
