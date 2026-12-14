#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .cache dist
work=$(mktemp -d "$PWD/.cache/installer.XXXXXXXX")
payload="$work/payload"
app="$payload/May Piano.app"
mkdir -p "$payload" "$work/disk"
if [[ $# == 0 ]]; then
    bash build.sh --universal "$app"
else
    ditto "$1" "$app"
fi
codesign --verify --strict --all-architectures "$app"
for cpu in arm64 x86_64; do lipo "$app/Contents/MacOS/MayPiano" -verify_arch "$cpu"; done
diff -qr Songbook "$app/Contents/Resources/Songbook"
plist="$app/Contents/Info.plist"
version=$(plutil -extract CFBundleShortVersionString raw "$plist")
identifier=$(plutil -extract CFBundleIdentifier raw "$plist")
minimum=$(plutil -extract LSMinimumSystemVersion raw "$plist")
name="May-Piano-$version-Universal"

# Install only this .app in /Applications. Do not locate and update a
# different copy in a user's project, external disk or previous build.
pkgbuild --analyze --root "$payload" "$work/components.plist"
plutil -replace 0.BundleIsRelocatable -bool false "$work/components.plist"
plutil -replace 0.BundleHasStrictIdentifier -bool true "$work/components.plist"
plutil -replace 0.BundleIsVersionChecked -bool true "$work/components.plist"
pkgbuild --root "$payload" --install-location /Applications --identifier "$identifier.installer" \
    --version "$version" --component-plist "$work/components.plist" "$work/Piano.pkg"
cat > "$work/requirements.plist" <<PLIST
<plist version="1.0"><dict>
<key>os</key><array><string>$minimum</string></array>
<key>arch</key><array><string>arm64</string><string>x86_64</string></array>
</dict></plist>
PLIST
productbuild --synthesize --product "$work/requirements.plist" --package "$work/Piano.pkg" "$work/Distribution.xml"
sed -i '' "/<installer-gui-script/a\\
    <title>Mây Piano $version</title>
" "$work/Distribution.xml"
productbuild --distribution "$work/Distribution.xml" --package-path "$work" "$work/$name.pkg"
pkgutil --expand-full "$work/$name.pkg" "$work/expanded"
installed="$work/expanded/Piano.pkg/Payload/May Piano.app"
codesign --verify --strict --all-architectures "$installed"
diff -qr "$installed" "$app"
ditto "$app" "$work/disk/May Piano.app"
ln -s /Applications "$work/disk/Applications"
cp Packaging/Readme.txt "$work/disk/Hướng dẫn cài đặt.txt"
hdiutil create -volname "Mây Piano $version" -srcfolder "$work/disk" -fs HFS+ -format UDZO "$work/$name.dmg"
hdiutil verify "$work/$name.dmg"
cp "$work/$name.pkg" "$work/$name.dmg" dist/
(cd dist && shasum -a 256 "$name.pkg" "$name.dmg" > "$name.sha256" && shasum -a 256 -c "$name.sha256")
