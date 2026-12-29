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
fake dwarfdump 'file=$2; [ ! -d "$file" ] || file=$(ls "$file"/Contents/Resources/DWARF/*); echo "UUID: $(head -1 "$file") (arm64) $2"; [ -z "${INTEL:-}" ] || echo "UUID: $INTEL (x86_64) $2"'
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
if (export WARNS="unable to open object file"; split); then bad "a .dSYM without names passes"; else ok "a .dSYM without names fails"; fi
is "nothing is stripped then" "$(sed -n 2p "$work/AllInOneIME")" "names"
if (export OTHER=1; split); then bad "another build's .dSYM passes"; else ok "another build's .dSYM fails"; fi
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
AllInOneIME  function at 0x1233 (in AllInOneIME)"
report aaaa-1 | sed 's/"AllInOneIME"/"AllInOneIMESettings"/' >"$work/settings.ips"
if "$here/symbolicate.py" "$work/symbols" "$work/settings.ips" >"$work/out" 2>&1; then bad "a report without symbols passes"
else is "a report of an app without symbols is refused" "$(cat "$work/out")" "symbolicate: no symbols in $work/symbols for the report's app"; fi
cp -R "$work/symbols/AllInOneIME.dSYM" "$work/symbols/AllInOneIMESettings.dSYM"
mv "$work/symbols/AllInOneIMESettings.dSYM/Contents/Resources/DWARF/AllInOneIME" \
    "$work/symbols/AllInOneIMESettings.dSYM/Contents/Resources/DWARF/AllInOneIMESettings"
is "the Settings app's report uses its own symbols" \
    "$("$here/symbolicate.py" "$work/symbols" "$work/settings.ips" | tail -1)" "AllInOneIMESettings  function at 0x1233 (in AllInOneIME)"
report cccc-3 >"$work/other.ips"
if "$here/symbolicate.py" "$work/symbols" "$work/other.ips" >/dev/null 2>&1; then bad "another build's report passes"
else ok "another build's report is refused"; fi
echo "CCCC-3 AAAA-1 arm64 AllInOneIME" >"$work/symbols/shipped-uuids.txt"
is "the report of a shipped build found to have the same code" \
    "$("$here/symbolicate.py" "$work/symbols" "$work/other.ips" | tail -1)" "AllInOneIME  function at 0x1233 (in AllInOneIME)"
report dddd-4 >"$work/third.ips"
if "$here/symbolicate.py" "$work/symbols" "$work/third.ips" >/dev/null 2>&1; then bad "a third build's report passes"
else ok "a third build's report is refused all the same"; fi
echo "CCCC-3 BBBB-2 arm64 AllInOneIME" >"$work/symbols/shipped-uuids.txt"
if "$here/symbolicate.py" "$work/symbols" "$work/other.ips" >/dev/null 2>&1; then bad "symbols that took the place of those compared pass"
else ok "symbols that took the place of those compared are refused"; fi
for pair in "CCCC-3 EEEE-5 arm64 AllInOneIME" "CCCC-3 EEEE-5 x86_64 AllInOneIME" "CCCC-3 AAAA-1 arm64 AllInOneIMESettings"; do
    echo "$pair" >"$work/symbols/shipped-uuids.txt"
    if (INTEL=EEEE-5 && export INTEL && "$here/symbolicate.py" "$work/symbols" "$work/other.ips") >/dev/null 2>&1; then bad "$pair passes"
    else ok "a pair of another architecture or app is refused: $pair"; fi
done
report eeee-5 >"$work/crossed.ips"
if (INTEL=EEEE-5 && export INTEL && "$here/symbolicate.py" "$work/symbols" "$work/crossed.ips") >/dev/null 2>&1; then bad "a report with the other architecture's UUID passes"
else ok "a report with the other architecture's UUID is refused"; fi

[ "$failures" = 0 ] || { echo "symbols-test: $failures failed" >&2; exit 1; }
echo "symbols-test: all passed"
