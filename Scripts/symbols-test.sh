#!/bin/sh
# Scripts/split-symbols.sh, Scripts/symbolicate.py (with fake tools: dsymutil, dwarfdump, strip, atos) and
# Scripts/code-hashes.py, offline. Run by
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
for script in split-symbols.sh symbolicate.py; do cp "$here/$script" "$work/bin/"; done
fake code-hashes.py 'echo "$(head -1 "$1") CODE arm64 $(basename "$1")"'
scripts=$here
here=$work/bin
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
report aaaa-1 | sed 's/"arch":"arm64"/"arch":"x86_64"/' >"$work/intel.ips"
if "$here/symbolicate.py" "$work/symbols" "$work/intel.ips" >/dev/null 2>&1; then bad "another architecture's report passes"
else ok "another architecture's report is refused"; fi
report cccc-3 >"$work/other.ips"
if "$here/symbolicate.py" "$work/symbols" "$work/other.ips" >/dev/null 2>&1; then bad "another build's report passes"
else ok "another build's report is refused"; fi
is "the .dSYM says what code it is of" "$(cat "$work/symbols/AllInOneIME.dSYM/Contents/Resources/code.txt")" "AAAA-1 CODE arm64 AllInOneIME"
shipped() { echo "$1" >"$work/symbols/shipped-code.txt"; }
shipped "CCCC-3 CODE arm64 AllInOneIME"
is "the report of a shipped build that holds the same code" \
    "$("$here/symbolicate.py" "$work/symbols" "$work/other.ips" | tail -1)" "AllInOneIME  function at 0x1233 (in AllInOneIME)"
report dddd-4 >"$work/third.ips"
if "$here/symbolicate.py" "$work/symbols" "$work/third.ips" >/dev/null 2>&1; then bad "a third build's report passes"
else ok "a third build's report is refused all the same"; fi
for line in "CCCC-3 OTHER arm64 AllInOneIME" "CCCC-3 CODE x86_64 AllInOneIME" "CCCC-3 CODE arm64 AllInOneIMESettings"; do
    shipped "$line"
    if "$here/symbolicate.py" "$work/symbols" "$work/other.ips" >/dev/null 2>&1; then bad "$line passes"
    else ok "other code, or another architecture's or app's, is refused: $line"; fi
done
shipped "CCCC-3 CODE arm64 AllInOneIME"
echo "BBBB-2 CODE arm64 AllInOneIME" >"$work/symbols/AllInOneIME.dSYM/Contents/Resources/code.txt"
if "$here/symbolicate.py" "$work/symbols" "$work/other.ips" >/dev/null 2>&1; then bad "a code.txt of other symbols passes"
else ok "a code.txt of other symbols is refused"; fi
report eeee-5 >"$work/crossed.ips"
if (INTEL=EEEE-5 && export INTEL && "$here/symbolicate.py" "$work/symbols" "$work/crossed.ips") >/dev/null 2>&1; then bad "a report with the other architecture's UUID passes"
else ok "a report with the other architecture's UUID is refused"; fi

# Two architectures in one file, as the apps are: a UUID and a __text section each, which starts 16 bytes into the image
# (in "moved", 32 bytes into it).
for place in both:16 moved:32; do python3 - "$work/${place%:*}" "${place#*:}" <<'EOF'
import struct, sys
base, start = 1 << 32, int(sys.argv[2])
def thin(cpu, uuid, code):
    section = struct.pack("<16s16s2Q8I", b"__text", b"__TEXT", base + start, len(code), 208, *[0] * 7)
    segment = struct.pack("<2I16s4Q4I", 0x19, 152, b"__TEXT", base, 0, 0, 0, 0, 0, 1, 0) + section
    return struct.pack("<8I", 0xFEEDFACF, cpu, 0, 2, 2, 176, 0, 0) + segment + struct.pack("<2I", 0x1B, 24) + uuid * 16 + code
slices = [(0x01000007, thin(0x01000007, b"\x11", b"intel")), (0x0100000C, thin(0x0100000C, b"\x22", b"arm"))]
head, body = struct.pack(">2I", 0xCAFEBABE, 2), b""
for cpu, data in slices:
    head += struct.pack(">5I", cpu, 0, 48 + len(body), len(data), 0)
    body += data
open(sys.argv[1], "wb").write(head + body)
EOF
done
hash_of() { python3 -c 'import hashlib, sys; print(hashlib.sha256((16).to_bytes(8, "little") + sys.argv[1].encode()).hexdigest())' "$1"; }
is "the code of each architecture" "$("$scripts/code-hashes.py" "$work/both")" "11111111-1111-1111-1111-111111111111 $(hash_of intel) x86_64 both
22222222-2222-2222-2222-222222222222 $(hash_of arm) arm64 both"
if [ "$("$scripts/code-hashes.py" "$work/both" | cut -d' ' -f2)" = "$("$scripts/code-hashes.py" "$work/moved" | cut -d' ' -f2)" ]; then
  bad "the same code elsewhere in the image has the same hash"
else ok "the same code elsewhere in the image has another hash"; fi
if "$scripts/code-hashes.py" "$work/other.ips" >/dev/null 2>&1; then bad "a file that is no executable passes"
else ok "a file that is no executable is refused"; fi

[ "$failures" = 0 ] || { echo "symbols-test: $failures failed" >&2; exit 1; }
echo "symbols-test: all passed"
