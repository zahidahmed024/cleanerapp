#!/usr/bin/env bash
# Regenerates Assets/AppIcon.png (1024 px) and Assets/AppIcon.icns from scripts/render-icon.swift.
set -euo pipefail

cd "$(dirname "$0")/.."
mkdir -p Assets

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

swift scripts/render-icon.swift Assets/AppIcon.png

ICONSET="$WORK/AppIcon.iconset"
mkdir -p "$ICONSET"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" Assets/AppIcon.png --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
    sips -z $((size * 2)) $((size * 2)) Assets/AppIcon.png --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done

iconutil -c icns "$ICONSET" -o Assets/AppIcon.icns
echo "Wrote Assets/AppIcon.icns"
