#!/bin/zsh
# Regenerates website/images/*.png (light and dark) from the current Parallel.swift.
set -euo pipefail
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
sed 's/^@main$//' ../Parallel.swift > "$tmp/Parallel.swift"
../tools/fetch-sparkle.sh
sparkle=$PWD/../vendor/Sparkle-2.11.0
swiftc -parse-as-library -module-name Screenshots -F "$sparkle" -framework Sparkle -Xlinker -rpath -Xlinker "$sparkle" \
  "$tmp/Parallel.swift" screenshots.swift -o "$tmp/screenshots"
"$tmp/screenshots" ../website/images
