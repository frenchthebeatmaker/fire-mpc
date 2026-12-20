#!/usr/bin/env python3
"""Checks that the French guides are up to date with the English ones.

Each translation ends with a comment holding the fingerprint of the English version it matches. If the English
file changes, the fingerprint no longer matches and the check fails. The layout (headings, lists, tables, code
blocks) must also be the same in both.

After updating and rereading a translation, run this script with --stamp to record the new fingerprint.
"""

import hashlib
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PAIRS = (("README.md", "README.fr.md"), ("CUSTOMIZE.md", "CUSTOMIZE.fr.md"))
STAMP = re.compile(r"\n<!-- Translation of \S+, fingerprint (\w+) -->\n$")
LAYOUT = re.compile(r"^\s*(#+ |- |\d+\. |\||```|>)")


def layout(text):
    """The sequence of headings, list items, table rows, quotes and code fences."""
    markers = [m.group(1).strip() for m in map(LAYOUT.match, text.splitlines()) if m]
    # A quote can wrap over a different number of lines in each language
    return [m for m in markers if m != ">"]


def main():
    stamp = "--stamp" in sys.argv[1:]
    problems = []
    for source_name, translation_name in PAIRS:
        source = (ROOT / source_name).read_text(encoding="utf-8")
        path = ROOT / translation_name
        translation = path.read_text(encoding="utf-8")
        fingerprint = hashlib.sha256(source.encode("utf-8")).hexdigest()[:16]
        if layout(source) != layout(translation):
            problems.append("%s: not the same layout as %s" % (translation_name, source_name))
            continue
        found = STAMP.search(translation)
        if stamp:
            line = "\n<!-- Translation of %s, fingerprint %s -->\n" % (source_name, fingerprint)
            text = STAMP.sub("", translation).rstrip("\n") + "\n" + line
            path.write_bytes(text.encode("utf-8"))
        elif not found or found.group(1) != fingerprint:
            problems.append("%s: %s has changed, update the translation" % (translation_name, source_name))
    for problem in problems:
        print("OUT OF DATE: " + problem)
    if problems:
        sys.exit(1)
    print("Translations up to date")


if __name__ == "__main__":
    main()
