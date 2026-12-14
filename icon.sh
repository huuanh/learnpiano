#!/bin/bash
set -eu
cd "$(dirname "$0")"
"May Piano.app/Contents/MacOS/MayPiano" --preview
mkdir -p .cache/MayPiano.iconset
for n in 16 32 128 256 512; do
  sips -z "$n" "$n" Design/Mark.png --out ".cache/MayPiano.iconset/icon_${n}x${n}.png" > /dev/null
  sips -z "$((2*n))" "$((2*n))" Design/Mark.png --out ".cache/MayPiano.iconset/icon_${n}x${n}@2x.png" > /dev/null
done
iconutil -c icns .cache/MayPiano.iconset -o Design/MayPiano.icns
