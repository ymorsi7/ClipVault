#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD="$ROOT/.build"
APP_DIR="$ROOT/dist/ClipVault.app"
CONTENTS="$APP_DIR/Contents"
MACOS="$CONTENTS/MacOS"
RESOURCES="$CONTENTS/Resources"

echo "→ Building ClipVault (release)…"
cd "$ROOT"
swift build -c release --product ClipVault

BIN="$(swift build -c release --show-bin-path)/ClipVault"
mkdir -p "$MACOS" "$RESOURCES"
rm -f "$MACOS/ClipVault"
cp "$BIN" "$MACOS/ClipVault"
cp "$ROOT/Resources/Info.plist" "$CONTENTS/Info.plist"
chmod +x "$MACOS/ClipVault"

# Ad-hoc sign so macOS will launch it locally
if command -v codesign >/dev/null 2>&1; then
  codesign --force --deep --sign - "$APP_DIR" 2>/dev/null || true
fi

echo "→ Built: $APP_DIR"
echo "  Open with: open \"$APP_DIR\""
