require "file_utils"

module Quartz
  module Build
    # Rebuilds a Driver whenever any tracked source file changes on disk.
    # Uses mtime polling so we don't depend on inotify/kqueue. Simple, portable,
    # and adequate for human-scale edit loops.
    class Watcher
      DEFAULT_INTERVAL = 500.milliseconds
      WATCH_EXTS       = {".c", ".cc", ".cpp", ".h", ".hpp", ".s", ".fam", ".png"}

      getter driver : Driver
      getter interval : Time::Span

      def initialize(@driver : Driver, @interval : Time::Span = DEFAULT_INTERVAL)
      end

      # One pass of the watch loop — returns true if a rebuild was attempted.
      # Pure so tests can drive it deterministically without sleeping.
      def tick(snapshot : Hash(String, Time)) : {Bool, Hash(String, Time)}
        current = scan
        return {false, snapshot} if current == snapshot
        {true, current}
      end

      # Block-based loop. Caller passes a block invoked after each rebuild
      # attempt with the CompiledFap or the exception raised.
      def run(&block : CompiledFap | Exception -> Nil) : NoReturn
        Quartz::Log.info { "watch: #{@driver.app_dir} (interval=#{@interval.total_milliseconds.to_i}ms)" }
        first = safe_compile
        block.call(first)
        snapshot = scan
        loop do
          sleep @interval
          changed, snapshot = tick(snapshot)
          next unless changed
          Quartz::Log.info { "watch: change detected → rebuild" }
          block.call(safe_compile)
        end
      end

      # Enumerate every watchable file under app_dir. Hidden dirs and build
      # artifacts are skipped so touching dist/ never triggers its own rebuild.
      def scan : Hash(String, Time)
        out = {} of String => Time
        walk(@driver.app_dir.to_s) do |path|
          ext = File.extname(path).downcase
          next unless WATCH_EXTS.includes?(ext) || File.basename(path) == "application.fam"
          out[path] = File.info(path).modification_time
        rescue
          # Path disappeared mid-scan — ignore.
        end
        out
      end

      private def walk(dir : String, &block : String -> Nil)
        Dir.each_child(dir) do |name|
          next if name.starts_with?('.')
          next if name == "dist" || name == "build"
          full = File.join(dir, name)
          if Dir.exists?(full)
            walk(full, &block)
          else
            block.call(full)
          end
        end
      rescue
      end

      private def safe_compile : CompiledFap | Exception
        @driver.compile
      rescue ex : Exception
        ex
      end
    end
  end
end
