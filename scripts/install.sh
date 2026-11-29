#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
"$ROOT/scripts/build.sh"

APP_SRC="$ROOT/dist/ClipVault.app"
APP_DST="/Applications/ClipVault.app"
LAUNCH_AGENTS="$HOME/Library/LaunchAgents"
PLIST_SRC="$ROOT/LaunchAgents/com.clipvault.local.plist"
PLIST_DST="$LAUNCH_AGENTS/com.clipvault.local.plist"

echo "→ Installing to /Applications…"
rm -rf "$APP_DST"
cp -R "$APP_SRC" "$APP_DST"

# Keep alive via LaunchAgent (restarts if it ever exits)
mkdir -p "$LAUNCH_AGENTS"
sed "s|__APP_PATH__|$APP_DST|g" "$PLIST_SRC" > "$PLIST_DST"
# Stop any running copies, then load KeepAlive agent (starts exactly one)
killall ClipVault 2>/dev/null || true
launchctl bootout "gui/$(id -u)/com.clipvault.local" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$PLIST_DST" 2>/dev/null || launchctl load "$PLIST_DST"
launchctl enable "gui/$(id -u)/com.clipvault.local" 2>/dev/null || true
launchctl kickstart -k "gui/$(id -u)/com.clipvault.local" 2>/dev/null || true

echo ""
echo "ClipVault installed."
echo "  • Menu bar icon: clipboard"
echo "  • Hotkey: ⌘⇧V"
echo "  • Auto-restarts if it quits (LaunchAgent)"
echo "  • Encrypted vault: ~/Library/Application Support/.ClipVault/"
echo ""
echo "Grant Accessibility when macOS asks (needed for Paste)."
echo "First launch: set a passphrase to create your vault."
