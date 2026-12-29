#!/usr/bin/env bash
# Run from the extracted portable Cairo directory.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
BASE="${XDG_DATA_HOME:-$HOME/.local/share}"
DEST="$HOME/.local/opt/cairo"
[[ -x "$HERE/AppRun" && -x "$HERE/usr/bin/Cairo/Cairo" ]] || { echo "Extract the Cairo archive first." >&2; exit 1; }
mkdir -p "$(dirname "$DEST")" "$BASE/applications" "$BASE/icons/hicolor/512x512/apps"
STAGE=$(mktemp -d "$(dirname "$DEST")/.cairo-stage.XXXXXX")
cp -a "$HERE/." "$STAGE/"
if [[ -e "$DEST" ]]; then mv "$DEST" "$DEST.backup.$(date +%Y%m%d%H%M%S)"; fi
mv "$STAGE" "$DEST"
cp "$DEST/cairo.png" "$BASE/icons/hicolor/512x512/apps/cairo.png"
python3 - "$DEST" "$BASE" <<'PY'
import sys
from pathlib import Path
dest, base = map(Path, sys.argv[1:])
# Desktop Exec quoting follows the desktop entry specification.
command = str(dest / "AppRun").replace("\\", "\\\\").replace('"', '\\"').replace("`", "\\`").replace("$", "\\$").replace("%", "%%")
(base / "applications/cairo.desktop").write_text(
    '[Desktop Entry]\nType=Application\nName=Cairo\nComment=Anime library\n'
    f'Exec="{command}"\nIcon=cairo\nCategories=AudioVideo;Video;Player;\nTerminal=false\n')
PY
echo "Cairo installed in $DEST. Find Cairo in your application menu."
