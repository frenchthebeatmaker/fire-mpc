#!/usr/bin/env python3
"""Builds dist/fire-mpc-<version>.zip for the release: the Launchers folder and the guides."""

import subprocess
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GUIDES = ("README.md", "README.fr.md", "CUSTOMIZE.md", "CUSTOMIZE.fr.md", "CLAUDE.md", "LICENSE", "VERSION")


def main():
    # No release with an outdated translation
    subprocess.run([sys.executable, str(ROOT / "scripts" / "check-translations.py")], check=True)
    version = (ROOT / "VERSION").read_text(encoding="utf-8").strip()
    output = ROOT / "dist" / ("fire-mpc-%s.zip" % version)
    output.parent.mkdir(exist_ok=True)
    launchers = (ROOT / "Launchers").rglob("*")
    files = sorted(f for f in launchers if f.is_file() and not f.name.endswith("-log.txt"))
    files += [ROOT / name for name in GUIDES]
    with zipfile.ZipFile(output, "w", zipfile.ZIP_DEFLATED) as archive:
        for f in files:
            archive.write(f, Path("fire-mpc-%s" % version) / f.relative_to(ROOT))
    print("%s: %d files" % (output.name, len(files)))


if __name__ == "__main__":
    main()
