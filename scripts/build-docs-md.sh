#!/usr/bin/env bash
# Fallback: concatenate docs/*.md and site/content/*.md into a single
# site/public/index.html via pandoc. Used when hwaro is unavailable.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/site/public"
mkdir -p "$OUT"

if ! command -v pandoc >/dev/null 2>&1; then
  echo "pandoc not installed. apt-get install pandoc (or brew install pandoc)."
  exit 1
fi

TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT

{
  echo "# quartz — docs"
  echo
  for f in \
    "$ROOT/site/content/index.md" \
    "$ROOT/site/content/getting-started.md" \
    "$ROOT/docs/ARCHITECTURE.md" \
    "$ROOT/site/content/cli.md" \
    "$ROOT/site/content/api.md" \
    "$ROOT/docs/CONFIGURATION.md" \
    "$ROOT/docs/EXTENDING.md" \
    "$ROOT/docs/LEGAL.md" \
    "$ROOT/docs/COMPATIBILITY.md"
  do
    [ -f "$f" ] || continue
    awk '/^\+\+\+$/{n++; next} n==1{next} {print}' "$f"
    echo
    echo "---"
    echo
  done
} > "$TMP"

pandoc "$TMP" \
  --standalone \
  --metadata title="quartz" \
  --toc --toc-depth=2 \
  -o "$OUT/index.html"

echo "fallback site: $OUT/index.html"
