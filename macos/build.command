#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source Tools/environment.sh
bash Tools/build-dependencies.command
swift build --product PostApp -c release --scratch-path "$PWD/.build/app-native" "${POST_SWIFT_OPTIONS[@]}"
bin=$(swift build --product PostApp -c release --scratch-path "$PWD/.build/app-native" "${POST_SWIFT_OPTIONS[@]}" --show-bin-path)
app="$PWD/dist/post.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/Licenses"
cp "$bin/PostApp" "$app/Contents/MacOS/PostApp"
cp macos/Info.plist "$app/Contents/Info.plist"
if [[ ! -f macos/Resources/PostIcon.icns ]]; then
  swift -sdk "$POST_SDK" Tools/make-icon.swift "$PWD/.build/PostIcon.iconset"
  python3 Tools/pack-icon.py "$PWD/.build/PostIcon.iconset" macos/Resources/PostIcon.icns
fi
cp macos/Resources/PostIcon.icns "$app/Contents/Resources/PostIcon.icns"
cp macos/Resources/PostWordmark.png "$app/Contents/Resources/PostWordmark.png"
cp macos/Resources/QueueIllustration.png "$app/Contents/Resources/QueueIllustration.png"
cp Vendor/libjpeg-turbo-3.2.1/LICENSE.md Vendor/libjpeg-turbo-3.2.1/README.ijg "$app/Contents/Resources/Licenses/"
cp THIRD_PARTY_NOTICES.md "$app/Contents/Resources/"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "Built: $app"
