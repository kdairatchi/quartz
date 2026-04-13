module Quartz
  module FAM
    # A single entry parsed out of an application.fam file.
    # Only the fields we currently care about — more can be added as needed.
    struct Entry
      getter kind : String           # "App" or "ExtApp"
      getter name : String?
      getter appid : String?
      getter apptype : String?       # APP | PLUGIN | SYSTEM | SERVICE | ...
      getter entry_point : String?
      getter requires : Array(String)
      getter sources : Array(String)
      getter icon : String?
      getter order : Int32?
      getter raw : Hash(String, String)

      def initialize(@kind, @name, @appid, @apptype, @entry_point,
                     @requires, @sources, @icon, @order, @raw)
      end
    end

    # application.fam is Python-syntax but we never exec it. We tokenize
    # looking for top-level `App(` / `ExtApp(` calls and pull keyword args
    # out of the balanced-paren body.
    class Parser
      TARGETS = {"App", "ExtApp"}

      def self.parse(source : String) : Array(Entry)
        new(source).parse
      end

      def initialize(@source : String)
        @pos = 0
      end

      # Computes (line, column) — both 1-based — for a 0-based byte offset.
      private def location_of(offset : Int32) : {Int32, Int32}
        line = 1
        col = 1
        i = 0
        capped = offset > @source.size ? @source.size : offset
        while i < capped
          if @source[i] == '\n'
            line += 1
            col = 1
          else
            col += 1
          end
          i += 1
        end
        {line, col}
      end

      private def raise_at(offset : Int32, message : String)
        l, c = location_of(offset)
        raise Quartz::FAM::ParseError.new(message, l, c)
      end

      def parse : Array(Entry)
        entries = [] of Entry
        while @pos < @source.size
          skip_ws_and_comments
          break if @pos >= @source.size

          matched = nil
          TARGETS.each do |t|
            if starts_with_ident?(t)
              matched = t
              break
            end
          end

          if matched
            call_start = @pos
            @pos += matched.size
            skip_ws
            if @pos < @source.size && @source[@pos] == '('
              @pos += 1
              body = read_balanced_paren(call_start)
              entries << build_entry(matched, body)
            end
          else
            @pos += 1
          end
        end
        entries
      end

      private def build_entry(kind : String, body : String) : Entry
        kwargs = split_kwargs(body)
        raw = {} of String => String
        kwargs.each { |k, v| raw[k] = v }

        Entry.new(
          kind: kind,
          name: string_value(kwargs["name"]?),
          appid: string_value(kwargs["appid"]?),
          apptype: apptype_value(kwargs["apptype"]?),
          entry_point: string_value(kwargs["entry_point"]?),
          requires: list_of_strings(kwargs["requires"]?),
          sources: list_of_strings(kwargs["sources"]?),
          icon: string_value(kwargs["icon"]?),
          order: int_value(kwargs["order"]?),
          raw: raw,
        )
      end

      # Walk char-by-char, honouring string/bracket nesting, stop on top-level comma.
      private def split_kwargs(body : String) : Hash(String, String)
        out = {} of String => String
        i = 0
        depth = 0
        buf = String::Builder.new
        in_str = nil

        flush = ->(s : String) do
          seg = s.strip
          return if seg.empty?
          eq = find_top_level_equals(seg)
          return unless eq
          key = seg[0...eq].strip
          val = seg[(eq + 1)..].strip
          out[key] = val
        end

        while i < body.size
          c = body[i]
          if in_str
            buf << c
            if c == '\\' && i + 1 < body.size
              buf << body[i + 1]
              i += 2
              next
            end
            in_str = nil if c == in_str
          else
            case c
            when '"', '\''
              in_str = c
              buf << c
            when '(', '[', '{'
              depth += 1
              buf << c
            when ')', ']', '}'
              depth -= 1
              buf << c
            when '#'
              # Python line comment — skip to EOL
              while i < body.size && body[i] != '\n'
                i += 1
              end
              next
            when ','
              if depth == 0
                flush.call(buf.to_s)
                buf = String::Builder.new
              else
                buf << c
              end
            else
              buf << c
            end
          end
          i += 1
        end
        flush.call(buf.to_s)
        out
      end

      private def find_top_level_equals(s : String) : Int32?
        depth = 0
        in_str = nil
        i = 0
        while i < s.size
          c = s[i]
          if in_str
            if c == '\\' && i + 1 < s.size
              i += 2
              next
            end
            in_str = nil if c == in_str
          else
            case c
            when '"', '\'' then in_str = c
            when '(', '[', '{' then depth += 1
            when ')', ']', '}' then depth -= 1
            when '='
              if depth == 0 && (i == 0 || s[i - 1] != '=') && (i + 1 >= s.size || s[i + 1] != '=')
                return i
              end
            end
          end
          i += 1
        end
        nil
      end

      private def string_value(v : String?) : String?
        return nil unless v
        s = v.strip
        return nil if s.empty?
        if (s.starts_with?('"') && s.ends_with?('"')) ||
           (s.starts_with?('\'') && s.ends_with?('\''))
          s[1...-1]
        else
          s
        end
      end

      # apptype is usually e.g. `FlipperAppType.PLUGIN` — keep the trailing member.
      private def apptype_value(v : String?) : String?
        return nil unless v
        s = v.strip
        return nil if s.empty?
        if idx = s.rindex('.')
          s[(idx + 1)..].strip
        else
          s
        end
      end

      private def int_value(v : String?) : Int32?
        return nil unless v
        s = v.strip
        s.to_i?(whitespace: true)
      end

      # Parse `[...]` or `(...)` of string literals; empty list if malformed.
      private def list_of_strings(v : String?) : Array(String)
        return [] of String unless v
        s = v.strip
        return [] of String if s.empty?
        inner = if (s.starts_with?('[') && s.ends_with?(']')) ||
                   (s.starts_with?('(') && s.ends_with?(')'))
                  s[1...-1]
                else
                  s
                end
        out = [] of String
        i = 0
        while i < inner.size
          c = inner[i]
          if c == '"' || c == '\''
            quote = c
            j = i + 1
            buf = String::Builder.new
            while j < inner.size && inner[j] != quote
              if inner[j] == '\\' && j + 1 < inner.size
                buf << inner[j + 1]
                j += 2
              else
                buf << inner[j]
                j += 1
              end
            end
            out << buf.to_s
            i = j + 1
          else
            i += 1
          end
        end
        out
      end

      private def starts_with_ident?(word : String) : Bool
        return false if @pos + word.size > @source.size
        return false unless @source[@pos, word.size] == word
        # Must not be preceded by identifier char
        if @pos > 0
          prev = @source[@pos - 1]
          return false if prev.ascii_alphanumeric? || prev == '_'
        end
        # Must not be followed by identifier char (before the `(`)
        after_pos = @pos + word.size
        if after_pos < @source.size
          nxt = @source[after_pos]
          return false if nxt.ascii_alphanumeric? || nxt == '_'
        end
        true
      end

      private def read_balanced_paren(call_start : Int32 = 0) : String
        depth = 1
        start = @pos
        buf = String::Builder.new
        in_str = nil
        while @pos < @source.size
          c = @source[@pos]
          if in_str
            buf << c
            if c == '\\' && @pos + 1 < @source.size
              buf << @source[@pos + 1]
              @pos += 2
              next
            end
            in_str = nil if c == in_str
          else
            case c
            when '"', '\''
              in_str = c
              buf << c
            when '('
              depth += 1
              buf << c
            when ')'
              depth -= 1
              if depth == 0
                @pos += 1
                return buf.to_s
              end
              buf << c
            when '#'
              while @pos < @source.size && @source[@pos] != '\n'
                @pos += 1
              end
              next
            else
              buf << c
            end
          end
          @pos += 1
        end
        raise_at(call_start, "unterminated call: missing ')'")
      end

      private def skip_ws
        while @pos < @source.size && @source[@pos].ascii_whitespace?
          @pos += 1
        end
      end

      private def skip_ws_and_comments
        loop do
          skip_ws
          break if @pos >= @source.size
          if @source[@pos] == '#'
            while @pos < @source.size && @source[@pos] != '\n'
              @pos += 1
            end
          else
            break
          end
        end
      end
    end
  end
end
