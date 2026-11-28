#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
SAVER="$PWD/dist/Frontdrop.saver"
SDK_PATH="${FRONTDROP_SDK_PATH:-$(xcrun --show-sdk-path)}"
if [[ "$(xcrun --show-sdk-version)" == 27* ]] && [ -z "${FRONTDROP_SDK_PATH:-}" ] && [ -d /Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk ]; then
    SDK_PATH=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk
fi
mkdir -p "$SAVER/Contents/MacOS" "$SAVER/Contents/Resources"
swiftc -sdk "$SDK_PATH" -O -parse-as-library -swift-version 5 \
    -target "$(uname -m)-apple-macos14.0" -D FRONTDROP_SCREENSAVER \
    -emit-library -module-name FrontdropScreenSaver \
    Sources/Frontdrop/Models.swift Sources/Frontdrop/SceneRenderer.swift \
    Sources/Frontdrop/ScreenSaverConfiguration.swift \
    Sources/FrontdropScreenSaver/FrontdropScreenSaverView.swift \
    -o "$SAVER/Contents/MacOS/FrontdropScreenSaver"
cp Sources/Frontdrop/Resources/Scenes.metal Sources/Frontdrop/Resources/nature.png Sources/Frontdrop/Resources/anime.png "$SAVER/Contents/Resources/"
cp packaging/ScreenSaver-Info.plist "$SAVER/Contents/Info.plist"
# Keep both bundle versions synchronized with the app release.
for KEY in CFBundleShortVersionString CFBundleVersion; do
    VALUE="$(/usr/libexec/PlistBuddy -c "Print :$KEY" packaging/Info.plist)"
    /usr/libexec/PlistBuddy -c "Set :$KEY $VALUE" "$SAVER/Contents/Info.plist"
done
codesign --force --sign - "$SAVER"
codesign --verify --deep --strict "$SAVER"
printf 'Built %s\n' "$SAVER"
