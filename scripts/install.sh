#!/bin/bash
set -euo pipefail

readonly ROOT="$(cd "$(dirname "$0")/.." && pwd)"
readonly TARGET="$HOME/.local/bin/rifo"

main() {
  swift build --package-path "$ROOT" --configuration release
  mkdir -p "$(dirname "$TARGET")"
  install -m 755 "$ROOT/.build/release/rifo" "$TARGET"
  pkill -x rifo || true
  nohup "$TARGET" > /dev/null 2>&1 &
  printf 'installed and started %s\n' "$TARGET"
}

main "$@"
