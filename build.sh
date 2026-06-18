#!/bin/bash
# Build Scurry.app from source using the Command Line Tools (no Xcode needed).
set -euo pipefail

APP="Scurry"
ROOT="$(cd "$(dirname "$0")" && pwd)"
OUT="$ROOT/$APP.app"
BIN="$OUT/Contents/MacOS/$APP"

echo "==> clean"
rm -rf "$OUT" "$ROOT/.build"
mkdir -p "$OUT/Contents/MacOS" "$OUT/Contents/Resources"
cp "$ROOT/Info.plist" "$OUT/Contents/Info.plist"
printf 'APPL????' > "$OUT/Contents/PkgInfo"

echo "==> compile"
swiftc -O -target arm64-apple-macos14.0 \
  -framework AppKit -framework SwiftUI -framework ApplicationServices \
  -o "$BIN" "$ROOT/Sources/"*.swift

echo "==> app icon (.icns)"
ICONSET="$ROOT/.build/$APP.iconset"
mkdir -p "$ICONSET"
if "$BIN" --export-iconset "$ICONSET" >/dev/null 2>&1 \
   && iconutil -c icns "$ICONSET" -o "$OUT/Contents/Resources/$APP.icns" >/dev/null 2>&1; then
  echo "   built $APP.icns"
else
  echo "   icns skipped"
fi
"$BIN" --export-icons "$ROOT/assets" >/dev/null 2>&1 || true

echo "==> sign (stable self-signed identity, so permissions persist across rebuilds)"
codesign --force --deep --sign "Scurry Self-Signed" "$OUT" >/dev/null 2>&1 \
  || codesign --force --deep --sign - "$OUT" >/dev/null 2>&1 \
  || echo "   sign skipped"

echo "==> done: $OUT"
