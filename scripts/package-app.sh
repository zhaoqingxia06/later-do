#!/bin/zsh

set -euo pipefail

PROJECT_DIR="${0:A:h:h}"
BUILD_CONFIG="${1:-release}"
APP_DIR="$PROJECT_DIR/build/待会办.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"

cd "$PROJECT_DIR"
swift build -c "$BUILD_CONFIG"

EXECUTABLE="$PROJECT_DIR/.build/$BUILD_CONFIG/LaterDo"
if [[ ! -x "$EXECUTABLE" ]]; then
  echo "Build succeeded but executable was not found: $EXECUTABLE" >&2
  exit 1
fi

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR"
cp "$EXECUTABLE" "$MACOS_DIR/LaterDo"
cp "$PROJECT_DIR/Resources/Info.plist" "$CONTENTS_DIR/Info.plist"
chmod +x "$MACOS_DIR/LaterDo"

codesign --force --deep --sign - "$APP_DIR"

echo "$APP_DIR"
