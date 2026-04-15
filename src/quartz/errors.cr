module Quartz
  class Error < Exception
  end

  # NOTE: `Transport` is defined as `abstract class Transport` in transport.cr.
  # We reopen it here as a class (not module) so nested error types live under
  # the same namespace consistently.
  abstract class Transport
    class Error < Quartz::Error
    end

    class Timeout < Error
    end
  end

  # NOTE: Quartz::RPC::Error is defined in src/quartz/rpc/client.cr as
  # `class Error < Exception` with a CommandStatus field. We don't redeclare
  # it here to avoid a superclass mismatch. StatusError is a distinct Int32
  # variant for non-Flipper status codes.
  module RPC
    class StatusError < Exception
      getter status : Int32

      def initialize(@status : Int32, message : String = "RPC status error")
        super("#{message} (status=#{@status})")
      end
    end
  end

  module SDK
    class Error < Quartz::Error
    end

    class DownloadFailed < Error
    end
  end

  module FAM
    class ParseError < Quartz::Error
      getter line : Int32
      getter column : Int32

      def initialize(message : String, @line : Int32, @column : Int32)
        super("#{message} (line #{@line}, column #{@column})")
      end
    end
  end

  module Build
    class Error < Quartz::Error
    end

    class UfbtMissing < Error
      def initialize
        super("ufbt not found on PATH. Install with: pipx install ufbt  (or: pip install --user ufbt)")
      end
    end

    class CompileFailed < Error
      getter stderr : String

      def initialize(@stderr : String)
        super("fap compilation failed:\n#{@stderr}")
      end
    end

    class ToolchainMissing < Error
      def initialize
        super("arm-none-eabi-gcc not found. Install a toolchain via ufbt (runs `ufbt update` once) or put `arm-none-eabi-gcc` on PATH.")
      end
    end

    class NativeNotImplemented < Error
      def initialize
        super("native compile path is not wired yet — see docs/BUILD_NATIVE.md. Drop --native to use ufbt.")
      end
    end
  end
end
