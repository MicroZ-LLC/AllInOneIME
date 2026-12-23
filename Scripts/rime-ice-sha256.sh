#!/bin/bash
# Writes Scripts/rime-ice-files.sha256, the list Scripts/check-bundle-licenses.sh stops rime-ice's files by (by their
# content, so a copy under another name is stopped too): the SHA-256 of every file, but empty ones, of rime-ice's release
# zip, with its path in the zip. The Chinese language pack is built from that zip in MicroZ-LLC/AllInOneIME-languages:
# versions.mk there names the release (RIME_ICE_TAG) and the zip's SHA-256. Run this again when the pack the Makefile pins
# (PACK_VERSION) is made from another release; `make deps` stops until then. Name the zip rime-ice-<tag>-full.zip, since
# `make deps` reads the tag from the list's second line:
#
#   Scripts/rime-ice-sha256.sh rime-ice-<tag>-full.zip > Scripts/rime-ice-files.sha256
#
# Usage: Scripts/rime-ice-sha256.sh ZIP
set -eu

zip=${1:?usage: rime-ice-sha256.sh ZIP}
[ -f "$zip" ] || { echo "rime-ice-sha256: no $zip" >&2; exit 2; }
work=$(mktemp -d "${TMPDIR:-/tmp}/rime-ice-sha256.XXXXXX")
trap 'rm -rf "$work"' EXIT
unzip -q "$zip" -d "$work"

echo "# rime-ice's files (GPL-3.0), by their SHA-256: none of them may be in the app (Scripts/check-bundle-licenses.sh)."
echo "# From $(basename "$zip") (sha256 $(shasum -a 256 "$zip" | cut -d' ' -f1)); written by Scripts/rime-ice-sha256.sh."
(cd "$work" && find . -type f -size +0 | sed 's|^\./||' | LC_ALL=C sort | while IFS= read -r file; do
    printf '%s  %s\n' "$(shasum -a 256 "$file" | cut -d' ' -f1)" "$file"
done)
