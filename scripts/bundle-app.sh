#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG="${1:-release}"

if [[ "$CONFIG" != "debug" && "$CONFIG" != "release" ]]; then
  echo "Usage: $0 [release|debug]" >&2
  exit 1
fi

cd "$ROOT_DIR"

echo "Building MacCatCursor ($CONFIG)..."
swift build -c "$CONFIG"

BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"
EXECUTABLE_PATH="$BIN_DIR/MacCatCursor"
INFO_PLIST_PATH="$ROOT_DIR/Resources/Info.plist"

if [[ ! -f "$EXECUTABLE_PATH" ]]; then
  echo "Error: built executable not found at $EXECUTABLE_PATH" >&2
  exit 1
fi

if [[ ! -f "$INFO_PLIST_PATH" ]]; then
  echo "Error: Info.plist not found at $INFO_PLIST_PATH" >&2
  exit 1
fi

APP_BUNDLE="$ROOT_DIR/dist/MacCatCursor.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$EXECUTABLE_PATH" "$MACOS_DIR/MacCatCursor"
chmod +x "$MACOS_DIR/MacCatCursor"
cp "$INFO_PLIST_PATH" "$CONTENTS_DIR/Info.plist"
printf "APPL????" > "$CONTENTS_DIR/PkgInfo"

if command -v codesign >/dev/null 2>&1; then
  codesign --force --deep --sign - "$APP_BUNDLE" >/dev/null 2>&1 || true
fi

echo "Bundled successfully: $APP_BUNDLE"
