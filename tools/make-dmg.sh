#!/bin/zsh
# Packs an app into a disk image whose window shows the app, an arrow, and an
# Applications shortcut. Usage: tools/make-dmg.sh Parallel.app dist/Parallel.dmg
# Needs create-dmg (brew install create-dmg). The first run asks to let the terminal
# control Finder, which create-dmg uses to arrange the window.
set -euo pipefail
app=${1:A}
out=${2:A}
here=${0:A:h}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Window background at 1x and 2x, combined so Retina screens get the sharp one.
swiftc -O "$here/dmg-background.swift" -o "$tmp/bg"
"$tmp/bg" 1 "$tmp/bg.png"
"$tmp/bg" 2 "$tmp/bg@2x.png"
tiffutil -cathidpicheck "$tmp/bg.png" "$tmp/bg@2x.png" -out "$tmp/background.tiff" 2>/dev/null

mkdir "$tmp/src"
cp -R "$app" "$tmp/src/"
rm -f "$out"
create-dmg \
  --volname "Parallel" \
  --volicon "$here/../packaging/AppIcon.icns" \
  --background "$tmp/background.tiff" \
  --window-pos 200 160 \
  --window-size 600 400 \
  --icon-size 128 \
  --text-size 13 \
  --icon "${app:t}" 150 210 \
  --hide-extension "${app:t}" \
  --app-drop-link 450 210 \
  --no-internet-enable \
  "$out" "$tmp/src" >/dev/null
echo "wrote $out"
