#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .cache dist
out=$(mktemp -d "$PWD/.cache/ios-package.XXXXXXXX")
base="MayPiano-iOS"
target="$out/$base"
mkdir -p "$target/Sources" "$target/MayPiano.xcodeproj/xcshareddata/xcschemes"
sed -E '/^[[:space:]]*(DEVELOPMENT_TEAM|DevelopmentTeam) = /d' MayPiano.xcodeproj/project.pbxproj > "$target/MayPiano.xcodeproj/project.pbxproj"
cp MayPiano.xcodeproj/xcshareddata/xcschemes/MayPiano.xcscheme "$target/MayPiano.xcodeproj/xcshareddata/xcschemes/"
cp Signing.xcconfig "$target/"
cp Sources/{Engine,Music,Lessons,Songbook,Fingering,Studio,TakeArchive,PracticeMetrics,PracticeCoach,Notation,GrandStaff,Stage,Movie,QuickScore,ScoreLibrary,SheetScore,WorkbookExercise}.swift "$target/Sources/"
cp -R Core Mobile Songbook PianoThayMinh "$target/"
mv "$target/Mobile/README.md" "$target/README.md"
(cd "$out" && /usr/bin/zip -q -r "$base.zip" "$base" -x '*.DS_Store' '*/xcuserdata/*' '*/._*')
unzip -tq "$out/$base.zip"
cp "$out/$base.zip" dist/MayPiano-iOS-Xcode.zip
