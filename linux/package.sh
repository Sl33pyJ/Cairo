#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
OUT=${CAIRO_BUILD_DIR:-"$ROOT/linux/dist"}
PY=${PYTHON:-python3}
ARCH=$(uname -m)
mkdir -p "$OUT"
# Build in an isolated work directory and retain previous packages.
WORK=$(mktemp -d "$OUT/build.XXXXXX")
"$PY" -m PyInstaller --noconfirm --clean --onedir --windowed --name Cairo \
  --distpath "$WORK/bin" --workpath "$WORK/work" --specpath "$WORK" \
  --add-data "$ROOT/linux/cairo.png:." --add-data "$ROOT/linux/mascots:mascots" "$ROOT/linux/cairo_linux.py"
APP="$WORK/Cairo"
mkdir -p "$APP/usr/bin" "$APP/usr/share/icons/hicolor/512x512/apps"
mv "$WORK/bin/Cairo" "$APP/usr/bin/Cairo"
cp "$ROOT/linux/AppRun" "$ROOT/linux/Cairo.desktop" "$APP/"
cp "$ROOT/linux/cairo.png" "$APP/cairo.png"
cp "$ROOT/linux/install-bazzite.sh" "$ROOT/linux/BAZZITE.md" "$APP/"
mkdir -p "$APP/licenses"
cp "$ROOT/linux/THIRD_PARTY.md" "$ROOT/ThirdParty/LGPL-3.0.txt" "$ROOT/ThirdParty/GPL-3.0.txt" "$APP/licenses/"
cp "$ROOT/linux/cairo.png" "$APP/usr/share/icons/hicolor/512x512/apps/cairo.png"
chmod +x "$APP/AppRun"
tar -czf "$OUT/Cairo-$ARCH.tar.gz" -C "$WORK" Cairo
if [[ -n ${APPIMAGETOOL:-} ]]; then
  ARCH="$ARCH" APPIMAGE_EXTRACT_AND_RUN=1 "$APPIMAGETOOL" "$APP" "$OUT/Cairo-$ARCH.AppImage"
  chmod +x "$OUT/Cairo-$ARCH.AppImage"
fi
(cd "$OUT"; sha256sum "Cairo-$ARCH.tar.gz" > "SHA256SUMS-$ARCH"
 if [[ -f "Cairo-$ARCH.AppImage" ]]; then sha256sum "Cairo-$ARCH.AppImage" >> "SHA256SUMS-$ARCH"; fi)
printf 'Packages written to %s\n' "$OUT"
