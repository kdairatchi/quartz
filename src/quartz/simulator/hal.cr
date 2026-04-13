module Quartz
  module Simulator
    # Host-side simulator for furi-HAL primitives. No radio, no device I/O —
    # everything is in-memory and assertable. Use this to unit-test app logic
    # without a Flipper attached.

    enum InputType
      Press
      Release
      Short
      Long
      Repeat
    end

    enum InputKey
      Up
      Down
      Left
      Right
      Ok
      Back
    end

    record InputEvent, type : InputType, key : InputKey

    enum LogLevel
      Trace
      Debug
      Info
      Warn
      Error
    end

    record LogEntry, level : LogLevel, tag : String, message : String

    enum LedColor
      Red
      Green
      Blue
    end

    # Notification events recorded by the simulator. We don't model every
    # Flipper notification sequence — just the primitives that app logic
    # tends to trigger.
    record LedEvent, color : LedColor, on : Bool
    record VibroEvent, on : Bool
    record SpeakerEvent, frequency : Float32, volume : Float32, duration_ms : Int32

    alias NotificationEvent = LedEvent | VibroEvent | SpeakerEvent

    class Log
      getter entries : Array(LogEntry) = [] of LogEntry

      {% for sev in %w[trace debug info warn error] %}
        def {{sev.id}}(tag : String, message : String) : Nil
          entries << LogEntry.new(LogLevel::{{sev.capitalize.id}}, tag, message)
        end
      {% end %}

      def clear : Nil
        entries.clear
      end

      def messages : Array(String)
        entries.map(&.message)
      end

      def any?(& : LogEntry -> Bool) : Bool
        entries.any? { |e| yield e }
      end
    end

    class Notification
      getter events : Array(NotificationEvent) = [] of NotificationEvent

      def led(color : LedColor, on : Bool) : Nil
        events << LedEvent.new(color, on)
      end

      def vibro(on : Bool) : Nil
        events << VibroEvent.new(on)
      end

      def speaker(frequency : Float32, volume : Float32, duration_ms : Int32) : Nil
        events << SpeakerEvent.new(frequency, volume, duration_ms)
      end

      def clear : Nil
        events.clear
      end
    end

    # Flipper's canvas is 128x64 monochrome. u8g2 packs pixels column-major
    # within 8-pixel-tall row bands: byte at (page, col) holds 8 vertical
    # pixels, LSB = top. We mirror that layout so screenshot bytes are
    # byte-compatible with future on-device capture.
    class Gui
      WIDTH  = 128
      HEIGHT =  64
      PAGES  = HEIGHT // 8 # 8

      # Stored as PAGES * WIDTH bytes. Index: page * WIDTH + col.
      getter buffer : Bytes

      def initialize
        @buffer = Bytes.new(PAGES * WIDTH, 0_u8)
      end

      def clear : Nil
        @buffer.to_slice.fill(0_u8)
      end

      def set_pixel(x : Int32, y : Int32, on : Bool = true) : Nil
        return unless in_bounds?(x, y)
        page = y // 8
        bit = y & 7
        idx = page * WIDTH + x
        if on
          @buffer[idx] = (@buffer[idx] | (1_u8 << bit)).to_u8
        else
          @buffer[idx] = (@buffer[idx] & ~(1_u8 << bit)).to_u8
        end
      end

      def get_pixel(x : Int32, y : Int32) : Bool
        return false unless in_bounds?(x, y)
        page = y // 8
        bit = y & 7
        idx = page * WIDTH + x
        (@buffer[idx] & (1_u8 << bit)) != 0
      end

      def draw_line(x0 : Int32, y0 : Int32, x1 : Int32, y1 : Int32) : Nil
        # Bresenham
        dx = (x1 - x0).abs
        dy = -(y1 - y0).abs
        sx = x0 < x1 ? 1 : -1
        sy = y0 < y1 ? 1 : -1
        err = dx + dy
        x, y = x0, y0
        loop do
          set_pixel(x, y, true)
          break if x == x1 && y == y1
          e2 = 2 * err
          if e2 >= dy
            err += dy
            x += sx
          end
          if e2 <= dx
            err += dx
            y += sy
          end
        end
      end

      def draw_box(x : Int32, y : Int32, w : Int32, h : Int32) : Nil
        (0...h).each do |dy|
          (0...w).each do |dx|
            set_pixel(x + dx, y + dy, true)
          end
        end
      end

      def draw_frame(x : Int32, y : Int32, w : Int32, h : Int32) : Nil
        draw_line(x, y, x + w - 1, y)
        draw_line(x, y + h - 1, x + w - 1, y + h - 1)
        draw_line(x, y, x, y + h - 1)
        draw_line(x + w - 1, y, x + w - 1, y + h - 1)
      end

      # Minimal 5x7 font for printable ASCII 0x20..0x7e. Each glyph is 5
      # columns, each column is a byte with bit 0 = top pixel. The font is
      # intentionally small — it's a debug fixture, not a pretty renderer.
      # For unknown chars we draw a 5x7 filled block.
      def draw_str(x : Int32, y : Int32, text : String) : Nil
        cx = x
        text.each_char do |ch|
          glyph = FONT_5X7[ch.ord]? || FONT_5X7[0]
          5.times do |col|
            byte = glyph[col]
            7.times do |row|
              if (byte & (1_u8 << row)) != 0
                # y is text baseline; font rows grow downward from (y-6)
                set_pixel(cx + col, y - 6 + row, true)
              end
            end
          end
          cx += 6 # 5 + 1 spacing
        end
      end

      # Returns the raw packed buffer (Flipper layout). Alias kept simple so
      # test code can snapshot exactly what the device would send.
      def screenshot : Bytes
        @buffer.dup
      end

      # Portable grayscale PGM for eyeballing during debugging.
      def screenshot_pgm : String
        String.build do |io|
          io << "P2\n" << WIDTH << ' ' << HEIGHT << "\n1\n"
          HEIGHT.times do |y|
            WIDTH.times do |x|
              io << (get_pixel(x, y) ? '0' : '1')
              io << (x == WIDTH - 1 ? '\n' : ' ')
            end
          end
        end
      end

      private def in_bounds?(x : Int32, y : Int32) : Bool
        x >= 0 && x < WIDTH && y >= 0 && y < HEIGHT
      end

      # Lazy-loaded subset font. Only glyphs we care about — 0x20, digits,
      # uppercase letters, and a few punctuation chars. Everything else
      # renders as a filled block, which is fine for host tests.
      FONT_5X7 = begin
        h = {} of Int32 => StaticArray(UInt8, 5)
        # space
        h[0x20] = StaticArray[0_u8, 0_u8, 0_u8, 0_u8, 0_u8]
        # digits 0..9 (rough but readable enough for screenshot diffs)
        h[0x30] = StaticArray[0x3E_u8, 0x51_u8, 0x49_u8, 0x45_u8, 0x3E_u8] # 0
        h[0x31] = StaticArray[0x00_u8, 0x42_u8, 0x7F_u8, 0x40_u8, 0x00_u8] # 1
        h[0x32] = StaticArray[0x42_u8, 0x61_u8, 0x51_u8, 0x49_u8, 0x46_u8] # 2
        h[0x33] = StaticArray[0x21_u8, 0x41_u8, 0x45_u8, 0x4B_u8, 0x31_u8] # 3
        h[0x34] = StaticArray[0x18_u8, 0x14_u8, 0x12_u8, 0x7F_u8, 0x10_u8] # 4
        h[0x35] = StaticArray[0x27_u8, 0x45_u8, 0x45_u8, 0x45_u8, 0x39_u8] # 5
        h[0x36] = StaticArray[0x3C_u8, 0x4A_u8, 0x49_u8, 0x49_u8, 0x30_u8] # 6
        h[0x37] = StaticArray[0x01_u8, 0x71_u8, 0x09_u8, 0x05_u8, 0x03_u8] # 7
        h[0x38] = StaticArray[0x36_u8, 0x49_u8, 0x49_u8, 0x49_u8, 0x36_u8] # 8
        h[0x39] = StaticArray[0x06_u8, 0x49_u8, 0x49_u8, 0x29_u8, 0x1E_u8] # 9
        # uppercase
        h[0x41] = StaticArray[0x7E_u8, 0x11_u8, 0x11_u8, 0x11_u8, 0x7E_u8] # A
        h[0x42] = StaticArray[0x7F_u8, 0x49_u8, 0x49_u8, 0x49_u8, 0x36_u8] # B
        h[0x43] = StaticArray[0x3E_u8, 0x41_u8, 0x41_u8, 0x41_u8, 0x22_u8] # C
        h[0x44] = StaticArray[0x7F_u8, 0x41_u8, 0x41_u8, 0x22_u8, 0x1C_u8] # D
        h[0x45] = StaticArray[0x7F_u8, 0x49_u8, 0x49_u8, 0x49_u8, 0x41_u8] # E
        h[0x46] = StaticArray[0x7F_u8, 0x09_u8, 0x09_u8, 0x09_u8, 0x01_u8] # F
        h[0x47] = StaticArray[0x3E_u8, 0x41_u8, 0x49_u8, 0x49_u8, 0x7A_u8] # G
        h[0x48] = StaticArray[0x7F_u8, 0x08_u8, 0x08_u8, 0x08_u8, 0x7F_u8] # H
        h[0x49] = StaticArray[0x00_u8, 0x41_u8, 0x7F_u8, 0x41_u8, 0x00_u8] # I
        h[0x4B] = StaticArray[0x7F_u8, 0x08_u8, 0x14_u8, 0x22_u8, 0x41_u8] # K
        h[0x4C] = StaticArray[0x7F_u8, 0x40_u8, 0x40_u8, 0x40_u8, 0x40_u8] # L
        h[0x4D] = StaticArray[0x7F_u8, 0x02_u8, 0x04_u8, 0x02_u8, 0x7F_u8] # M
        h[0x4E] = StaticArray[0x7F_u8, 0x04_u8, 0x08_u8, 0x10_u8, 0x7F_u8] # N
        h[0x4F] = StaticArray[0x3E_u8, 0x41_u8, 0x41_u8, 0x41_u8, 0x3E_u8] # O
        h[0x50] = StaticArray[0x7F_u8, 0x09_u8, 0x09_u8, 0x09_u8, 0x06_u8] # P
        h[0x52] = StaticArray[0x7F_u8, 0x09_u8, 0x19_u8, 0x29_u8, 0x46_u8] # R
        h[0x53] = StaticArray[0x46_u8, 0x49_u8, 0x49_u8, 0x49_u8, 0x31_u8] # S
        h[0x54] = StaticArray[0x01_u8, 0x01_u8, 0x7F_u8, 0x01_u8, 0x01_u8] # T
        h[0x55] = StaticArray[0x3F_u8, 0x40_u8, 0x40_u8, 0x40_u8, 0x3F_u8] # U
        h[0x58] = StaticArray[0x63_u8, 0x14_u8, 0x08_u8, 0x14_u8, 0x63_u8] # X
        h[0x5A] = StaticArray[0x61_u8, 0x51_u8, 0x49_u8, 0x45_u8, 0x43_u8] # Z
        h[0x3A] = StaticArray[0x00_u8, 0x00_u8, 0x36_u8, 0x00_u8, 0x00_u8] # :
        # fallback (index 0) — filled block
        h[0] = StaticArray[0x7F_u8, 0x7F_u8, 0x7F_u8, 0x7F_u8, 0x7F_u8]
        h
      end
    end

    class Input
      getter events : Array(InputEvent)

      def initialize(events : Array(InputEvent) = [] of InputEvent)
        @events = events.dup
      end

      def push(type : InputType, key : InputKey) : Nil
        @events << InputEvent.new(type, key)
      end

      def push(event : InputEvent) : Nil
        @events << event
      end

      def press_release(key : InputKey) : Nil
        push(InputType::Press, key)
        push(InputType::Short, key)
        push(InputType::Release, key)
      end

      def long_press(key : InputKey) : Nil
        push(InputType::Press, key)
        push(InputType::Long, key)
        push(InputType::Release, key)
      end

      def pop? : InputEvent?
        @events.shift?
      end

      def empty? : Bool
        @events.empty?
      end

      def size : Int32
        @events.size
      end
    end

    class Storage
      ROOT = "/ext"

      @files : Hash(String, Bytes) = {} of String => Bytes
      @dirs : Set(String) = Set(String).new
      getter tmpdir : String?

      def initialize(@tmpdir : String? = nil)
        @dirs << ROOT
      end

      # Flush the in-memory FS to the backing tmpdir. Caller-driven because
      # most tests don't want disk I/O; opt in when you need a real path to
      # hand to non-simulator code.
      def flush_to_tmpdir : String
        dir = @tmpdir || begin
          d = File.tempname("quartz-sim", "")
          Dir.mkdir_p(d)
          @tmpdir = d
          d
        end
        @files.each do |path, bytes|
          rel = path.lchop(ROOT).lchop('/')
          full = File.join(dir, rel)
          Dir.mkdir_p(File.dirname(full))
          File.write(full, bytes)
        end
        dir
      end

      def write(path : String, data : Bytes | String) : Nil
        p = normalize(path)
        ensure_parent(p)
        @files[p] = data.is_a?(String) ? data.to_slice.dup : data.dup
      end

      def read(path : String) : Bytes
        p = normalize(path)
        raise File::NotFoundError.new("sim: not found", file: p) unless @files.has_key?(p)
        @files[p].dup
      end

      def read_string(path : String) : String
        String.new(read(path))
      end

      def exists?(path : String) : Bool
        p = normalize(path)
        @files.has_key?(p) || @dirs.includes?(p)
      end

      def mkdir(path : String) : Nil
        p = normalize(path)
        parts = p.split('/').reject(&.empty?)
        cur = ""
        parts.each do |part|
          cur = "#{cur}/#{part}"
          @dirs << cur
        end
      end

      def rm(path : String) : Nil
        p = normalize(path)
        @files.delete(p)
        @dirs.delete(p)
        # remove files under this dir too
        @files.keys.select(&.starts_with?("#{p}/")).each { |k| @files.delete(k) }
        @dirs.to_a.select(&.starts_with?("#{p}/")).each { |k| @dirs.delete(k) }
      end

      def list(path : String) : Array(String)
        p = normalize(path)
        prefix = p.ends_with?("/") ? p : "#{p}/"
        out = Set(String).new
        @files.each_key do |k|
          next unless k.starts_with?(prefix)
          tail = k[prefix.size..]
          next if tail.empty?
          first = tail.split('/').first
          out << first
        end
        @dirs.each do |k|
          next unless k.starts_with?(prefix)
          tail = k[prefix.size..]
          next if tail.empty?
          first = tail.split('/').first
          out << first
        end
        out.to_a.sort
      end

      private def normalize(path : String) : String
        p = path.starts_with?('/') ? path : "#{ROOT}/#{path}"
        p.rstrip('/')
      end

      private def ensure_parent(path : String) : Nil
        parent = path.rpartition('/')[0]
        mkdir(parent) unless parent.empty?
      end
    end

    # Signal transmitters are intentionally dumb: they record calls and never
    # touch real hardware. If a test ever ends up wanting to emit — stop and
    # audit the call chain, because on-host transmission is out of scope.
    class SignalStub
      record Call, payload : Bytes, meta : Hash(String, String)
      getter calls : Array(Call) = [] of Call

      def transmit(signal : Bytes | String, meta : Hash(String, String) = {} of String => String) : Nil
        bytes = signal.is_a?(String) ? signal.to_slice.dup : signal.dup
        @calls << Call.new(bytes, meta)
      end

      def clear : Nil
        @calls.clear
      end
    end

    class Subghz < SignalStub
    end

    class Nfc < SignalStub
    end

    class Ir < SignalStub
    end

    enum BtState
      Off
      Advertising
      Paired
      Connected
    end

    class Bt
      getter state : BtState = BtState::Off
      getter transitions : Array(BtState) = [] of BtState

      def start_advertising : Nil
        transition(BtState::Advertising)
      end

      def pair : Nil
        raise "bt: must advertise before pairing" unless @state == BtState::Advertising
        transition(BtState::Paired)
      end

      def connect : Nil
        raise "bt: must pair before connecting" unless @state == BtState::Paired
        transition(BtState::Connected)
      end

      def stop : Nil
        transition(BtState::Off)
      end

      private def transition(new_state : BtState) : Nil
        @state = new_state
        @transitions << new_state
      end
    end

    # Root container. Handed to apps via Context.
    class HAL
      getter log : Log
      getter gui : Gui
      getter input : Input
      getter notification : Notification
      getter storage : Storage
      getter subghz : Subghz
      getter nfc : Nfc
      getter ir : Ir
      getter bt : Bt

      def initialize
        @log = Log.new
        @gui = Gui.new
        @input = Input.new
        @notification = Notification.new
        @storage = Storage.new
        @subghz = Subghz.new
        @nfc = Nfc.new
        @ir = Ir.new
        @bt = Bt.new
      end
    end
  end
end
