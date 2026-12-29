#!/bin/bash
# Builds "Rama Northpoint Pomodoro.app" (macOS 13+, Xcode command line tools required).
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="Rama Northpoint Pomodoro"
EXEC="RamaPomodoro"
BUNDLE_ID="com.ramapomodoroapp.rama"
OUT_DIR="build"
APP="$OUT_DIR/$APP_NAME.app"

echo "==> Compiling (release)"
swift build -c release

echo "==> Assembling bundle"
rm -rf "$OUT_DIR"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp ".build/release/$EXEC" "$APP/Contents/MacOS/$EXEC"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

echo "==> Code signing (ad-hoc)"
codesign --force --deep --sign - --identifier "$BUNDLE_ID" "$APP"

echo "==> Zipping"
ditto -c -k --keepParent "$APP" "$OUT_DIR/$APP_NAME.zip"

echo "Done: $APP"
echo "Zip:  $OUT_DIR/$APP_NAME.zip"
