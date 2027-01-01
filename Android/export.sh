set -eu
grand_object=.cache/android/Grand.o source ./compile-grand.sh
swiftc "${grand_flags[@]}" -module-cache-path .cache -target arm64-apple-macos14 -swift-version 5 -parse-as-library Sources/{Music,Studio,TakeArchive,PracticeMetrics,PracticeCoach,Notation,Engine,Audio,Fingering,Lessons,Songbook,WorkbookExercise,SheetScore,ScoreLibrary,QuickScore,PrintedLayout,PrintedMusic}.swift Android/Export.swift -o .cache/android/export
.cache/android/export
