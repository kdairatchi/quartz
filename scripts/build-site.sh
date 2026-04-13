#!/usr/bin/env bash
# Build the quartz docs site with hwaro.
# Copies docs/*.md into site/content/ with TOML front matter, then runs hwaro build.
#
# Fallback: if hwaro is not installed, prints install instructions and runs
# scripts/build-docs-md.sh (pandoc concatenation) if available.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SITE="$ROOT/site"
DOCS="$ROOT/docs"
CONTENT="$SITE/content"

mkdir -p "$CONTENT"

write_stub() {
  local slug="$1" src="$2" title="$3" weight="$4" desc="$5"
  local out="$CONTENT/$slug.md"
  {
    printf -- '+++\n'
    printf 'title = "%s"\n' "$title"
    printf 'description = "%s"\n' "$desc"
    printf 'weight = %s\n' "$weight"
    printf -- '+++\n\n'
    cat "$src"
  } > "$out"
}

if [ -f "$DOCS/ARCHITECTURE.md" ];   then write_stub "architecture"   "$DOCS/ARCHITECTURE.md"   "Architecture"   40 "How quartz is layered"; fi
if [ -f "$DOCS/CONFIGURATION.md" ];  then write_stub "configuration"  "$DOCS/CONFIGURATION.md"  "Configuration"  50 "Config file and env vars"; fi
if [ -f "$DOCS/EXTENDING.md" ];      then write_stub "extending"     "$DOCS/EXTENDING.md"      "Extending"      60 "Plugins and custom parsers"; fi
if [ -f "$DOCS/LEGAL.md" ];          then write_stub "legal"         "$DOCS/LEGAL.md"          "Legal"          70 "Transmit gates and scope"; fi
if [ -f "$DOCS/COMPATIBILITY.md" ];  then write_stub "compatibility" "$DOCS/COMPATIBILITY.md"  "Compatibility"  80 "What works per firmware variant"; fi
if [ -f "$DOCS/AWESOME_INDEX.md" ];  then write_stub "awesome"       "$DOCS/AWESOME_INDEX.md"  "Awesome Index"  90 "Curated links"; fi
if [ -f "$DOCS/PROTOBUF_PLAN.md" ];  then write_stub "protobuf-plan" "$DOCS/PROTOBUF_PLAN.md"  "Protobuf Plan"  95 "RPC roadmap"; fi

if command -v hwaro >/dev/null 2>&1; then
  echo "hwaro: $(hwaro --version 2>/dev/null || echo installed)"
  cd "$SITE"
  hwaro build
  echo "site built: $SITE/public"
  exit 0
fi

echo "hwaro not found on PATH."
echo "install: brew tap hahwul/hwaro && brew install hwaro"
echo "  or:    https://hwaro.hahwul.com/start/installation/"

if [ -x "$ROOT/scripts/build-docs-md.sh" ]; then
  echo "falling back to scripts/build-docs-md.sh (pandoc)"
  exec "$ROOT/scripts/build-docs-md.sh"
fi

exit 1
