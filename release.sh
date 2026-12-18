#!/bin/zsh
# Builds, signs, notarizes and zips a release, then updates the Homebrew cask.
#
#   ./release.sh            # uses the version in VERSION
#
# Needs a "Developer ID Application" certificate in your Keychain and notarization
# credentials stored with:
#   xcrun notarytool store-credentials ticks-notary --apple-id <email> --team-id <TEAM ID>
# Nothing is published: it prints the commands to publish at the end.
set -euo pipefail
cd "$(dirname "$0")"

VERSION=$(cat VERSION)
NOTARY_PROFILE=${NOTARY_PROFILE:-ticks-notary}
TAP_DIR=${TAP_DIR:-../homebrew-tap}
ZIP=dist/Parallel-$VERSION.zip

if ! security find-identity -v -p codesigning | grep -q "Developer ID Application"; then
  echo "No Developer ID Application certificate found in your Keychain." >&2
  exit 1
fi

RELEASE=1 ./build.sh
rm -rf dist && mkdir dist

echo "Submitting to Apple for notarization (usually a few minutes)..."
ditto -c -k --keepParent Parallel.app $ZIP
xcrun notarytool submit $ZIP --keychain-profile "$NOTARY_PROFILE" --wait

# Attach the notarization ticket to the app so it opens offline, then re-zip.
xcrun stapler staple Parallel.app
rm $ZIP && ditto -c -k --keepParent Parallel.app $ZIP
spctl --assess --type execute --verbose Parallel.app

# Same file under a fixed name, so the website can link to .../releases/latest/download/Parallel.zip
cp $ZIP dist/Parallel.zip

SHA=$(shasum -a 256 $ZIP | cut -d' ' -f1)
mkdir -p $TAP_DIR/Casks
sed -e "s/__VERSION__/$VERSION/" -e "s/__SHA256__/$SHA/" packaging/parallel.rb > $TAP_DIR/Casks/parallel.rb

echo
echo "Release ready: $ZIP"
echo "Cask updated:  $TAP_DIR/Casks/parallel.rb"
echo
echo "To publish:"
echo "  git tag v$VERSION && git push origin v$VERSION"
echo "  gh release create v$VERSION $ZIP dist/Parallel.zip --title \"Parallel $VERSION\" --generate-notes"
echo "  (cd $TAP_DIR && git add -A && git commit -m \"parallel $VERSION\" && git push)"
