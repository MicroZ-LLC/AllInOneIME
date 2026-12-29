#!/bin/sh
# Moves a built executable's debug symbols (function names, files and lines) out of it: written to
# SYMBOLS_DIR/<executable>.dSYM, then stripped from the executable, which is less than half the size without them. The
# .dSYM is what gives a crash report or a hang's log of that very build its function names back
# (Scripts/symbolicate.py), so keep the shipped builds'. Beside the names is code.txt, what Scripts/code-hashes.py says of
# the executable: it proves that another build of the same commit holds the same code. Everything goes (`strip` with no options): with `strip -x` the
# names left would be taken for those of the functions beside them.
# Usage: Scripts/split-symbols.sh EXECUTABLE SYMBOLS_DIR   (before signing: it changes the binary)
set -eu
binary=$1
symbols=$2/$(basename "$binary").dSYM

# "UUID (architecture)" of each architecture.
uuids() { dwarfdump --uuid "$1" | awk '{ print $2, $3 }' | sort; }

built=$(uuids "$binary")
[ -n "$built" ] || { echo "split-symbols: $binary has no UUID" >&2; exit 1; }
rm -rf "$symbols"
mkdir -p "$2"
told=$(dsymutil "$binary" -o "$symbols" 2>&1) || { echo "split-symbols: dsymutil on $binary: $told" >&2; exit 1; }
[ -z "$told" ] || printf '%s\n' "$told"
# Without the build's object files dsymutil only warns, and writes a .dSYM with no names.
if printf '%s\n' "$told" | grep -Eiq 'unable to open object file|no debug symbols'; then
    echo "split-symbols: $symbols has no names: the build's object files are gone" >&2
    exit 1
fi
[ "$(uuids "$symbols")" = "$built" ] || { echo "split-symbols: $symbols isn't $binary's" >&2; exit 1; }
strip "$binary"
[ "$(uuids "$binary")" = "$built" ] || { echo "split-symbols: strip changed the UUID of $binary" >&2; exit 1; }
"$(dirname "$0")/code-hashes.py" "$binary" >"$symbols/Contents/Resources/code.txt"
