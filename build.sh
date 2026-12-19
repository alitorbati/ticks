#!/bin/zsh
# Builds Parallel.app (Apple Silicon + Intel) next to this script.
#
# Signing: local builds are signed ad hoc, which needs no Keychain access (no password
# prompts). Set RELEASE=1 (release.sh does) to sign with the Developer ID instead:
# SIGN_IDENTITY if set, otherwise the first "Developer ID Application" identity found.
set -euo pipefail
cd "$(dirname "$0")"

APP=Parallel.app
VERSION=${VERSION:-$(cat VERSION)}
BUNDLE_ID=com.alitorbati.parallel
MIN_MACOS=14.0

rm -rf $APP build

# Sparkle (auto-updates): downloaded once into vendor/, linked, and bundled in the app.
tools/fetch-sparkle.sh
SPARKLE=vendor/Sparkle-2.11.0
FEED_URL=https://alitorbati.github.io/parallel/appcast.xml
PUBLIC_ED_KEY=ssHrydTL1Ks7ia3euI+/b+VUTWgDTh7kVyxDva4YONY=   # private half: login Keychain, account "parallel"
mkdir -p $APP/Contents/MacOS $APP/Contents/Resources $APP/Contents/Frameworks build

for arch in arm64 x86_64; do
  swiftc -O -parse-as-library -target $arch-apple-macos$MIN_MACOS -o build/Parallel-$arch \
    -F $SPARKLE -framework Sparkle -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
    Parallel.swift
done
lipo -create build/Parallel-arm64 build/Parallel-x86_64 -output $APP/Contents/MacOS/Parallel
rm -rf build
cp packaging/AppIcon.icns $APP/Contents/Resources/   # made by tools/make-icon.sh
ditto $SPARKLE/Sparkle.framework $APP/Contents/Frameworks/Sparkle.framework
# The XPC services are only for sandboxed apps; Parallel isn't sandboxed.
rm -rf $APP/Contents/Frameworks/Sparkle.framework/Versions/B/XPCServices $APP/Contents/Frameworks/Sparkle.framework/XPCServices

cat > $APP/Contents/Info.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Parallel</string>
  <key>CFBundleDisplayName</key><string>Parallel</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleExecutable</key><string>Parallel</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>$MIN_MACOS</string>
  <key>LSUIElement</key><true/>
  <key>SUFeedURL</key><string>$FEED_URL</string>
  <key>SUPublicEDKey</key><string>$PUBLIC_ED_KEY</string>
  <key>SUEnableAutomaticChecks</key><true/>
  <key>SUAllowsAutomaticUpdates</key><true/>
</dict></plist>
PLIST

IDENTITY=""
if [[ "${RELEASE:-0}" == 1 ]]; then
  IDENTITY=${SIGN_IDENTITY:-$(security find-identity -v -p codesigning | grep -m1 -o '"Developer ID Application: [^"]*"' | tr -d '"' || true)}
  [[ -n "$IDENTITY" ]] || { echo "RELEASE=1 but no Developer ID Application identity found." >&2; exit 1; }
fi
# Sign inside out: Sparkle's helpers, the framework, then the app. Hardened runtime and a
# secure timestamp are required for notarization.
if [[ -n "$IDENTITY" ]]; then
  sign() { codesign --force --options runtime --timestamp --sign "$IDENTITY" "$@"; }
else
  # No hardened runtime for ad hoc builds: its library validation would refuse to load
  # the bundled Sparkle framework, since ad hoc signatures have no Team ID.
  sign() { codesign --force --sign - "$@"; }
fi
FW=$APP/Contents/Frameworks/Sparkle.framework
sign $FW/Versions/B/Autoupdate
sign $FW/Versions/B/Updater.app
sign $FW
sign $APP
echo "Signed with: ${IDENTITY:-ad hoc (local build)}"
codesign --verify --strict $APP
echo "Built $PWD/$APP (version $VERSION, $(lipo -archs $APP/Contents/MacOS/Parallel))"
