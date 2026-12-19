#!/bin/zsh
# Rebuilds packaging/AppIcon.icns from tools/icon.swift. build.sh copies it into the app.
set -euo pipefail
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
swiftc -O icon.swift -o "$tmp/icon"
set=$tmp/AppIcon.iconset
mkdir "$set"
for s in 16 32 128 256 512; do
  "$tmp/icon" $s "$set/icon_${s}x${s}.png"
  "$tmp/icon" $((s * 2)) "$set/icon_${s}x${s}@2x.png"
done
iconutil -c icns "$set" -o ../packaging/AppIcon.icns
echo "wrote packaging/AppIcon.icns"
