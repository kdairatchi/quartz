require "c/termios"

lib LibC
  {% unless LibC.has_constant?(:Winsize) %}
    struct Winsize
      ws_row : UShort
      ws_col : UShort
      ws_xpixel : UShort
      ws_ypixel : UShort
    end
  {% end %}
  {% unless LibC.has_constant?(:TIOCGWINSZ) %}
    TIOCGWINSZ = 0x5413
  {% end %}
  {% unless LibC.has_method?(:ioctl) %}
    fun ioctl(fd : Int, request : ULong, ...) : Int
  {% end %}
end

module Quartz
  module TUI
    # Raw-mode terminal abstraction.
    #
    # Pure-stdlib, Unix-only. Uses LibC::Termios to flip the controlling
    # terminal into cbreak/no-echo mode, and emits plain ANSI/VT escapes to
    # drive the alt screen, cursor, and cells. Non-tty IO (IO::Memory) is
    # fully supported for tests — termios is only touched when the input is
    # a real tty.
    class Screen
      # ANSI constants — kept in one place so specs can assert on them.
      ESC             = "\e["
      ENTER_ALT       = "\e[?1049h"
      LEAVE_ALT       = "\e[?1049l"
      HIDE_CURSOR     = "\e[?25l"
      SHOW_CURSOR     = "\e[?25h"
      CLEAR_SCREEN    = "\e[2J"
      CURSOR_HOME     = "\e[H"
      RESET_ATTR      = "\e[0m"
      DEFAULT_ROWS    = 24
      DEFAULT_COLS    = 80
      READ_TIMEOUT_MS = 50

      getter io_out : IO
      getter io_in : IO
      getter? alt : Bool
      getter? raw : Bool

      def initialize(@io_out : IO = STDOUT, @io_in : IO = STDIN)
        @alt = false
        @raw = false
        @saved_termios = uninitialized LibC::Termios
        @has_saved = false
        @buffer = IO::Memory.new
      end

      # Enter alt screen, flip to raw mode, hide cursor.
      def enter : Nil
        {% if flag?(:win32) %}
          raise NotImplementedError.new("Quartz TUI is Unix-only")
        {% end %}
        set_raw if input_tty?
        @io_out.print ENTER_ALT
        @io_out.print HIDE_CURSOR
        @io_out.print CLEAR_SCREEN
        @io_out.print CURSOR_HOME
        @io_out.flush
        @alt = true
      end

      # Restore: show cursor, leave alt screen, restore termios.
      def leave : Nil
        return unless @alt
        @io_out.print SHOW_CURSOR
        @io_out.print RESET_ATTR
        @io_out.print LEAVE_ALT
        @io_out.flush
        @alt = false
        restore_raw if @raw
      end

      def with_session(&) : Nil
        enter
        begin
          yield self
        ensure
          leave
        end
      end

      def size : NamedTuple(rows: Int32, cols: Int32)
        if @io_out.is_a?(IO::FileDescriptor) && @io_out.as(IO::FileDescriptor).tty?
          ws = uninitialized LibC::Winsize
          if LibC.ioctl(@io_out.as(IO::FileDescriptor).fd, LibC::TIOCGWINSZ, pointerof(ws)) == 0 && ws.ws_row > 0
            return {rows: ws.ws_row.to_i32, cols: ws.ws_col.to_i32}
          end
        end
        {rows: DEFAULT_ROWS, cols: DEFAULT_COLS}
      end

      def draw_at(row : Int32, col : Int32, str : String) : Nil
        @buffer.print "#{ESC}#{row + 1};#{col + 1}H"
        @buffer.print str
      end

      def clear : Nil
        @buffer.print CLEAR_SCREEN
        @buffer.print CURSOR_HOME
      end

      def flush : Nil
        data = @buffer.to_s
        @buffer.clear
        return if data.empty?
        @io_out.print data
        @io_out.flush
      end

      # Read a single keypress, with a short blocking window.
      # Returns :up/:down/:left/:right/:enter/:esc/:q/:char_<c>/:unknown.
      # Returns :timeout if no byte arrived within READ_TIMEOUT_MS.
      def read_key : Symbol
        first = read_byte_with_timeout(READ_TIMEOUT_MS)
        return :timeout unless first
        case first
        when 0x0D, 0x0A then :enter
        when 0x1B
          nxt = read_byte_with_timeout(READ_TIMEOUT_MS)
          return :esc unless nxt
          if nxt == 0x5B # '['
            code = read_byte_with_timeout(READ_TIMEOUT_MS)
            case code
            when 0x41 then :up
            when 0x42 then :down
            when 0x43 then :right
            when 0x44 then :left
            else           :unknown
            end
          else
            :esc
          end
        when 0x71, 0x51 then :q # q/Q
        else
          printable_symbol(first)
        end
      end

      # Static byte -> symbol table for printable keys we care about.
      PRINTABLE_SYMBOLS = {
        0x20_u8 => :char_space,
        0x41_u8 => :char_A, 0x42_u8 => :char_B, 0x43_u8 => :char_C, 0x44_u8 => :char_D,
        0x45_u8 => :char_E, 0x46_u8 => :char_F, 0x47_u8 => :char_G, 0x48_u8 => :char_H,
        0x49_u8 => :char_I, 0x4A_u8 => :char_J, 0x4B_u8 => :char_K, 0x4C_u8 => :char_L,
        0x4D_u8 => :char_M, 0x4E_u8 => :char_N, 0x4F_u8 => :char_O, 0x50_u8 => :char_P,
        0x52_u8 => :char_R, 0x53_u8 => :char_S, 0x54_u8 => :char_T, 0x55_u8 => :char_U,
        0x56_u8 => :char_V, 0x57_u8 => :char_W, 0x58_u8 => :char_X, 0x59_u8 => :char_Y,
        0x5A_u8 => :char_Z,
        0x61_u8 => :char_a, 0x62_u8 => :char_b, 0x63_u8 => :char_c, 0x64_u8 => :char_d,
        0x65_u8 => :char_e, 0x66_u8 => :char_f, 0x67_u8 => :char_g, 0x68_u8 => :char_h,
        0x69_u8 => :char_i, 0x6A_u8 => :char_j, 0x6B_u8 => :char_k, 0x6C_u8 => :char_l,
        0x6D_u8 => :char_m, 0x6E_u8 => :char_n, 0x6F_u8 => :char_o, 0x70_u8 => :char_p,
        0x72_u8 => :char_r, 0x73_u8 => :char_s, 0x74_u8 => :char_t, 0x75_u8 => :char_u,
        0x76_u8 => :char_v, 0x77_u8 => :char_w, 0x78_u8 => :char_x, 0x79_u8 => :char_y,
        0x7A_u8 => :char_z,
      } of UInt8 => Symbol

      private def printable_symbol(b : UInt8) : Symbol
        PRINTABLE_SYMBOLS[b]? || :unknown
      end

      private def read_byte_with_timeout(_ms : Int32) : UInt8?
        # IO::Memory and plain pipes don't support select timeouts here; just
        # try a non-raising read of one byte. For a real tty the termios VMIN/
        # VTIME path below takes over.
        byte = @io_in.read_byte
        byte
      rescue IO::EOFError
        nil
      end

      private def input_tty? : Bool
        @io_in.is_a?(IO::FileDescriptor) && @io_in.as(IO::FileDescriptor).tty?
      end

      private def set_raw : Nil
        fd = @io_in.as(IO::FileDescriptor).fd
        if LibC.tcgetattr(fd, pointerof(@saved_termios)) != 0
          raise IO::Error.from_errno("tcgetattr")
        end
        @has_saved = true
        t = @saved_termios
        t.c_iflag &= ~(LibC::IGNBRK | LibC::BRKINT | LibC::PARMRK |
                       LibC::ISTRIP | LibC::INLCR | LibC::IGNCR |
                       LibC::ICRNL | LibC::IXON)
        t.c_oflag &= ~LibC::OPOST
        t.c_lflag &= ~(LibC::ECHO | LibC::ECHONL | LibC::ICANON |
                       LibC::ISIG | LibC::IEXTEN)
        t.c_cflag &= ~(LibC::CSIZE | LibC::PARENB | LibC::CSTOPB)
        t.c_cflag |= LibC::CS8 | LibC::CREAD | LibC::CLOCAL
        # Short per-read timeout so read_key can approximate a poll.
        t.c_cc[LibC::VMIN] = 0_u8
        t.c_cc[LibC::VTIME] = 1_u8 # 100ms units: 1 ≈ 100ms; good enough
        if LibC.tcsetattr(fd, LibC::TCSANOW, pointerof(t)) != 0
          raise IO::Error.from_errno("tcsetattr")
        end
        @raw = true
      end

      private def restore_raw : Nil
        return unless @has_saved
        fd = @io_in.as(IO::FileDescriptor).fd
        LibC.tcsetattr(fd, LibC::TCSANOW, pointerof(@saved_termios))
        @raw = false
      end
    end
  end
end
