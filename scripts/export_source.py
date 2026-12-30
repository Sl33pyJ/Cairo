#!/usr/bin/env python3
"""Stage an allowlisted source tree for review. Never uploads anything."""
import argparse
import pathlib
import re
import shutil

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("destination", type=pathlib.Path, help="New directory outside this project")
args = parser.parse_args()
root = pathlib.Path(__file__).resolve().parents[1]
dest = args.destination.expanduser().resolve()
if dest.exists() or dest == root or root in dest.parents:
    parser.error("Choose a new directory outside the project.")
files = [root / p for p in (
    "Package.swift", "README.md", ".gitignore", "build.sh", "Assets/Cairo.icns",
    "scripts/make_icon.swift", "scripts/make_showcase_art.swift", "scripts/make_brand_art.swift",
    "scripts/export_source.py", ".github/FUNDING.yml", ".github/workflows/ci.yml",
    "docs/DesignReview.md", "docs/ReleaseChecklist.md",
    "Art/Cairo.png", "Art/Series.png", "Art/Settings.png", "Art/ShowcaseLandscape.png",
    "Art/Cairo-preview.gif", "Art/Cairo-preview.mp4",
    "Art/Cairo-identity.svg", "Art/Coffee.svg", "Art/Player.png", "Art/Themes.gif",
    "Art/Menu-Stack.png", "Art/Menu-Row.png", "Art/Menu-Fan.png",
    "docs/Sl33py_Builds_Visual_System.md", "linux/README.md", "linux/BAZZITE.md",
    "ThirdParty/Monkeytype-NOTICE.txt", "ThirdParty/GPL-3.0.txt"
)]
files += list((root / "Sources").rglob("*.swift"))
files += list((root / "Tests").rglob("*.swift"))
patterns = [
    re.compile(rb"/(?:Users|Volumes)/[^/\s\"']+"),
    re.compile(rb"-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----"),
    re.compile(rb"(?i)(?:access_token|refresh_token|client_secret)\s*[:=]\s*[\"'][A-Za-z0-9_-]{20,}"),
]
for path in files:
    if path.is_symlink() or not path.is_file():
        raise SystemExit(f"Refusing missing or linked file: {path.relative_to(root)}")
    if any(pattern.search(path.read_bytes()) for pattern in patterns):
        raise SystemExit(f"Review potentially sensitive content in: {path.relative_to(root)}")
dest.mkdir(parents=True)
for path in files:
    target = dest / path.relative_to(root)
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(path, target)
print(f"Staged {len(files)} files in {dest}. Review them before publishing.")
