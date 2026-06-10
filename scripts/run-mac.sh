#!/bin/bash
# Builds and launches the macOS app. Uses Xcode-beta if present (macOS 27 SDK).
set -euo pipefail
cd "$(dirname "$0")/.."

if [ -z "${DEVELOPER_DIR:-}" ] && [ -d "$HOME/Downloads/Xcode-beta.app" ]; then
    export DEVELOPER_DIR="$HOME/Downloads/Xcode-beta.app/Contents/Developer"
fi

xcodebuild -project DogWorld.xcodeproj -scheme "Dog World" -configuration Debug \
    -destination "platform=macOS" -derivedDataPath .build/xcode -quiet build

APP=".build/xcode/Build/Products/Debug/Dog World.app"
open "$APP"
echo "Launched $APP"
