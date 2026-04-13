require "../transport"

module Quartz
  class BLE < Transport
    def open : Nil
      raise NotImplementedError.new("BLE transport is not implemented yet")
    end

    def close : Nil
      raise NotImplementedError.new("BLE transport is not implemented yet")
    end

    def read(n : Int32) : Bytes
      raise NotImplementedError.new("BLE transport is not implemented yet")
    end

    def write(bytes : Bytes) : Nil
      raise NotImplementedError.new("BLE transport is not implemented yet")
    end
  end
end
