require "../transport"

module Quartz
  class Sim < Transport
    getter buffer : IO::Memory

    def initialize
      @buffer = IO::Memory.new
      @open = false
    end

    def open : Nil
      @open = true
    end

    def close : Nil
      @open = false
    end

    def read(n : Int32) : Bytes
      raise IO::Error.new("sim: not open") unless @open
      buf = Bytes.new(n)
      read = @buffer.read(buf)
      read == n ? buf : buf[0, read]
    end

    def write(bytes : Bytes) : Nil
      raise IO::Error.new("sim: not open") unless @open
      pos = @buffer.pos
      @buffer.seek(0, IO::Seek::End)
      @buffer.write(bytes)
      @buffer.pos = pos
    end
  end
end
