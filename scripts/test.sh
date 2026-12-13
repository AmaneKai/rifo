#!/bin/bash
set -euo pipefail

readonly ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# With only the Command Line Tools installed, swift test cannot find Swift Testing on its own.
readonly CLT_FRAMEWORKS="/Library/Developer/CommandLineTools/Library/Developer/Frameworks"

main() {
  local flags=()
  if [[ "$(xcode-select -p)" == /Library/Developer/CommandLineTools* ]]; then
    flags=(-Xswiftc -F -Xswiftc "$CLT_FRAMEWORKS" -Xlinker -rpath -Xlinker "$CLT_FRAMEWORKS")
  fi
  # Written to survive bash 3.2, macOS's own, where an empty array counts as unset.
  swift test --package-path "$ROOT" ${flags[@]+"${flags[@]}"} "$@"
}

main "$@"
