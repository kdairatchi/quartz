require "compress/zlib"
require "process"

module Quartz
  module PNG
    # Minimal PNG decoder for the small icons FAP authors ship.
    # Supports bit depth 8 with color types 0 (gray), 2 (RGB), 4 (gray+alpha),
    # and 6 (RGBA). Palette (3) and 16-bit depth aren't used by Flipper icon
    # tooling — we raise rather than silently misdecode.
    #
    # This is *just enough* for `Quartz::PNG.decode_icon` to produce a 1bpp
    # bitmap; it is not a general-purpose decoder.
    struct DecodedImage
      getter width : Int32
      getter height : Int32
      # Row-major RGBA8 pixels, 4 bytes per pixel.
      getter rgba : Bytes

      def initialize(@width, @height, @rgba)
      end
    end

    extend self

    SIG = Bytes[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]

    def decode(bytes : Bytes) : DecodedImage
      raise "not a PNG (bad signature)" if bytes.size < 8 || bytes[0, 8] != SIG

      io = IO::Memory.new(bytes[8, bytes.size - 8])
      width = 0
      height = 0
      bit_depth = 0_u8
      color_type = 0_u8
      idat = IO::Memory.new

      loop do
        len = io.read_bytes(UInt32, IO::ByteFormat::BigEndian)
        type = io.read_string(4)
        data = Bytes.new(len.to_i32)
        io.read_fully(data)
        io.read_bytes(UInt32, IO::ByteFormat::BigEndian) # crc; we trust zlib

        case type
        when "IHDR"
          raise "short IHDR" unless data.size >= 13
          width = IO::ByteFormat::BigEndian.decode(UInt32, data[0, 4]).to_i32
          height = IO::ByteFormat::BigEndian.decode(UInt32, data[4, 4]).to_i32
          bit_depth = data[8]
          color_type = data[9]
          raise "unsupported PNG: interlaced" if data[12] != 0
          # Validate up front so synthetic / malformed headers fail fast,
          # before we sit waiting for IDAT/IEND that aren't coming.
          case color_type
          when 0_u8
            raise "unsupported PNG bit depth #{bit_depth} for grayscale" unless bit_depth == 1 || bit_depth == 8
          when 2_u8, 4_u8, 6_u8
            raise "unsupported PNG bit depth #{bit_depth}" unless bit_depth == 8
          else
            raise "unsupported PNG color_type #{color_type}"
          end
        when "IDAT"
          idat.write(data)
        when "IEND"
          break
        end
      end

      bpp = case color_type
            when 0_u8 then 1 # 1 or 8 bit gray; per-byte stride below handles depth=1
            when 2_u8 then 3
            when 4_u8 then 2
            when 6_u8 then 4
            else           raise "unsupported PNG color_type #{color_type}"
            end

      idat.rewind
      raw = IO::Memory.new
      Compress::Zlib::Reader.open(idat) { |z| IO.copy(z, raw) }
      DecodedImage.new(width, height, unfilter_to_rgba(raw.to_slice, width, height, bpp, color_type, bit_depth))
    end

    # Apply per-scanline PNG filters (None/Sub/Up/Average/Paeth) and expand to
    # row-major RGBA8. For sub-byte depths (only 1bpp grayscale here), filter
    # operates on packed bytes with a 1-byte left context; we then expand bits
    # to per-pixel grayscale.
    private def unfilter_to_rgba(raw : Bytes, w : Int32, h : Int32, bpp : Int32, color_type : UInt8, bit_depth : UInt8) : Bytes
      stride = if bit_depth < 8
                 (w * bit_depth + 7) // 8
               else
                 w * bpp
               end
      raise "IDAT short for #{w}x#{h}@d#{bit_depth} ct#{color_type}" unless raw.size == (stride + 1) * h

      decoded = Bytes.new(stride * h)
      (0...h).each do |y|
        filter = raw[y * (stride + 1)]
        src_off = y * (stride + 1) + 1
        dst_off = y * stride
        (0...stride).each do |x|
          a = x >= bpp ? decoded[dst_off + x - bpp] : 0_u8
          b = y > 0 ? decoded[dst_off + x - stride] : 0_u8
          c = (x >= bpp && y > 0) ? decoded[dst_off + x - stride - bpp] : 0_u8
          v = raw[src_off + x]
          decoded[dst_off + x] = case filter
                                 when 0_u8 then v
                                 when 1_u8 then (v &+ a)
                                 when 2_u8 then (v &+ b)
                                 when 3_u8 then (v &+ ((a.to_u16 + b.to_u16) // 2).to_u8)
                                 when 4_u8 then (v &+ paeth(a, b, c))
                                 else           raise "unknown PNG filter #{filter}"
                                 end
        end
      end

      rgba = Bytes.new(w * h * 4)
      if color_type == 0_u8 && bit_depth == 1_u8
        (0...h).each do |y|
          (0...w).each do |x|
            byte = decoded[y * stride + (x >> 3)]
            bit = (byte >> (7 - (x & 7))) & 1_u8
            g = bit == 1_u8 ? 255_u8 : 0_u8
            i = y * w + x
            rgba[i*4] = g; rgba[i*4 + 1] = g; rgba[i*4 + 2] = g; rgba[i*4 + 3] = 255_u8
          end
        end
        return rgba
      end
      (0...(w * h)).each do |i|
        case color_type
        when 0_u8
          g = decoded[i]
          rgba[i*4] = g; rgba[i*4 + 1] = g; rgba[i*4 + 2] = g; rgba[i*4 + 3] = 255_u8
        when 2_u8
          rgba[i*4] = decoded[i*3]
          rgba[i*4 + 1] = decoded[i*3 + 1]
          rgba[i*4 + 2] = decoded[i*3 + 2]
          rgba[i*4 + 3] = 255_u8
        when 4_u8
          g = decoded[i*2]
          rgba[i*4] = g; rgba[i*4 + 1] = g; rgba[i*4 + 2] = g
          rgba[i*4 + 3] = decoded[i*2 + 1]
        when 6_u8
          rgba[i*4] = decoded[i*4]
          rgba[i*4 + 1] = decoded[i*4 + 1]
          rgba[i*4 + 2] = decoded[i*4 + 2]
          rgba[i*4 + 3] = decoded[i*4 + 3]
        end
      end
      rgba
    end

    # Shell out to `heatshrink -e -w 8 -l 4` via stdin/stdout (no temp files).
    # Returns nil when the binary is missing or the process exits non-zero.
    private def heatshrink_compress(data : Bytes) : Bytes?
      output = IO::Memory.new
      status = Process.run(
        "heatshrink", ["-e", "-w", "8", "-l", "4"],
        input: IO::Memory.new(data),
        output: output,
        error: Process::Redirect::Inherit,
      )
      return nil unless status.success?
      output.to_slice
    rescue
      nil
    end

    private def paeth(a : UInt8, b : UInt8, c : UInt8) : UInt8
      ai = a.to_i32; bi = b.to_i32; ci = c.to_i32
      p = ai + bi - ci
      pa = (p - ai).abs
      pb = (p - bi).abs
      pc = (p - ci).abs
      (pa <= pb && pa <= pc ? ai : (pb <= pc ? bi : ci)).to_u8
    end

    # Encode a Flipper app icon PNG into the heatshrink2-compressed bytes the
    # FAP manifest icon[] field expects.
    #
    # Mirrors ufbt's icon.py pipeline:
    #   PNG → 1bpp → invert → XBM (LSB-first, drawing pixels = 1-bit) →
    #   heatshrink -e -w 8 -l 4
    #
    # Requires `heatshrink` on PATH (apt install heatshrink).
    # Returns nil when heatshrink is unavailable or compression fails.
    def encode_icon_heatshrink(path : String) : Bytes?
      img = decode(::File.read(path).to_slice)
      row_bytes = (img.width + 7) // 8

      # XBM is LSB-first: bit (x & 7) of byte (x/8) = pixel x.
      # ufbt inverts the image before packing, so dark PNG pixels (the drawing)
      # become foreground 1-bits in the XBM byte stream.
      xbm = Bytes.new(row_bytes * img.height, 0x00_u8)
      (0...img.height).each do |y|
        (0...img.width).each do |x|
          off = (y * img.width + x) * 4
          r  = img.rgba[off].to_i32
          gc = img.rgba[off + 1].to_i32
          bc = img.rgba[off + 2].to_i32
          ac = img.rgba[off + 3].to_i32
          luma = (r * 299 + gc * 587 + bc * 114) // 1000
          if ac >= 128 && luma < 128
            xbm[y * row_bytes + (x // 8)] |= (1_u8 << (x & 7))
          end
        end
      end

      heatshrink_compress(xbm)
    rescue ex
      Quartz::Log.debug { "encode_icon_heatshrink failed: #{ex.message}" }
      nil
    end

    # Decode a Flipper app icon PNG and return the 1bpp packed bytes the
    # firmware loader expects in `manifest.icon[]`. Pixels are MSB-first within
    # each byte, row-major, padded to a whole byte per row. A pixel is "on"
    # when alpha >= 128 *and* luminance < 128 (matches ufbt's icon pipeline).
    def decode_icon(path : String) : {Int32, Int32, Bytes}
      img = decode(::File.read(path).to_slice)
      row_bytes = (img.width + 7) // 8
      out = Bytes.new(row_bytes * img.height, 0_u8)
      (0...img.height).each do |y|
        (0...img.width).each do |x|
          off = (y * img.width + x) * 4
          r = img.rgba[off].to_i32
          g = img.rgba[off + 1].to_i32
          b = img.rgba[off + 2].to_i32
          a = img.rgba[off + 3].to_i32
          luma = (r * 299 + g * 587 + b * 114) // 1000
          on = a >= 128 && luma < 128
          if on
            byte = y * row_bytes + (x >> 3)
            bit = 7 - (x & 7)
            out[byte] |= (1_u8 << bit)
          end
        end
      end
      {img.width, img.height, out}
    end
  end
end
