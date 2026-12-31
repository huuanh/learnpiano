set -eu
mkdir -p .cache
clang++ -O3 -std=c++17 -target "${grand_target:-arm64-apple-macos14}" -Wall -Wextra -c Sources/Grand.cpp -o "${grand_object:-.cache/Grand.o}"
core_objects=()
for unit in Midi Practice; do
    object="${grand_object:-.cache/Grand.o}-$unit.o"
    clang++ -O3 -std=c++17 -ffp-contract=off -target "${grand_target:-arm64-apple-macos14}" -Wall -Wextra -c "Core/$unit.cpp" -o "$object"
    core_objects+=("$object")
done
grand_flags=(-O "${core_objects[@]}" -import-objc-header Sources/Grand.h "${grand_object:-.cache/Grand.o}" -lc++)
