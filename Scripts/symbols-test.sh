#!/bin/sh
# Scripts/split-symbols.sh and Scripts/symbolicate.py with fake tools (dsymutil, dwarfdump, strip, atos), offline. Run by
# `make lint` (symbols-check).
set -eu
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/allinoneime-symbols-test.XXXXXX")
trap 'rm -rf "$work"' EXIT
failures=0
ok() { echo "✔ $1"; }
bad() { failures=$((failures + 1)); echo "✘ $1"; }
is() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1: \"$2\", not \"$3\""; fi; }

mkdir "$work/bin"
fake() { printf '#!/bin/sh\n%s\n' "$2" >"$work/bin/$1" && chmod +x "$work/bin/$1"; }
# An executable here is a file whose first line is its UUID, and the second its names.
fake dwarfdump 'file=$2; [ ! -d "$file" ] || file=$(ls "$file"/Contents/Resources/DWARF/*); echo "UUID: $(head -1 "$file") (arm64) $2"'
fake dsymutil 'out=$3/Contents/Resources/DWARF; mkdir -p "$out"; cp "$1" "$out/"; [ -z "${WARNS:-}" ] || echo "warning: $WARNS" >&2
[ -z "${OTHER:-}" ] || echo OTHER >"$out/$(basename "$1")"'
fake strip 'head -1 "$1" >"$1.new" && mv "$1.new" "$1"'
fake atos 'shift 5; for place in "$@"; do echo "function at $place (in AllInOneIME)"; done'
PATH=$work/bin:$PATH
export PATH

built() { printf 'AAAA-1\nnames\n' >"$work/AllInOneIME"; }
split() { "$here/split-symbols.sh" "$work/AllInOneIME" "$work/symbols" >"$work/out" 2>&1; }
built
if split; then ok "the symbols are split off"; else bad "the symbols are split off: $(cat "$work/out")"; fi
is "the executable has none left" "$(cat "$work/AllInOneIME")" "AAAA-1"
is "the .dSYM has them" "$(sed -n 2p "$work/symbols/AllInOneIME.dSYM/Contents/Resources/DWARF/AllInOneIME")" "names"
built
if WARNS="unable to open object file" split; then bad "a .dSYM without names passes"; else ok "a .dSYM without names fails"; fi
is "nothing is stripped then" "$(sed -n 2p "$work/AllInOneIME")" "names"
if OTHER=1 split; then bad "another build's .dSYM passes"; else ok "another build's .dSYM fails"; fi
is "nothing is stripped then either" "$(sed -n 2p "$work/AllInOneIME")" "names"

split
is "text gets its functions" \
    "$(echo "hang 5 min ago: offset:0x1a2b ← offset:0xff" | "$here/symbolicate.py" "$work/symbols")" \
    "hang 5 min ago: offset:0x1a2b [function at 0x1a2b (in AllInOneIME)] ← offset:0xff [function at 0xff (in AllInOneIME)]"
is "text with no place is as it was" "$(echo "nothing" | "$here/symbolicate.py" "$work/symbols")" "nothing"
report() {
    echo '{"bug_type":"309"}'
    echo '{"faultingThread":0,"threads":[{"frames":[{"imageIndex":1,"imageOffset":8,"symbol":"abort"},{"imageIndex":0,"imageOffset":4660}]}],'
    echo '"usedImages":[{"name":"AllInOneIME","arch":"arm64","uuid":"'"$1"'"},{"name":"libsystem_c.dylib","arch":"arm64e","uuid":"b"}]}'
}
report aaaa-1 >"$work/crash.ips"
is "a crash report's thread" "$("$here/symbolicate.py" "$work/symbols" "$work/crash.ips")" "libsystem_c.dylib  abort
AllInOneIME  function at 0x1234 (in AllInOneIME)"
report cccc-3 >"$work/other.ips"
if "$here/symbolicate.py" "$work/symbols" "$work/other.ips" >/dev/null 2>&1; then bad "another build's report passes"
else ok "another build's report is refused"; fi

[ "$failures" = 0 ] || { echo "symbols-test: $failures failed" >&2; exit 1; }
echo "symbols-test: all passed"
