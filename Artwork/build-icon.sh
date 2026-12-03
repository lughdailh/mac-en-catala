#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
mkdir "$work/AppIcon.iconset"
for n in 16 32 128 256 512; do
  sips -z "$n" "$n" AppIcon.png --out "$work/AppIcon.iconset/icon_${n}x${n}.png" >/dev/null
  sips -z "$((2*n))" "$((2*n))" AppIcon.png --out "$work/AppIcon.iconset/icon_${n}x${n}@2x.png" >/dev/null
done
iconutil -c icns -o ../Resources/AppIcon.icns "$work/AppIcon.iconset"
