#!/bin/zsh
# Builds Ticks.app (Apple Silicon + Intel) next to this script.
#
# Signing: uses the first "Developer ID Application" identity in your Keychain, or
# SIGN_IDENTITY if set. Without one, the app is signed ad hoc (fine for local use).
set -euo pipefail
cd "$(dirname "$0")"

APP=Ticks.app
VERSION=${VERSION:-$(cat VERSION)}
BUNDLE_ID=com.alitorbati.ticks
MIN_MACOS=14.0

rm -rf $APP build
mkdir -p $APP/Contents/MacOS build

for arch in arm64 x86_64; do
  swiftc -O -parse-as-library -target $arch-apple-macos$MIN_MACOS -o build/Ticks-$arch Ticks.swift
done
lipo -create build/Ticks-arm64 build/Ticks-x86_64 -output $APP/Contents/MacOS/Ticks
rm -rf build

cat > $APP/Contents/Info.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Ticks</string>
  <key>CFBundleDisplayName</key><string>Ticks</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleExecutable</key><string>Ticks</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>$MIN_MACOS</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST

IDENTITY=${SIGN_IDENTITY:-$(security find-identity -v -p codesigning | grep -m1 -o '"Developer ID Application: [^"]*"' | tr -d '"' || true)}
if [[ -n "$IDENTITY" ]]; then
  # Hardened runtime and a secure timestamp are required for notarization.
  codesign --force --options runtime --timestamp --sign "$IDENTITY" $APP
  echo "Signed with: $IDENTITY"
else
  codesign --force --options runtime --sign - $APP
  echo "No Developer ID found: signed ad hoc (local use only)"
fi
codesign --verify --strict $APP
echo "Built $PWD/$APP (version $VERSION, $(lipo -archs $APP/Contents/MacOS/Ticks))"
