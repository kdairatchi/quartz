module Quartz
  module Build
    # Resolves the `sources=[...]` field of an application.fam against disk.
    # Mirrors ufbt's default: if the manifest doesn't specify sources, every
    # top-level C/C++ file under the app dir is compiled. Globs are expanded
    # relative to the app dir; results are deduped and sorted for reproducible
    # compile ordering (→ reproducible FAPs).
    class Sources
      # ufbt's default when `sources` is omitted. `*.c*` matches .c, .cpp, .cc.
      DEFAULT_PATTERNS = ["*.c*"]
      C_EXTS           = {".c"}
      CPP_EXTS         = {".cc", ".cpp", ".cxx"}
      ASM_EXTS         = {".s", ".S"}

      enum Kind
        C
        Cpp
        Asm
      end

      struct File
        getter path : String
        getter kind : Kind

        def initialize(@path, @kind)
        end
      end

      getter app_dir : String
      getter patterns : Array(String)

      def initialize(app_dir : String | Path, patterns : Array(String)? = nil)
        @app_dir = app_dir.is_a?(Path) ? app_dir.to_s : app_dir
        @patterns = (patterns.nil? || patterns.empty?) ? DEFAULT_PATTERNS.dup : patterns
      end

      # Resolve all patterns against `app_dir` and return the matched files.
      # Results are deduped (same file matched by two patterns) and sorted by
      # path for deterministic compile ordering.
      def resolve : Array(File)
        seen = Set(String).new
        out = [] of File
        @patterns.each do |pat|
          expand(pat).each do |abs|
            next unless seen.add?(abs)
            if k = classify(abs)
              out << File.new(abs, k)
            end
          end
        end
        out.sort_by!(&.path)
      end

      # Split the resolved set into per-kind buckets. Convenience for the
      # Compiler, which dispatches gcc vs g++ vs as on each group.
      def by_kind : {Array(File), Array(File), Array(File)}
        c_files = [] of File
        cpp_files = [] of File
        asm_files = [] of File
        resolve.each do |f|
          case f.kind
          in .c?   then c_files << f
          in .cpp? then cpp_files << f
          in .asm? then asm_files << f
          end
        end
        {c_files, cpp_files, asm_files}
      end

      private def expand(pattern : String) : Array(String)
        # Patterns are manifest-supplied; always anchor to app_dir. Reject
        # absolute paths and traversal so a bad manifest can't reach outside.
        return [] of String if pattern.starts_with?('/') || pattern.includes?("..")
        full = ::File.join(@app_dir, pattern)
        Dir.glob(full).select { |p| ::File.file?(p) }
      rescue
        [] of String
      end

      private def classify(path : String) : Kind?
        ext = ::File.extname(path)
        return Kind::C if C_EXTS.includes?(ext)
        return Kind::Cpp if CPP_EXTS.includes?(ext)
        return Kind::Asm if ASM_EXTS.includes?(ext.downcase) || ASM_EXTS.includes?(ext)
        nil
      end
    end
  end
end
