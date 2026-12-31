#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
sdk="${SDKROOT:-$(xcrun --sdk macosx --show-sdk-path)}"
sdk_version=$(xcrun --sdk macosx --show-sdk-version)
if (( ${sdk_version%%.*} < 26 )); then echo '需要 macOS 26+ SDK。请安装/选择较新的 Xcode 或 Command Line Tools。' >&2; exit 1; fi
mkdir -p build
app="build/Codex Pace.app"
# Build staging first; only replace this project's known build output.
stage=$(mktemp -d "$(pwd)/build/stage.XXXXXX")
trap 'rm -rf "$stage"' EXIT
mkdir -p "$stage/Codex Pace.app/Contents/MacOS"
cp Info.plist "$stage/Codex Pace.app/Contents/Info.plist"
mkdir -p "$stage/Codex Pace.app/Contents/Resources"
cp Assets/AppIcon.icns "$stage/Codex Pace.app/Contents/Resources/AppIcon.icns"
flags=()
for arch in ${ARCHES:-$(uname -m)}; do flags+=( -arch "$arch" ); done
xcrun clang -O2 -Wall -Wextra -Wno-unused-parameter -fobjc-arc -fblocks -mmacosx-version-min=26.0 -isysroot "$sdk" "${flags[@]}" -framework Cocoa -framework ServiceManagement Sources/main.m Sources/PaceCore.m Sources/PaceMenuBar.m -o "$stage/Codex Pace.app/Contents/MacOS/CodexPace"
/usr/bin/codesign --force --sign - "$stage/Codex Pace.app"
/usr/bin/codesign --verify --deep --strict "$stage/Codex Pace.app"
if [[ -e "$app" ]]; then rm -rf "$app"; fi
mv "$stage/Codex Pace.app" "$app"
echo "Built $app"
