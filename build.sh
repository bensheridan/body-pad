#!/bin/bash
# Usage: ./build.sh [debug|release] [--no-run]
set -euo pipefail
cd "$(dirname "$0")"
CONFIG="${1:-debug}"

swift build -c "$CONFIG"
BIN="$(swift build -c "$CONFIG" --show-bin-path)/BodyPad"

APP="build/BodyPad.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN" "$APP/Contents/MacOS/BodyPad"
cp Resources/Info.plist "$APP/Contents/Info.plist"

# Sign with a stable identity so macOS remembers Camera/Accessibility grants across rebuilds.
IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | awk '/Apple Development/ {print $2; exit}' || true)"
if [ -n "$IDENTITY" ]; then
  echo "Signing with Apple Development identity $IDENTITY"
  codesign --force --sign "$IDENTITY" "$APP"
else
  echo "No Apple Development identity found - ad-hoc signing."
  echo "(Accessibility permission will need re-granting after each rebuild.)"
  codesign --force --sign - "$APP"
fi

echo "Built $APP"
if [ "${2:-}" != "--no-run" ]; then
  pkill -x BodyPad 2>/dev/null || true
  open "$APP"
fi
