#!/bin/zsh
# Regenerates website/images/*.png (light and dark) from the current Parallel.swift.
set -euo pipefail
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
sed 's/^@main$//' ../Parallel.swift > "$tmp/Parallel.swift"
swiftc -parse-as-library -module-name Screenshots "$tmp/Parallel.swift" screenshots.swift -o "$tmp/screenshots"
"$tmp/screenshots" ../website/images
