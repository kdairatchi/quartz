require "../transport"

module Quartz
  class Serial < Transport
    DEFAULT_PATH = "/dev/ttyACM0"

    getter path : String
    @io : File?

    def initialize(@path : String = DEFAULT_PATH)
    end

    def open : Nil
      @io = File.open(@path, "r+")
    end

    def close : Nil
      @io.try(&.close)
      @io = nil
    end

    def read(n : Int32) : Bytes
      io = @io || raise IO::Error.new("serial: not open")
      buf = Bytes.new(n)
      read = io.read(buf)
      read == n ? buf : buf[0, read]
    end

    def write(bytes : Bytes) : Nil
      io = @io || raise IO::Error.new("serial: not open")
      io.write(bytes)
      io.flush
    end
  end
end
