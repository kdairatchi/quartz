module Quartz
  module CLI
    # Strips `-v`, `-vv`, `-vvv`, `--verbose` flags from argv (in place) and
    # returns the verbosity count. Stops at the first non-flag token so that
    # subcommand args are preserved.
    module Verbose
      extend self

      def extract!(argv : Array(String)) : Int32
        count = 0
        i = 0
        while i < argv.size
          token = argv[i]
          case token
          when "--verbose"
            count += 1
            argv.delete_at(i)
          when /\A-(v+)\z/
            count += $1.size
            argv.delete_at(i)
          else
            i += 1
          end
        end
        count
      end
    end
  end
end
