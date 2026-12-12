#!/bin/bash
set -euo pipefail

readonly ROOT="$(cd "$(dirname "$0")/.." && pwd)"
readonly APP="$HOME/Applications/Rifo.app"
readonly BINARY="$APP/Contents/MacOS/rifo"
readonly LINK="$HOME/.local/bin/rifo"
readonly LABEL="dev.rifo"
readonly AGENT="$HOME/Library/LaunchAgents/$LABEL.plist"
# Accessibility permission belongs to the signature. Ad hoc, it changes with every build and
# must be granted again; a certificate of this name, if present, keeps it across builds.
readonly SIGNING_IDENTITY="Rifo Local Signing"

build_app() {
  swift build --package-path "$ROOT" --configuration release
  mkdir -p "$APP/Contents/MacOS"
  install -m 644 "$ROOT/Bundle/Info.plist" "$APP/Contents/Info.plist"
  install -m 755 "$ROOT/.build/release/rifo" "$BINARY"
}

sign_app() {
  local identity="-"
  if security find-identity -v -p codesigning | grep -q "\"$SIGNING_IDENTITY\""; then
    identity="$SIGNING_IDENTITY"
  fi
  codesign --force --sign "$identity" --identifier "$LABEL" "$APP"
  printf 'signed with %s\n' "$([[ "$identity" == "-" ]] && echo "an ad hoc signature" || echo "$identity")"
}

# Started at login and restarted if it crashes; `rifo <command>` from a shell reaches it
# through the link.
install_agent() {
  mkdir -p "$(dirname "$LINK")" "$(dirname "$AGENT")"
  ln -sfn "$BINARY" "$LINK"
  cat > "$AGENT" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key><array><string>$BINARY</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
  <key>ProcessType</key><string>Interactive</string>
</dict>
</plist>
PLIST
}

restart() {
  local domain="gui/$(id -u)"
  launchctl bootout "$domain/$LABEL" 2> /dev/null || true
  pkill -x rifo || true
  launchctl bootstrap "$domain" "$AGENT"
}

main() {
  build_app
  sign_app
  install_agent
  restart
  printf 'installed %s and started it\n' "$APP"
}

main "$@"
