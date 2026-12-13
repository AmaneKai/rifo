#!/bin/bash
# Installs Rifo.app in ~/Applications, starts it now and at login, and links
# ~/.local/bin/rifo so `rifo <command>` works from a shell.
set -euo pipefail

readonly ROOT="$(cd "$(dirname "$0")/.." && pwd)"
readonly APP="$HOME/Applications/Rifo.app"
readonly BINARY="$APP/Contents/MacOS/rifo"
readonly LINK="$HOME/.local/bin/rifo"
readonly LABEL="dev.rifo"
readonly AGENT="$HOME/Library/LaunchAgents/$LABEL.plist"

install_app() {
  local package="$ROOT/.build/package"
  "$ROOT/scripts/package.sh" "$package"
  mkdir -p "$(dirname "$APP")"
  rm -rf "$APP"
  ditto "$package/Rifo.app" "$APP"
}

# Started at login and restarted if it crashes.
install_agent() {
  mkdir -p "$(dirname "$LINK")" "$(dirname "$AGENT")"
  ln -sfn "$BINARY" "$LINK"
  cat > "$AGENT" << PLIST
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
  install_app
  install_agent
  restart
  echo "installed $APP and started it"
}

main "$@"
