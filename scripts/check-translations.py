#!/usr/bin/env python3
"""Fails when a text in the app has no Bangla translation, or one that doesn't fit it.

Usage: check-translations.py <catalog.xcstrings>
CI first syncs a copy of the catalog with the texts Xcode found while building.
"""
import json
import re
import sys

LANGUAGE = "bn"
PLACEHOLDER = re.compile(r"%(?:(\d+)\$)?(lld|@|lf|d|\{\w+\})|\$\{\w+\}")


def placeholders(text):
    """What a text fills in, by position, so a translation may reorder it."""
    found, position = {}, 0
    for match in PLACEHOLDER.finditer(text):
        if match.group(0).startswith("${"):
            found[match.group(0)] = "name"
            continue
        position += 1
        found[int(match.group(1) or position)] = match.group(2)
    return found


def main(path):
    with open(path, encoding="utf-8") as file:
        strings = json.load(file)["strings"]
    if len(strings) < 100:
        print(f"Only {len(strings)} texts: Xcode's list wasn't read, so nothing was checked")
        return 1
    problems = []
    for key, entry in sorted(strings.items()):
        # Nothing to translate in "%@ · %@" or an empty text.
        if entry.get("shouldTranslate") is False or not re.search(r"[A-Za-z]", PLACEHOLDER.sub("", key)):
            continue
        unit = entry.get("localizations", {}).get(LANGUAGE, {}).get("stringUnit")
        if entry.get("extractionState") == "stale":
            problems.append(("UNUSED", key))
        elif not unit or not unit.get("value"):
            problems.append(("MISSING", key))
        elif placeholders(unit["value"]) != placeholders(key):
            problems.append(("MISMATCH", key))
    for kind, key in problems:
        print(f"TRANSLATION {kind} {json.dumps(key, ensure_ascii=False)}")
    print(f"{len(strings)} texts, {len(problems)} problems")
    return 1 if any(kind != "UNUSED" for kind, _ in problems) else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
