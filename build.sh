#!/bin/bash
set -eu
cd "$(dirname "$0")"
bundle=${2:-"May Piano.app"}
app="$bundle/Contents"
mkdir -p "$app/MacOS" "$app/Resources" .cache
targets=(arm64)
if [[ ${1:-} == --universal ]]; then targets=(x86_64 arm64); fi
objects=$(mktemp -d .cache/build.XXXXXXXX)
slices=()
for cpu in "${targets[@]}"; do
    target="$cpu-apple-macos14"
    echo "Building Mây Piano ($cpu)"
    grand_target="$target" grand_object="$objects/Grand-$cpu.o" source ./compile-grand.sh
    swiftc "${grand_flags[@]}" -module-cache-path .cache -target "$target" -swift-version 5 -parse-as-library Sources/*.swift -o "$objects/MayPiano-$cpu"
    slices+=("$objects/MayPiano-$cpu")
done
lipo -create "${slices[@]}" -output "$app/MacOS/MayPiano"
cat > "$app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIconFile</key><string>MayPiano.icns</string>
<key>CFBundleName</key><string>Mây Piano</string>
<key>CFBundleExecutable</key><string>MayPiano</string>
<key>CFBundleIdentifier</key><string>local.xiu.MayPiano</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.9.8</string>
<key>CFBundleVersion</key><string>24</string>
<key>NSHighResolutionCapable</key><true/>
<key>LSMinimumSystemVersion</key><string>14.0</string>
</dict></plist>
PLIST
if [ -f Design/MayPiano.icns ]; then cp Design/MayPiano.icns "$app/Resources/"; fi
mkdir -p "$app/Resources/Songbook"
# Drop retired songbook arrangements from incremental app builds.
for midi in "$app/Resources/Songbook"/trinh-*.mid; do
    if [[ -f "$midi" && ! -f "Songbook/${midi##*/}" ]]; then
        unlink "$midi"
    fi
done
cp Songbook/*.mid Songbook/Trinh.tsv Songbook/HappyNewYear.tsv Songbook/README.md "$app/Resources/Songbook/"
ditto PianoThayMinh "$app/Resources/PianoThayMinh"
codesign -s - --force "$bundle"
codesign --verify --strict --all-architectures "$bundle"
