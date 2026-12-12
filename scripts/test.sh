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
  swift test --package-path "$ROOT" "${flags[@]}" "$@"
}

main "$@"
