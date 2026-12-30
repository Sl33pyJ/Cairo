#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
BUILD_PATH=${CAIRO_BUILD_PATH:-$PWD/.build}
swift build --scratch-path "$BUILD_PATH" -c release
BIN_DIR=$(swift build --scratch-path "$BUILD_PATH" -c release --show-bin-path)
APP="$PWD/dist/Cairo.app"
mkdir -p "$PWD/dist"
STAGE=$(mktemp -d "$PWD/dist/.kairo-stage.XXXXXX")
trap 'rm -rf "$STAGE"' EXIT
BUNDLE="$STAGE/Cairo.app"
mkdir -p "$BUNDLE/Contents/MacOS" "$BUNDLE/Contents/Resources"
cp "$BIN_DIR/AniFlow" "$BUNDLE/Contents/MacOS/AniFlow"
strip -x "$BUNDLE/Contents/MacOS/AniFlow"
cp Assets/Cairo.icns "$BUNDLE/Contents/Resources/Cairo.icns"
cp -R ThirdParty "$BUNDLE/Contents/Resources/ThirdParty"
cat > "$BUNDLE/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Cairo</string>
<key>CFBundleDisplayName</key><string>Cairo</string>
<key>CFBundleIdentifier</key><string>app.aniflow.mac</string>
<key>CFBundleExecutable</key><string>AniFlow</string>
<key>CFBundleIconFile</key><string>Cairo</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.3.13</string>
<key>CFBundleVersion</key><string>16</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>LSUIElement</key><true/>
<key>CFBundleURLTypes</key><array><dict><key>CFBundleURLName</key><string>app.aniflow.oauth</string><key>CFBundleURLSchemes</key><array><string>aniflow</string></array></dict></array>
<key>NSAppTransportSecurity</key><dict><key>NSAllowsLocalNetworking</key><true/></dict>
</dict></plist>
PLIST
codesign --force --deep --sign - "$BUNDLE"
codesign --verify --deep --strict "$BUNDLE"
if [[ -e "$APP" ]]; then mv "$APP" "$PWD/dist/Cairo-previous-$(date +%Y%m%d-%H%M%S)-$$.app"; fi
mv "$BUNDLE" "$APP"
printf 'Built %s\n' "$APP"
