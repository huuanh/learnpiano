#!/bin/bash
set -eu
cd "$(dirname "$0")/../.."
export JAVA_HOME="${JAVA_HOME:-/Applications/Android Studio.app/Contents/jbr/Contents/Home}"
sdk="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
export PATH="$JAVA_HOME/bin:$sdk/platform-tools:$PATH"
: "${ANDROID_SERIAL:?Select a running Android emulator}"
[[ "$ANDROID_SERIAL" == emulator-* ]]
apk=${1:-dist/May-Piano-0.9.8-Android.apk}
tmp=$(mktemp -d .cache/android-test.XXXXXX)
remote=/data/local/tmp/may-$(basename "$tmp")
javac -source 8 -target 8 -Xlint:-options -encoding UTF-8 -classpath "$sdk/platforms/android-36/android.jar" -d "$tmp" Tests/AndroidCore/Check.java Android/src/{PracticeCore,Lesson,Score,PreviewPlayer}.java
"$sdk/build-tools/36.0.0/d8" --min-api 26 --lib "$sdk/platforms/android-36/android.jar" --output "$tmp/check.jar" "$tmp"/local/xiu/maypiano/*.class
abi=$(adb shell getprop ro.product.cpu.abi | tr -d '\r')
unzip -p "$apk" "lib/$abi/libmay.so" >"$tmp/libmay.so"
adb shell mkdir "$remote"
adb push "$tmp/check.jar" "$tmp/libmay.so" "$apk" "$remote/"
adb shell "cd '$remote' && chmod 444 check.jar && dalvikvm -Djava.library.path='$remote' -cp check.jar local.xiu.maypiano.Check '$(basename "$apk")'"
