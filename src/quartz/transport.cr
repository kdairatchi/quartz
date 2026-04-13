module Quartz
  abstract class Transport
    abstract def open : Nil
    abstract def close : Nil
    abstract def read(n : Int32) : Bytes
    abstract def write(bytes : Bytes) : Nil
  end
end
