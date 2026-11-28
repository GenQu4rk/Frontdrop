#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [ "$#" -ne 1 ]; then printf 'Usage: %s path/to/a/short-test-video.mp4\n' "$0"; exit 2; fi
mkdir -p .build
swiftc -swift-version 5 -parse-as-library Sources/Frontdrop/Models.swift \
    Sources/Frontdrop/ScreenSaverConfiguration.swift Sources/Frontdrop/ScreenSaverInstaller.swift \
    Tests/FrontdropTests/ScreenSaverTests.swift -o .build/screensaver-tests
.build/screensaver-tests "$PWD/dist/Frontdrop.saver" "$1"
for SCENE in 0 1 2 3 4 5 6 7; do
    .build/screensaver-tests "$PWD/dist/Frontdrop.saver" "$1" "$SCENE"
done
