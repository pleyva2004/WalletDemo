#!/usr/bin/env bash
# Build + run this app on the iOS Simulator, entirely from the command line.
# Usage:  ./run.sh                 # auto-picks a simulator (prefers iPhone 17 Pro)
#         ./run.sh "iPhone Air"    # any installed simulator, by name
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCHEME="WalletDemo"
BUNDLE_ID="com.pablo.WalletDemo"
DERIVED="$PROJECT_DIR/build"
APP="$DERIVED/Build/Products/Debug-iphonesimulator/$SCHEME.app"
SHOT="$PROJECT_DIR/$SCHEME-screenshot.png"

# Choose a simulator: resolve by name to a UDID on the latest available runtime.
DEVICE_NAME="${1:-iPhone 17 Pro}"
DEVICE="$(xcrun simctl list devices available -j | python3 -c "
import json,sys
d=json.load(sys.stdin)
hits=[(rt,dev['udid']) for rt,devs in d['devices'].items() for dev in devs if dev['name']=='$DEVICE_NAME' and dev['isAvailable']]
hits.sort(reverse=True)
print(hits[0][1] if hits else '')
" 2>/dev/null)"
if [ -z "$DEVICE" ]; then
  DEVICE="$(xcrun simctl list devices available -j | python3 -c "
import json,sys
d=json.load(sys.stdin)
hits=[(rt,dev['udid'],dev['name']) for rt,devs in d['devices'].items() for dev in devs if 'iPhone' in dev['name'] and dev['isAvailable']]
hits.sort(reverse=True)
print(hits[0][1] if hits else '')
" 2>/dev/null)"
fi

echo ">> Regenerating project from project.yml (XcodeGen)"
xcodegen generate --spec "$PROJECT_DIR/project.yml" --project "$PROJECT_DIR" >/dev/null

# xcbeautify is optional — fall back to raw xcodebuild output when it isn't installed.
FORMAT="cat"; command -v xcbeautify >/dev/null && FORMAT="xcbeautify"

build_once() {
  xcodebuild \
    -project "$PROJECT_DIR/$SCHEME.xcodeproj" \
    -scheme "$SCHEME" \
    -configuration Debug \
    -destination 'generic/platform=iOS Simulator' \
    -derivedDataPath "$DERIVED" \
    build 2>&1 | "$FORMAT"
}

echo ">> Building $SCHEME (Debug, iOS Simulator)"
if ! build_once; then
  # The first build after a fresh Xcode install can fail with a transient
  # swift-plugin-server / macro "malformed response" error. Retrying clears it.
  echo ">> First build failed (likely a transient macro-plugin hiccup) — retrying once..."
  build_once
fi

echo ">> Booting simulator: $DEVICE"
xcrun simctl boot "$DEVICE" 2>/dev/null || true
xcrun simctl bootstatus "$DEVICE" -b
open -a Simulator

echo ">> Installing and launching $BUNDLE_ID"
xcrun simctl install "$DEVICE" "$APP"
xcrun simctl launch "$DEVICE" "$BUNDLE_ID"

echo ">> Capturing screenshot to: $SHOT"
sleep 3
xcrun simctl io "$DEVICE" screenshot "$SHOT"
echo ">> Done. $SCHEME is running on $DEVICE."
