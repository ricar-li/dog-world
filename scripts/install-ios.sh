#!/bin/bash
# Builds the signed iOS app (Release) and installs it on a connected
# iPhone/iPad. Pass a device UDID to target a specific one.
set -euo pipefail
cd "$(dirname "$0")/.."

if [ -z "${DEVELOPER_DIR:-}" ] && [ -d "$HOME/Downloads/Xcode-beta.app" ]; then
    export DEVELOPER_DIR="$HOME/Downloads/Xcode-beta.app/Contents/Developer"
fi

xcodebuild -project DogWorld.xcodeproj -scheme "Dog World" -configuration Release \
    -destination "generic/platform=iOS" -derivedDataPath .build/ios \
    -allowProvisioningUpdates -quiet build

APP=".build/ios/Build/Products/Release-iphoneos/Dog World.app"

DEVICE="${1:-}"
if [ -z "$DEVICE" ]; then
    DEVICES_JSON=$(mktemp)
    xcrun simctl list devices --json >/dev/null 2>&1 || true
    xcrun devicectl list devices --json-output "$DEVICES_JSON" >/dev/null 2>&1 || true
    DEVICE=$(python3 -c '
import json, sys
try:
    devs = json.load(open(sys.argv[1]))["result"]["devices"]
except Exception:
    sys.exit(0)
phones = [d for d in devs
          if d.get("hardwareProperties", {}).get("reality") == "physical"
          and d.get("hardwareProperties", {}).get("deviceType") in ("iPhone", "iPad")]
phones.sort(key=lambda d: d.get("connectionProperties", {}).get("tunnelState") != "connected")
if phones: print(phones[0]["identifier"])
' "$DEVICES_JSON" 2>/dev/null || true)
    rm -f "$DEVICES_JSON"
fi

if [ -z "$DEVICE" ]; then
    echo "Built: $PWD/$APP"
    echo "No available iPhone/iPad found. Unlock and plug one in, then re-run,"
    echo "or pass a UDID: scripts/install-ios.sh <udid>"
    exit 1
fi

xcrun devicectl device install app --device "$DEVICE" "$APP"
echo "Installed Dog World on $DEVICE"
