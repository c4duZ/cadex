#!/bin/bash
# docs/cadex-icon.png (3200 px) and the README's image, from docs/cadex-icon.svg (the owner's drawing,
# 2026-12-24, its tile in Cadex Night's grays). The tile takes 2730 px, as in the icon before it, so the app keeps its size in the Dock;
# web_icons.swift crops that same square. Run it, then `swift tools/design/web_icons.swift`.
# Needs rsvg-convert (brew install librsvg).
set -euo pipefail
cd "$(dirname "$0")/../.."
rsvg-convert -w 3083 -h 3083 --page-width 3200 --page-height 3200 --left 63 --top 65 docs/cadex-icon.svg -o docs/cadex-icon.png
sips -z 256 256 docs/cadex-icon.png --out docs/images/icon.png >/dev/null
