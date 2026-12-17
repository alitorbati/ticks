#!/bin/zsh
# Builds TeamClock.app next to this script.
set -e
cd "$(dirname "$0")"
APP=TeamClock.app
rm -rf $APP
mkdir -p $APP/Contents/MacOS
swiftc -O -parse-as-library -o $APP/Contents/MacOS/TeamClock TeamClock.swift
cat > $APP/Contents/Info.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>TeamClock</string>
  <key>CFBundleIdentifier</key><string>local.teamclock</string>
  <key>CFBundleExecutable</key><string>TeamClock</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force --sign - $APP
echo "Built $PWD/$APP"
