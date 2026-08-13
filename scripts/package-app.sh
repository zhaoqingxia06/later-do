#!/bin/zsh

set -euo pipefail

PROJECT_DIR="${0:A:h:h}"
BUILD_CONFIG="${1:-release}"
APP_DIR="$PROJECT_DIR/build/待会办.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

cd "$PROJECT_DIR"
swift build -c "$BUILD_CONFIG"

mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"
cp "$PROJECT_DIR/.build/$BUILD_CONFIG/LaterDo" "$MACOS_DIR/LaterDo"
cp "$PROJECT_DIR/Resources/Info.plist" "$CONTENTS_DIR/Info.plist"
rm -rf "$APP_DIR/LaterDo_LaterDo.bundle"
rm -f \
  "$RESOURCES_DIR/DandelionPhoto.png" \
  "$RESOURCES_DIR/DandelionPuff.png" \
  "$RESOURCES_DIR/DandelionPuffV2.png" \
  "$RESOURCES_DIR/DandelionPuffHaloV2.png"
chmod +x "$MACOS_DIR/LaterDo"

codesign --force --deep --sign - "$APP_DIR"

echo "$APP_DIR"
