#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG="${1:-release}"
BUNDLE_ID="com.maccatcursor.app"
IDENTITY="${IDENTITY:-}"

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

PLIST_BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$INFO_PLIST_PATH")"
if [[ "$PLIST_BUNDLE_ID" != "$BUNDLE_ID" ]]; then
  echo "Error: Expected CFBundleIdentifier '$BUNDLE_ID' in Info.plist, got '$PLIST_BUNDLE_ID'" >&2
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

if ! command -v codesign >/dev/null 2>&1; then
  echo "Error: codesign tool not found." >&2
  exit 1
fi

if [[ -n "$IDENTITY" ]]; then
  echo "Signing $APP_BUNDLE with fixed identity: $IDENTITY (Bundle ID: $BUNDLE_ID)..."
  codesign --force --deep --sign "$IDENTITY" "$APP_BUNDLE"
else
  echo "Note: IDENTITY is not set; using ad-hoc signature (-)."
  echo "      ad-hoc signatures change CDHash on every rebuild, which resets macOS TCC Input Monitoring permission."
  echo "      To keep TCC permissions across rebuilds:"
  echo "        1. Open Keychain Access (钥匙串访问) -> 证书助理 -> 创建证书…"
  echo "        2. Name: MacCatCursor Dev | Identity Type: Self-Signed Root | Certificate Type: Code Signing"
  echo "        3. Re-run: IDENTITY=\"MacCatCursor Dev\" ./scripts/bundle-app.sh"
  codesign --force --deep --sign - "$APP_BUNDLE"
fi

echo "Verifying code signature..."
codesign --verify --deep --strict "$APP_BUNDLE"

echo "Bundled & verified successfully: $APP_BUNDLE ($BUNDLE_ID)"
