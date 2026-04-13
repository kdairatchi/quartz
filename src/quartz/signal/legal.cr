module Quartz
  module Signal
    # Raised when a replay is attempted without the required legal consent.
    class LegalError < Exception
    end

    # Legal gate for outbound signal replay (sub_ghz transmit, NFC emulate,
    # IR blast, RFID clone, iButton write).
    #
    # Capturing signals is passive and generally permissible. Retransmitting
    # them can cross into unauthorized access, wire fraud, or RF regulation
    # violations depending on jurisdiction and target. This module forces the
    # operator to acknowledge ownership/authorization before any replay path
    # can execute.
    #
    # Two gates must both pass:
    #   1. ENV["QUARTZ_REPLAY_ACK"] == "I_OWN_THIS_SIGNAL"
    #   2. A per-signal confirmation callback returns true for the capture
    #
    # Without both, `replay_allowed?` returns false and `replay!` raises.
    module Legal
      ACK_ENV_VAR = "QUARTZ_REPLAY_ACK"
      ACK_TOKEN   = "I_OWN_THIS_SIGNAL"

      KINDS = %i[sub_ghz nfc infrared rfid ibutton]

      # Per-signal confirmation callback.
      # Receives (kind, opts) and returns true to permit this one replay.
      alias Confirm = Proc(Symbol, Hash(String, String), Bool)

      @@confirm : Confirm? = nil

      def self.on_confirm(&block : Symbol, Hash(String, String) -> Bool)
        @@confirm = block
      end

      def self.clear_confirm
        @@confirm = nil
      end

      def self.ack_present? : Bool
        ENV[ACK_ENV_VAR]? == ACK_TOKEN
      end

      def self.replay_allowed?(kind : Symbol, opts : Hash(String, String) = {} of String => String) : Bool
        return false unless KINDS.includes?(kind)
        return false unless ack_present?
        cb = @@confirm
        return false if cb.nil?
        cb.call(kind, opts)
      end

      # Raises LegalError with a clear message if not permitted, otherwise
      # returns true. Call this at the top of every transmit/emulate/write
      # code path.
      def self.replay!(kind : Symbol, opts : Hash(String, String) = {} of String => String) : Bool
        unless KINDS.includes?(kind)
          raise LegalError.new("Quartz::Signal::Legal: unknown replay kind #{kind.inspect}")
        end
        unless ack_present?
          raise LegalError.new(
            "Quartz::Signal::Legal: replay of #{kind} refused. " \
            "Set ENV #{ACK_ENV_VAR}=#{ACK_TOKEN} to acknowledge you own or are " \
            "authorized to transmit this signal. Replaying signals you do not " \
            "own may violate local RF regulations and computer access laws."
          )
        end
        cb = @@confirm
        if cb.nil?
          raise LegalError.new(
            "Quartz::Signal::Legal: no per-signal confirmation callback registered. " \
            "Call Quartz::Signal::Legal.on_confirm { |kind, opts| ... } before replay."
          )
        end
        unless cb.call(kind, opts)
          raise LegalError.new(
            "Quartz::Signal::Legal: per-signal confirmation denied for #{kind} #{opts.inspect}."
          )
        end
        true
      end
    end
  end
end
