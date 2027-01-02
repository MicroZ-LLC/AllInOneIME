#!/usr/bin/env python3
"""strings-of-target.py SOURCES CATALOG: prints CATALOG (a String Catalog) with only the texts the Swift files in SOURCES show."""
import json
import pathlib
import re
import sys

LITERAL = r'"((?:[^"\\]|\\.)*)"'
TEXT = re.compile(rf"\btr\(\s*{LITERAL}\s*,\s*{LITERAL}")


def texts(sources):
    files = sorted(pathlib.Path(sources).rglob("*.swift"))
    return {json.loads(f'"{english}"') for file in files for _, english in TEXT.findall(file.read_text(encoding="utf-8"))}


def main(sources, catalog):
    whole = json.loads(pathlib.Path(catalog).read_text(encoding="utf-8"))
    wanted = texts(sources)
    missing = sorted(wanted - whole["strings"].keys())
    if not wanted or missing:
        sys.exit(f"error: {catalog} lacks texts of {sources}: {missing or 'no text found there'}")
    whole["strings"] = {key: whole["strings"][key] for key in sorted(wanted)}
    json.dump(whole, sys.stdout, ensure_ascii=False, indent=2)


if __name__ == "__main__":
    main(*sys.argv[1:])
