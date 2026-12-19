#!/bin/zsh
# Downloads the Sparkle update framework (pinned version, checksum-verified) into
# vendor/. build.sh runs this when vendor/ is missing; vendor/ is not committed.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=2.11.0
SHA256=34940e60a4f8a0b1c3bcbb8a6ecc15a0708b55d0b667e9a3bfc732df354bb89e
DEST=vendor/Sparkle-$VERSION

[[ -d $DEST/Sparkle.framework ]] && exit 0
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
curl -sSfL -o "$tmp/sparkle.tar.xz" \
  "https://github.com/sparkle-project/Sparkle/releases/download/$VERSION/Sparkle-$VERSION.tar.xz"
echo "$SHA256  $tmp/sparkle.tar.xz" | shasum -a 256 -c - >/dev/null
mkdir -p "$DEST"
tar -xJf "$tmp/sparkle.tar.xz" -C "$DEST" Sparkle.framework bin LICENSE
echo "Sparkle $VERSION in $DEST"
