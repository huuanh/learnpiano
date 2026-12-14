set -eu
mkdir -p .cache
clang++ -O3 -std=c++17 -target "${grand_target:-arm64-apple-macos14}" -Wall -Wextra -c Sources/Grand.cpp -o "${grand_object:-.cache/Grand.o}"
grand_flags=(-O -import-objc-header Sources/Grand.h "${grand_object:-.cache/Grand.o}" -lc++)
