#!/bin/bash
# Shows rifo's last crash from its log, with Swift names demangled and, for rifo's own frames,
# the file and line. The symbols are the ones install.sh kept beside the installed build.
#   scripts/crash-trace.sh [log file] [rifo binary with debug symbols]
set -euo pipefail

readonly LOG="${1:-$HOME/Library/Logs/rifo.log}"
readonly SYMBOLS="${2:-$HOME/Library/Application Support/Rifo/rifo.dSYM/Contents/Resources/DWARF/rifo}"
readonly LOAD_ADDRESS=0x100000000

# The last trace, with the few log lines before it, which say what rifo was doing.
last_trace() {
  local start
  start="$(grep -n '^=== rifo crashed' "$LOG" | tail -1 | cut -d: -f1)"
  [[ -n "$start" ]] || return 1
  local from=$((start > 15 ? start - 15 : 1))
  # Stops at this crash's end, not at an earlier one inside those lines.
  awk -v from="$from" -v start="$start" \
    'NR >= from { print } NR > start && /^=== end of stack trace ===$/ { exit }' "$LOG"
}

# "file.swift:12" for a frame of rifo's, or nothing.
source_line() {
  local symbol="$1" offset="$2" base address
  [[ -f "$SYMBOLS" ]] || return 0
  base="$(nm "$SYMBOLS" | awk -v name="_$symbol" '$3 == name { print $1; exit }')"
  [[ -n "$base" ]] || return 0
  # One back from the return address, so it names the calling line, not the one after.
  address="$(printf '0x%x' $((0x$base + offset - 1)))"
  atos -o "$SYMBOLS" -l "$LOAD_ADDRESS" "$address" | grep -o '([^()]*\.swift:[0-9]*)' || true
}

main() {
  local trace line
  trace="$(last_trace)" || {
    echo "no crash in $LOG"
    return 0
  }
  while IFS= read -r line; do
    if [[ "$line" =~ ^[0-9]+[[:space:]]+rifo[[:space:]]+0x[0-9a-f]+[[:space:]]([^[:space:]]+)[[:space:]]\+[[:space:]]([0-9]+) ]]; then
      echo "$line $(source_line "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}")"
    else
      echo "$line"
    fi
  done <<< "$trace" | xcrun swift-demangle
}

main
