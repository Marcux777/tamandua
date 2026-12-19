#!/usr/bin/env bash
# Runs each test that ends with its expected output in `#|` lines. With --update, writes what it printed there instead.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
bad=0
for t in tests/*.bend; do
  [[ "${1:-}" == --update && "$t" != tests/roundtrip.bend ]] || grep -q '^#|' "$t" || continue
  exe=build/$(basename "$t" .bend)
  bend "$t" -o "$exe"
  got=$("$exe" 2>&1 | sed 's/^/#|/')
  if [[ "${1:-}" == --update ]]; then
    sed -i '/^#|/d' "$t" && printf '%s\n' "$got" >> "$t"
  elif diff <(grep '^#|' "$t") <(printf '%s\n' "$got"); then
    echo "ok   $t"
  else
    echo "FAIL $t"; bad=1
  fi
done
exit $bad
