#!/bin/zsh
# Builds, signs and notarizes a release as a disk image, adds it to the update feed
# (website/appcast.xml), and updates the Homebrew cask.
#
#   ./release.sh            # uses the version in VERSION
#
# Optional release notes, shown in the app's update window: packaging/notes/<version>.html
#
# Needs a "Developer ID Application" certificate and the Sparkle update key (account
# "parallel") in your Keychain, create-dmg (brew install create-dmg), and notarization
# credentials stored with:
#   xcrun notarytool store-credentials ticks-notary --apple-id <email> --team-id <TEAM ID>
# Nothing is published: it prints the commands to publish at the end.
set -euo pipefail
cd "$(dirname "$0")"

VERSION=$(cat VERSION)
NOTARY_PROFILE=${NOTARY_PROFILE:-ticks-notary}
TAP_DIR=${TAP_DIR:-../homebrew-tap}
DMG=dist/Parallel-$VERSION.dmg
URL=https://github.com/alitorbati/parallel/releases/download/v$VERSION/Parallel-$VERSION.dmg
SPARKLE_BIN=vendor/Sparkle-2.11.0/bin
NOTES=packaging/notes/$VERSION.html

if ! security find-identity -v -p codesigning | grep -q "Developer ID Application"; then
  echo "No Developer ID Application certificate found in your Keychain." >&2
  exit 1
fi
IDENTITY=$(security find-identity -v -p codesigning | grep -m1 -o '"Developer ID Application: [^"]*"' | tr -d '"')
if grep -q "<sparkle:version>$VERSION</sparkle:version>" website/appcast.xml 2>/dev/null; then
  echo "$VERSION is already in website/appcast.xml; bump VERSION first." >&2
  exit 1
fi

RELEASE=1 ./build.sh
rm -rf dist && mkdir dist

# 1. Notarize the app and staple the ticket to it, so it opens offline once installed.
echo "Notarizing the app (usually a few minutes)..."
ditto -c -k --keepParent Parallel.app dist/app.zip
xcrun notarytool submit dist/app.zip --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple Parallel.app
rm dist/app.zip
spctl --assess --type execute --verbose Parallel.app

# 2. Pack it into the disk image (app, arrow, Applications), then sign and notarize that.
tools/make-dmg.sh Parallel.app $DMG
codesign --force --timestamp --sign "$IDENTITY" $DMG
echo "Notarizing the disk image..."
xcrun notarytool submit $DMG --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple $DMG
spctl --assess --type open --context context:primary-signature --verbose $DMG

# Same file under a fixed name, for the website's download button
# (.../releases/latest/download/Parallel.dmg).
cp $DMG dist/Parallel.dmg

# 3. Update feed: sign the disk image with the Sparkle key and add it to the appcast.
SIGNED=$($SPARKLE_BIN/sign_update --account parallel $DMG)
if [[ -f $NOTES ]]; then
  tools/appcast.py $VERSION $URL "$SIGNED" $NOTES
else
  tools/appcast.py $VERSION $URL "$SIGNED"
fi

# 4. Homebrew cask.
SHA=$(shasum -a 256 $DMG | cut -d' ' -f1)
mkdir -p $TAP_DIR/Casks
sed -e "s/__VERSION__/$VERSION/" -e "s/__SHA256__/$SHA/" packaging/parallel.rb > $TAP_DIR/Casks/parallel.rb

echo
echo "Release ready: $DMG"
echo "Feed updated:  website/appcast.xml (not yet published)"
echo "Cask updated:  $TAP_DIR/Casks/parallel.rb"
echo
echo "To publish, in this order (the feed last, so updates only appear once the files exist):"
echo "  git tag v$VERSION && git push origin v$VERSION"
echo "  gh release create v$VERSION $DMG dist/Parallel.dmg --title \"Parallel $VERSION\" --generate-notes"
echo "  (cd $TAP_DIR && git add -A && git commit -m \"parallel $VERSION\" && git push)"
echo "  git add website/appcast.xml && git commit -m \"Update feed: $VERSION\" && git push"
