#!/bin/zsh
# Builds build/Ragstone.app with Apple's compiler and nothing else. Uses no network.
# Signs with the first code-signing identity in your keychain, or ad hoc if there is none.
# Set SIGN_ID to choose another ("-" means ad hoc).
set -euo pipefail
cd "${0:A:h}"
app=build/Ragstone.app
id=${SIGN_ID:-$(security find-identity -v -p codesigning | awk '/^ *1\)/ {print $2}')}
rm -rf $app
mkdir -p $app/Contents/MacOS $app/Contents/Resources
cp -R Resources/Themes $app/Contents/Resources/
cp Resources/Ragstone.icns $app/Contents/Resources/
cp Resources/Info.plist $app/Contents/Info.plist
xcrun swiftc -O -whole-module-optimization -swift-version 5 -gnone \
  -target $(uname -m)-apple-macos15.0 -module-name Ragstone \
  -Xlinker -dead_strip -Xlinker -x \
  Sources/main.swift Sources/Core/*.swift Sources/Shared/*.swift Sources/App/*.swift -o $app/Contents/MacOS/Ragstone
codesign --force --options runtime --timestamp=none \
  --entitlements Resources/Ragstone.entitlements --sign "${id:--}" $app
codesign --verify --strict $app
echo "Built $PWD/$app"
