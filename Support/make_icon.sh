#!/bin/bash
# make_icon.swift の図柄から Support/AppIcon.icns を作り直す。図柄を変えたときだけ実行する。
set -euo pipefail
cd "$(dirname "$0")"
WORK="$(mktemp -d)"
SET="$WORK/AppIcon.iconset"
mkdir -p "$SET"
swift make_icon.swift "$WORK/icon.png"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" "$WORK/icon.png" --out "$SET/icon_${size}x${size}.png" >/dev/null
    double=$((size * 2))
    sips -z "$double" "$double" "$WORK/icon.png" --out "$SET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$SET" -o AppIcon.icns
cp "$WORK/icon.png" AppIcon.png
rm -rf "$WORK"
echo "作成: $(pwd)/AppIcon.icns"
