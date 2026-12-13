#!/bin/bash
# Builds and signs Rifo.app. Used by install.sh, and by CI to publish the app.
#   scripts/package.sh [output directory]    default: .build/package
set -euo pipefail

readonly ROOT="$(cd "$(dirname "$0")/.." && pwd)"
readonly OUTPUT="${1:-$ROOT/.build/package}"
readonly APP="$OUTPUT/Rifo.app"
readonly LABEL="dev.rifo"
# Accessibility permission belongs to the signature. Ad hoc, it changes with every build and
# must be granted again; a certificate of this name, if present, keeps it across builds.
readonly SIGNING_IDENTITY="Rifo Local Signing"

build_app() {
  swift build --package-path "$ROOT" --configuration release
  rm -rf "$APP"
  mkdir -p "$APP/Contents/MacOS"
  install -m 644 "$ROOT/Bundle/Info.plist" "$APP/Contents/Info.plist"
  install -m 755 "$ROOT/.build/release/rifo" "$APP/Contents/MacOS/rifo"
  # Debug symbols for this very build, which crash-trace.sh needs for line numbers.
  rm -rf "$OUTPUT/rifo.dSYM"
  ditto "$ROOT/.build/release/rifo.dSYM" "$OUTPUT/rifo.dSYM"
}

sign_app() {
  local identity="-"
  if security find-identity -v -p codesigning 2> /dev/null | grep -q "\"$SIGNING_IDENTITY\""; then
    identity="$SIGNING_IDENTITY"
  fi
  codesign --force --sign "$identity" --identifier "$LABEL" "$APP"
  codesign --verify --strict "$APP"
  if [[ "$identity" == "-" ]]; then
    echo "signed ad hoc"
  else
    echo "signed with $identity"
  fi
}

main() {
  build_app
  sign_app
  echo "$APP"
}

main "$@"
