#!/bin/bash
# The licence audit of a built app: nothing GPL in it (the owner, 2026-12-05; since 0.7.7). `make app` runs it on the app
# it built, at its end, so that `make install` and `make dmg` stop on a GPL file. Every file in the app's Contents/
# (MacOS, Frameworks and its plugins, Resources, SharedSupport) is checked; a file fails, and is printed, when
#   (a) it is text (UTF-8, or UTF-16 with a byte-order mark or ASCII's NULs) and its header (first 40 lines) or first
#       20 KB names the GPL anywhere: the GNU General Public License (or the Affero one), GPL, AGPL, GPL-2.0, GPLv3…, a
#       lowercase versioned name or link (gpl-3.0, gplv3, gnu.org/licenses/gpl…); each name counts, not only the first,
#       so a file naming the LGPL and then the GPL fails. The LGPL's own names don't count (the GNU Lesser or Library
#       General Public License, LGPL, lgpl-3.0), nor the GPL named inside the LGPL's own text (a licence document whose
#       first words are its title, GNU LESSER/LIBRARY GENERAL PUBLIC LICENSE: the LGPL-3.0 is written as additions to
#       the GPL-3.0). A bare lowercase "gpl" isn't a name of it (a shape code's table has it as a code: 珲=gpl);
#   (b) it, or a folder it is in, is one THIRD_PARTY_NOTICES.md's machine-readable section (```bundle-licenses) lists
#       under a GPL licence, by name: rime-ice's schemas, dictionaries, Lua scripts, lunar database, OpenCC files and
#       what librime builds from them (build/), wherever they land; or its content is a file of rime-ice's pinned
#       release (Scripts/rime-ice-files.sha256, which Scripts/rime-ice-sha256.sh writes from the zip: a copy under
#       another name);
#   (c) it is a licence file (LICENSE, COPYING…, or in a licenses folder) whose text is the GPL's.
# A Mach-O binary (the executable, librime, its plugins) needs a line of its own in that section, its exact path, under a
# licence that isn't the GPL: one without fails. The LGPL may stay (Zhuyin's and Wubi's data). Exempt: the GPL-3.0's own
# text at Resources/licenses/GPL-3.0.txt, which the LGPL-3.0 asks to go with the LGPL data (checked to be the FSF's text,
# by its sha256): a licence document, not GPL code; THIRD_PARTY_NOTICES.md itself (it names every licence); codesign's
# list of the app's files (_CodeSignature/).
# The section is read from the app's own THIRD_PARTY_NOTICES.md (Contents/Resources): what ships with it.
#
# Usage: Scripts/check-bundle-licenses.sh APP
set -eu

app=${1:?usage: check-bundle-licenses.sh APP}
contents="$app/Contents"
[ -d "$contents" ] || { echo "check-bundle-licenses: $app has no Contents folder" >&2; exit 2; }
notices="$contents/Resources/THIRD_PARTY_NOTICES.md"
gpl_text=Resources/licenses/GPL-3.0.txt
# https://www.gnu.org/licenses/gpl-3.0.txt, as rime-ice's LICENSE has it too.
gpl_text_sha256=3972dc9744f6499f0f9b2dbf76696f2ae7ad8af9b23dde66d6af86c9dfb36986
# rime-ice's files by their content: "SHA256  PATH-IN-THE-ZIP" lines, beside this script.
rime_ice_list="$(cd "$(dirname "$0")" && pwd)/rime-ice-files.sha256"

failed=0 files=0 binaries=0
fail() {
    echo "check-bundle-licenses: $1: Contents/$2" >&2
    failed=$((failed + 1))
}

if [ ! -f "$notices" ]; then
    echo "check-bundle-licenses: no Contents/Resources/THIRD_PARTY_NOTICES.md in $app" >&2
    exit 1
fi
# The section's lines: "LICENCE PATH [SOURCE…]", comments and blank lines dropped.
section=$(awk '/^```bundle-licenses[[:space:]]*$/ { inside = 1; next } inside && /^```/ { inside = 0 } inside' "$notices" \
    | sed -e 's/#.*//' -e 's/[[:space:]]*$//' | awk 'NF >= 2')
if [ -z "$section" ]; then
    echo "check-bundle-licenses: THIRD_PARTY_NOTICES.md has no \`\`\`bundle-licenses section" >&2
    exit 1
fi
if ! grep -Eq '^[0-9a-f]{64}  ' "$rime_ice_list" 2>/dev/null; then
    echo "check-bundle-licenses: no list of rime-ice's files at $rime_ice_list (Scripts/rime-ice-sha256.sh writes it)" >&2
    exit 2
fi
# The app's files whose content is one of rime-ice's: "PATH<TAB>RIME-ICE'S PATH" lines, one pass over them all.
copies=$(find "$contents" -type f -print0 | xargs -0 shasum -a 256 | awk -v list="$rime_ice_list" '
    BEGIN { while ((getline line < list) > 0) if (line ~ /^[0-9a-f]{64}  /) ice[substr(line, 1, 64)] = substr(line, 67) }
    (substr($0, 1, 64) in ice) { print substr($0, 67) "\t" ice[substr($0, 1, 64)] }')

is_gpl_licence() {  # an SPDX identifier: the GPL's (or the AGPL's), not the LGPL's
    case $1 in GPL* | AGPL*) return 0 ;; *) return 1 ;; esac
}

# Whether the section's PATTERN covers REL (a path in Contents/): "a/b" itself, "a/" a folder, "*/name" a file or
# folder of that name anywhere ("*/build/name" one of that name in a folder of that name), "*/build/prefix*" a file whose
# name starts so (in such a folder).
covers() {
    local pattern=$1 rel=$2
    case $pattern in
    \*/*/) local name=${pattern#\*/}; case "/$rel" in */"$name"*) return 0 ;; esac ;;
    \*/*\*)
        local prefix=${pattern#\*/} slashed="/$rel"; prefix=${prefix%\*}
        case $slashed in */"$prefix"*) case ${slashed##*/"$prefix"} in */*) ;; *) return 0 ;; esac ;; esac ;;
    \*/*) local name=${pattern#\*/}; case "/$rel/" in */"$name"/*) return 0 ;; esac ;;
    */) case $rel in "$pattern"*) return 0 ;; esac ;;
    *) [ "$rel" = "$pattern" ] && return 0 ;;
    esac
    return 1
}

# The licence the section gives REL by a GPL line (b), if any.
gpl_line() {
    local licence pattern rest
    while read -r licence pattern rest; do
        if is_gpl_licence "$licence" && covers "$pattern" "$1"; then
            echo "$licence${rest:+, $rest}"
            return 0
        fi
    done <<<"$section"
    return 1
}

# The licence of a binary's own line (its exact path), if it has one.
binary_line() {
    local licence pattern rest
    while read -r licence pattern rest; do
        [ "$pattern" = "$1" ] && { echo "$licence"; return 0; }
    done <<<"$section"
    return 1
}

# Which licences of the GNU family the text on standard input (one line) names: "GPL" when it names the GPL's (or the
# AGPL's) anywhere, each name counted, even after the LGPL's; else "LGPL" when it names the LGPL's (the GNU Lesser or
# Library General Public License, LGPL…); else nothing. A licence document of the LGPL (its title first) is the LGPL's:
# its text names the GPL it adds to.
gnu_licence() {
    LC_ALL=C awk '
        # Whether `text` (lowercase) names the GPL itself: a "general public license" no "lesser" or "library" goes before.
        function names_gpl(text,    at, before) {
            while ((at = match(text, "general[[:space:]]+public[[:space:]]+licen[cs]e")) > 0) {
                before = substr(text, 1, at - 1)
                if (before !~ /(lesser|library)[[:space:]]+$/) return 1
                text = substr(text, at + RLENGTH)
            }
            return 0
        }
        {
            lower = tolower($0)
            if (lower ~ /^[[:space:]]*gnu[[:space:]]+(lesser|library)[[:space:]]+general[[:space:]]+public[[:space:]]+licen[cs]e/) {
                print "LGPL"; exit
            }
            # GPL, AGPL as a word (GPLv3 too); in lowercase only with a version or as a link: a bare "gpl" is a code.
            if (names_gpl(lower) || match($0, "(^|[^A-Za-z])A?GPL([^A-Za-z]|v[0-9]|$)") \
                || match(lower, "(^|[^a-z])a?gpl[-_]?v?[0-9]") || match(lower, "licenses/a?gpl([^a-z]|$)")) {
                print "GPL"; exit
            }
            if (match(lower, "(lesser|library)[[:space:]]+general[[:space:]]+public[[:space:]]+licen[cs]e") \
                || match(lower, "(^|[^a-z])lgpl")) {
                print "LGPL"; exit
            }
        }'
}

is_text() {  # no NUL in its first 20 KB (grep -I takes such a file for binary)
    head -c 20480 "$1" | LC_ALL=C grep -Iq . 2>/dev/null
}

# The encoding of a UTF-16 text file: its byte-order mark's, or without one, where the NULs of its ASCII characters are
# (every other byte, the same half, in its first 4 KB); nothing for any other file.
utf16() {
    case $(head -c 2 "$1" | od -An -tx1 | tr -d ' \n') in
    fffe | feff) echo UTF-16; return ;;  # iconv reads the mark, and drops it
    esac
    head -c 4096 "$1" | od -An -v -tu1 | LC_ALL=C awk '
        { for (i = 1; i <= NF; i++) { if ($i == 0) zero[n % 2]++; n++ } }
        END {
            if (n < 8) exit
            half = int(n / 2)
            if (zero[1] >= half * 0.9 && zero[0] <= half * 0.05) print "UTF-16LE"
            else if (zero[0] >= half * 0.9 && zero[1] <= half * 0.05) print "UTF-16BE"
        }'
}

# The text whose header is read: the first 40 lines and the first 20 KB, as UTF-8.
header() {  # FILE [ENCODING]
    if [ -n "${2:-}" ]; then
        local text
        text=$(head -c 40960 "$1" | iconv -c -f "$2" -t UTF-8 2>/dev/null) || true
        { head -n 40 <<<"$text"; head -c 20480 <<<"$text"; }
    else
        { head -n 40 "$1"; head -c 20480 "$1"; }
    fi
}

is_mach_o() {
    case $(od -An -tx1 -N4 "$1" 2>/dev/null | tr -d ' \n') in
    cffaedfe | cefaedfe | feedface | feedfacf | cafebabe | cafebabf | bebafeca) return 0 ;;
    *) return 1 ;;
    esac
}

is_licence_file() {
    local name
    name=$(basename "$1" | tr '[:upper:]' '[:lower:]')
    case $name in licen[cs]e* | copying* | copyright* | *.license | *.licence) return 0 ;; esac
    case "/$1" in */licenses/* | */licences/*) return 0 ;; esac
    return 1
}

while IFS= read -r -d '' file; do
    rel=${file#"$contents"/}
    files=$((files + 1))
    if licence=$(gpl_line "$rel"); then
        fail "from a repository THIRD_PARTY_NOTICES.md lists as GPL-only ($licence)" "$rel"
        continue
    fi
    [ -L "$file" ] && continue
    if [ "$rel" = "$gpl_text" ] && [ "$(shasum -a 256 "$file" | cut -d' ' -f1)" = "$gpl_text_sha256" ]; then
        continue  # the GPL-3.0's text the LGPL-3.0 asks for (above)
    fi
    case $rel in Resources/THIRD_PARTY_NOTICES.md | _CodeSignature/*) continue ;; esac
    if [ -n "$copies" ] && ice=$(awk -F '\t' -v path="$file" '$1 == path { print $2; found = 1; exit } END { exit !found }' <<<"$copies"); then
        fail "a copy of rime-ice's $ice (Scripts/rime-ice-files.sha256)" "$rel"
        continue
    fi
    if is_mach_o "$file"; then
        binaries=$((binaries + 1))
        if ! licence=$(binary_line "$rel"); then
            fail "a binary without its line in THIRD_PARTY_NOTICES.md" "$rel"
        elif is_gpl_licence "$licence"; then
            fail "a GPL binary ($licence)" "$rel"
        fi
        continue
    fi
    encoding=$(utf16 "$file")
    [ -n "$encoding" ] || is_text "$file" || continue
    # One line: a name wrapped across two ("GNU Lesser" / "General Public License") is read whole.
    if [ "$(header "$file" "$encoding" | LC_ALL=C tr '\r\n' '  ' | gnu_licence)" = GPL ]; then
        if is_licence_file "$rel"; then
            fail "a GPL licence file" "$rel"
        else
            fail "its header names the GPL" "$rel"
        fi
    fi
done < <(find "$contents" \( -type f -o -type l \) -print0 | sort -z)

if [ "$failed" -gt 0 ]; then
    echo "check-bundle-licenses: $app: $failed of $files files fail: nothing GPL may be in the app (THIRD_PARTY_NOTICES.md; the Chinese pack carries rime-ice's)" >&2
    exit 1
fi
echo "check-bundle-licenses: $app: $files files, nothing GPL ($binaries binaries, each in THIRD_PARTY_NOTICES.md)"
