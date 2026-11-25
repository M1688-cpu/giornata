#!/bin/sh
# Build poster.html from src/, render it, export the two JPEGs, print the seam check.
# usage: sh render.sh            (run from anywhere)
set -e
cd "$(dirname "$0")"
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
TMP="${TMPDIR:-/tmp}/giornata-cover-$$"
mkdir -p "$TMP"

python3 -I src/build.py src/poster.src.html poster.html src/monet-1000.jpg lib/p5.min.js fonts

URL="file://$PWD/poster.html"
FLAGS="--headless=new --disable-gpu --hide-scrollbars --allow-file-access-from-files --virtual-time-budget=20000 --window-size=1280,640"
"$CHROME" $FLAGS --force-device-scale-factor=2 --screenshot="$TMP/cover@2x.png" "$URL" >/dev/null 2>&1

sips -s format jpeg -s formatOptions 90 "$TMP/cover@2x.png" --out giornata-social-preview@2x.jpg >/dev/null
sips -Z 1280 "$TMP/cover@2x.png" --out "$TMP/cover.png" >/dev/null
sips -s format jpeg -s formatOptions 90 "$TMP/cover.png" --out giornata-social-preview.jpg >/dev/null
rm -rf "$TMP"

# The page measures the ink box of the type and the nearest pixel outside today's patch.
"$CHROME" $FLAGS --dump-dom "$URL" 2>/dev/null | sed -n 's/.*<div id="check">\([^<]*\)<\/div>.*/\1/p'
ls -l giornata-social-preview.jpg giornata-social-preview@2x.jpg | awk '{print $5, $9}'
