require "./errors"

# Adds actionable message constructors to existing error classes without
# altering the hierarchy defined in errors.cr. Wave 3a may freely extend.
module Quartz
  abstract class Transport
    class Timeout < Error
      getter port : String?
      getter elapsed : Time::Span?

      def self.on(port : String, elapsed : Time::Span, message : String = "transport timeout") : Timeout
        err = new("#{message} (port=#{port}, elapsed=#{elapsed.total_milliseconds.round}ms)")
        err.port = port
        err.elapsed = elapsed
        err
      end

      protected setter port : String?
      protected setter elapsed : Time::Span?
    end
  end

  # RPC::Error is defined in src/quartz/rpc/client.cr as `class Error < Exception`
  # with a CommandStatus-bearing constructor. Re-opening it with a different
  # superclass causes a mismatch; the command_id extension is deferred until
  # the RPC error design settles.
end
