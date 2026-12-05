#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
ICONSET="$PWD/build/PhoneSnap.iconset"
mkdir -p "$ICONSET"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" Assets/PhoneSnap.png --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
    retina=$((size * 2))
    sips -z "$retina" "$retina" Assets/PhoneSnap.png --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
python3 scripts/pack-icon.py
