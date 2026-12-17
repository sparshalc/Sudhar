#!/bin/bash
# Builds dist/Sudhar.app.
#
# Set CODESIGN_IDENTITY to the name of a signing certificate to sign with it.
# Without one the app is signed ad hoc, which is fine for use on this Mac.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/env.sh

swift build -c release --product Sudhar
binary="$(swift build -c release --show-bin-path)/Sudhar"

app=dist/Sudhar.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$binary" "$app/Contents/MacOS/Sudhar"
cp Resources/Info.plist "$app/Contents/Info.plist"
cp Resources/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"

codesign --force --options runtime --sign "${CODESIGN_IDENTITY:--}" "$app"
codesign --verify --strict "$app"
echo "Built $app"
