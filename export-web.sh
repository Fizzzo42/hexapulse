#!/usr/bin/env bash
# Web export (single-threaded, no COOP/COEP needed). Keeps the licensed GDAI MCP addon out of the build:
# the preset excludes addons/* and the plugin's runtime autoload is dropped from project.godot just for the export.
set -euo pipefail
cd "$(dirname "$0")"
cp project.godot /tmp/project.godot.bak
trap 'cp /tmp/project.godot.bak project.godot' EXIT
sed -i '/^GDAIMCPRuntime=/d; /^enabled=PackedStringArray("res:\/\/addons\/gdai-mcp-plugin-godot/d' project.godot
rm -rf build/web && mkdir -p build/web && touch build/.gdignore
godot --headless --path . --export-release "Web" build/web/index.html 2>&1 | grep -vE '^\[|^$|DONE' || true
# voice lines (5 MB) stay out of the pck; the game fetches them lazily from ./voice/ (see game/flamer.gd)
mkdir -p build/web/voice && cp voice/*.ogg build/web/voice/
echo "voice: $(ls build/web/voice | wc -l) files, $(du -sh build/web/voice | cut -f1)"
ls -la build/web
if grep -qa "gdai" build/web/index.pck; then echo "ERROR: addon leaked into pck"; exit 1; else echo "OK: no GDAI addon in pck"; fi
