#!/bin/bash
set -eu
cd "$(dirname "$0")"
source ./compile-grand.sh
swiftc "${grand_flags[@]}" -module-cache-path .cache -target arm64-apple-macos14 -swift-version 5 -parse-as-library Sources/{Music,Studio,TakeArchive,PracticeMetrics,PracticeCoach,Notation,Engine,Audio,Fingering,Lessons,Songbook,WorkbookExercise,SheetScore,ScoreLibrary,QuickScore,PrintedLayout,PrintedMusic}.swift Tests/*.swift -o .cache/check
.cache/check "$@"
