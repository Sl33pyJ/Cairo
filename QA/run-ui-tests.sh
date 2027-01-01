#!/bin/zsh
set -euo pipefail
cd "${0:A:h}/.."
CAIRO_BUILD_PATH="$PWD/../.cairo-build-work/public-release" ./build.sh
mkdir -p QA/.build
ditto dist/Cairo.app QA/.build/Cairo-QA.app
/usr/libexec/PlistBuddy -c 'Set :CFBundleIdentifier app.cairo.qa.fixture' QA/.build/Cairo-QA.app/Contents/Info.plist
/usr/libexec/PlistBuddy -c 'Set :CFBundleDisplayName Cairo QA' QA/.build/Cairo-QA.app/Contents/Info.plist
codesign --force --deep --sign - QA/.build/Cairo-QA.app
xcodegen generate --spec QA/project.yml --project QA
xcodebuild build-for-testing -project QA/CairoQAHarness.xcodeproj -scheme CairoQA -destination 'platform=macOS' -parallel-testing-enabled NO -derivedDataPath QA/.build/DerivedData CODE_SIGNING_ALLOWED=NO
DYLD_FRAMEWORK_PATH="$(xcode-select -p)/Platforms/MacOSX.platform/Developer/Library/Frameworks" xcodebuild test-without-building -project QA/CairoQAHarness.xcodeproj -scheme CairoQA -destination 'platform=macOS' -parallel-testing-enabled NO -derivedDataPath QA/.build/DerivedData CODE_SIGNING_ALLOWED=NO
