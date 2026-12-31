#!/bin/bash
set -eu
cd "$(dirname "$0")/../.."
mkdir -p .cache
clang++ -O3 -std=c++17 -c Mobile/Voices.cpp -o .cache/voices-test.o
swiftc -O -module-cache-path .cache -import-objc-header Mobile/Bridge.h Tests/MobileAudio/main.swift .cache/voices-test.o -lc++ -o .cache/check-voices
.cache/check-voices
