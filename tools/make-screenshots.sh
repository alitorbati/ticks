#!/bin/zsh
# Regenerates website/images/*.png (light and dark) from the current Ticks.swift.
set -euo pipefail
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
sed 's/^@main$//' ../Ticks.swift > "$tmp/Ticks.swift"
swiftc -parse-as-library -module-name Screenshots "$tmp/Ticks.swift" screenshots.swift -o "$tmp/screenshots"
"$tmp/screenshots" ../website/images
