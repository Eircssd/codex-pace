#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
sdk="${SDKROOT:-$(xcrun --sdk macosx --show-sdk-path)}"
xcrun clang -fobjc-arc -fblocks -mmacosx-version-min=26.0 -isysroot "$sdk" -framework Foundation -I Sources Sources/PaceCore.m Tests/CoreTests.m -o build/core-tests
./build/core-tests

xcrun clang -fobjc-arc -fblocks -mmacosx-version-min=26.0 -isysroot "$sdk" -framework Cocoa -I Sources Sources/PaceMenuBar.m Tests/MenuBarTests.m -o build/menubar-tests
./build/menubar-tests
