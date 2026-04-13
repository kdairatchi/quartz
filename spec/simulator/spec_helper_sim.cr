require "spec"

# Minimal spec_helper for simulator specs: load only the simulator modules
# and their dependencies, skipping unrelated in-flight code under src/quartz/.
module Quartz
  VERSION = "0.1.0-sim"
end

require "../../src/quartz/simulator"
