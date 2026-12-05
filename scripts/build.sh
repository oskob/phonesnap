#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
export CLANG_MODULE_CACHE_PATH="$PWD/.build/ModuleCache"
export SWIFTPM_MODULECACHE_OVERRIDE="$PWD/.build/ModuleCache"
swift build --disable-sandbox --build-system native -Xswiftc -disable-sandbox -c release
APP="$PWD/build/PhoneSnap.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/PhoneSnap "$APP/Contents/MacOS/PhoneSnap"
./scripts/build-icon.sh
cp Assets/PhoneSnap.icns "$APP/Contents/Resources/PhoneSnap.icns"
cp Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - --identifier se.phonesnap.app "$APP"
printf '\nBuilt: %s\n' "$APP"
