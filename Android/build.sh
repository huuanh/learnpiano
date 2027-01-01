#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
export JAVA_HOME="${JAVA_HOME:-/Applications/Android Studio.app/Contents/jbr/Contents/Home}"
export PATH="$JAVA_HOME/bin:$PATH"
bt="$ANDROID_HOME/build-tools/36.0.0"
jar="$ANDROID_HOME/platforms/android-36/android.jar"
ndk="${ANDROID_NDK_HOME:-$ANDROID_HOME/ndk/27.2.12479018}/toolchains/llvm/prebuilt/darwin-x86_64/bin"
out="$PWD/.cache/android"
mkdir -p "$out/assets" dist
if [[ ${1:-} != --reuse-assets ]]; then bash Android/export.sh; fi
[[ -s "$out/assets/grand.pcm" && -s "$out/assets/catalog.tsv" ]]
if ! awk -F '\t' 'NF != 9 || $9 <= 0 {bad=1} $5 == "Piano thầy Minh" {books++} END {exit bad || books != 69}' "$out/assets/catalog.tsv"; then
    echo "Outdated lesson data. Run bash Android/build.sh without --reuse-assets." >&2
    exit 1
fi
while IFS=$'\t' read -r id rest || [[ -n "$id" ]]; do
    [[ -s "$out/assets/$id.score" ]] || { echo "Missing $id.score. Rebuild without --reuse-assets." >&2; exit 1; }
done < "$out/assets/catalog.tsv"
clang++ -O2 -std=c++17 -IMobile Android/Check.cpp Mobile/Voices.cpp -o "$out/check"
"$out/check" "$out/assets/grand.pcm"
cp Mobile/Piano/{Credits,LICENSE}.txt "$out/assets/"
cp Songbook/README.md "$out/assets/songbook.md"
work=$(mktemp -d "$out/build.XXXXXXXX")
mkdir -p "$work"/{classes,res/drawable-nodpi}
cp -R Android/res/ "$work/res/"
cp Mobile/Assets.xcassets/AppIcon.appiconset/Piano.png "$work/res/drawable-nodpi/piano.png"
"$bt/aapt2" compile --dir "$work/res" -o "$work/res.zip"
"$bt/aapt2" link -I "$jar" --manifest Android/AndroidManifest.xml -A "$out/assets" -o "$work/base.apk" "$work/res.zip"
javac -source 8 -target 8 -Xlint:-options -encoding UTF-8 -bootclasspath "$jar:$bt/core-lambda-stubs.jar" -d "$work/classes" Android/src/*.java
"$bt/d8" --min-api 26 --lib "$jar" --output "$work" "$work"/classes/local/xiu/maypiano/*.class
for target in arm64-v8a:aarch64-linux-android armeabi-v7a:armv7a-linux-androideabi x86_64:x86_64-linux-android; do
    abi=${target%:*}
    mkdir -p "$work/lib/$abi"
    "$ndk/${target#*:}26-clang++" -std=c++17 -O3 -fPIC -shared -static-libstdc++ -IMobile -Wl,-z,max-page-size=16384 -Wl,--no-undefined -Wl,-s -ICore -ffp-contract=off Android/Audio.cpp Android/PracticeJNI.cpp Core/{Midi,Practice}.cpp Mobile/Voices.cpp -laaudio -landroid -o "$work/lib/$abi/libmay.so"
done
(cd "$work" && zip -q -r base.apk classes.dex lib)
"$bt/zipalign" -f -P 16 4 "$work/base.apk" "$work/aligned.apk"
key="$HOME/.android/debug.keystore"
if [[ ! -f "$key" ]]; then
    key="$out/debug.keystore"
    if [[ ! -f "$key" ]]; then
        keytool -genkeypair -keystore "$key" -storepass android -alias androiddebugkey -keypass android -dname "CN=Android Debug,O=Android,C=US" -keyalg RSA -keysize 2048 -validity 10000
    fi
fi
"$bt/apksigner" sign --ks "$key" --ks-key-alias androiddebugkey --ks-pass pass:android --key-pass pass:android --v4-signing-enabled false --out "$work/signed.apk" "$work/aligned.apk"
"$bt/apksigner" verify --verbose "$work/signed.apk"
"$bt/zipalign" -c -P 16 4 "$work/signed.apk"
cp "$work/signed.apk" dist/May-Piano-0.9.8-Android.apk
(cd dist && shasum -a 256 May-Piano-0.9.8-Android.apk > May-Piano-0.9.8-Android.sha256)
ls -lh dist/May-Piano-0.9.8-Android.apk
