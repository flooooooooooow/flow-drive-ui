#!/bin/sh
# Renders every HUD layout and widget (tests/hud/hud_gallery.flow) and writes PNG files to
# docs/media/hud/layouts and docs/media/hud/widgets. Needs python3 for the conversion.
cd "$(dirname "$0")/.." || exit 1
mkdir -p build/hud_gallery/layouts build/hud_gallery/widgets docs/media/hud/layouts docs/media/hud/widgets
flow run tests/hud/hud_gallery.flow 2>&1 | grep -E "rror|Exit code"
for k in layouts widgets; do
    for f in build/hud_gallery/$k/*.ppm; do
        n=$(basename "$f" .ppm)
        python3 tools/hud_png.py "$f" "docs/media/hud/$k/$n.png" > /dev/null
    done
    rm -f build/hud_gallery/$k/*.ppm
done
ls docs/media/hud/layouts docs/media/hud/widgets | head -60
