#!/bin/bash
# Runs what CI runs, in the same order, so a push does not fail there first.
set -euo pipefail

readonly ROOT="$(cd "$(dirname "$0")/.." && pwd)"

step() {
  printf '\n== %s\n' "$1"
}

main() {
  cd "$ROOT"
  step "Coding standards"
  python3 scripts/check-standards.py
  step "Format"
  swift format lint --strict --recursive Sources Tests
  step "Build"
  swift build -Xswiftc -warnings-as-errors
  step "Test"
  scripts/test.sh
  printf '\nAll checks passed.\n'
}

main "$@"
