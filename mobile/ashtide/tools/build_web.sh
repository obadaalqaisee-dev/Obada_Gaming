#!/bin/sh
# Builds the browser version into the website (assets/wrath). usage: tools/build_web.sh [godot binary]
# The project is copied first, because the browser needs its textures imported differently: one small WebP each instead of
# two graphics-card formats (335 MB becomes about 42). Needs Godot 4.7.2 and its web export templates.
set -e
cd "$(dirname "$0")/.."
G=${1:-godot}; OUT=$(cd ../.. && pwd)/assets/wrath; W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
tar c --exclude=./.godot --exclude=./build --exclude=./tests --exclude=./docs . | tar x -C "$W"
cd "$W"
# Textures inside the models have no import settings until the first import, so the project's defaults are changed as well.
sed -i 's/^"compress\/mode": 2,/"compress\/mode": 1,\n"process\/size_limit": 1024,/' project.godot
grep -rl --include='*.import' 'compress/mode=2' assets | xargs sed -i 's/^compress\/mode=2/compress\/mode=1/;s/^process\/size_limit=0/process\/size_limit=1024/'
mkdir -p build/web
"$G" --headless --import >import.log 2>&1 || { cat import.log; exit 1; }
"$G" --headless --export-release Web build/web/index.html >export.log 2>&1 || { cat export.log; exit 1; }
! grep -E 'SCRIPT ERROR|Parse Error' import.log export.log
mkdir -p "$OUT"
for f in build/web/index.*; do
	n=$(basename "$f" | sed 's/^index/wrath/')
	case $n in *.html | *.png) ;; *) cp "$f" "$OUT/$n" ;; esac
done
cd "$OUT"
# The page needs the sizes for its progress bar, and the stamp so that nobody gets an old pack from the browser's cache.
printf '// Written by mobile/ashtide/tools/build_web.sh\nwindow.WRATH_BUILD = { pack: %s, wasm: %s, stamp: "%s" };\n' \
	"$(wc -c <wrath.pck)" "$(wc -c <wrath.wasm)" "$(sha256sum wrath.pck | cut -c1-10)" >build.js
ls -l
