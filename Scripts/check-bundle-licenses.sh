#!/bin/bash
# The licence audit of a built app: nothing GPL in it (the owner, 2026-12-05; since 0.7.7). `make app` runs it on the app
# it built, at its end, so that `make install` and `make dmg` stop on a GPL file. Every file in the app's Contents/
# (MacOS, Frameworks and its plugins, Resources, SharedSupport) is checked; a file fails, and is printed, when
#   (a) it is text and its header (first 40 lines) or first 20 KB names the GNU General Public License (or GPL, GPL-2.0,
#       GPL-3.0…) and not the LGPL: the first such name in it is the GPL's, not the GNU Lesser (or Library) General
#       Public License's ("LGPL");
#   (b) it, or a folder it is in, is one THIRD_PARTY_NOTICES.md's machine-readable section (```bundle-licenses) lists
#       under a GPL licence: rime-ice's Lua scripts and lunar database (the Chinese language pack's), wherever they land;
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

is_gpl_licence() {  # an SPDX identifier: the GPL's (or the AGPL's), not the LGPL's
    case $1 in GPL* | AGPL*) return 0 ;; *) return 1 ;; esac
}

# Whether the section's PATTERN covers REL (a path in Contents/): "a/b" itself, "a/" a folder, "*/name" a file or
# folder of that name anywhere.
covers() {
    local pattern=$1 rel=$2
    case $pattern in
    \*/*/) local name=${pattern#\*/}; case "/$rel" in */"$name"*) return 0 ;; esac ;;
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

# The first name of a licence of the GNU family in the text on standard input: "GPL" (the GPL's, or the AGPL's), "LGPL"
# (the GNU Lesser or Library General Public License's, LGPL…), or nothing. The first line that has one decides.
first_gnu_licence() {
    LC_ALL=C awk '
        # Where the first "General Public License" of the GPL itself is in `text` (lowercase), not one a "Lesser" or
        # "Library" goes before; 0 for none.
        function gpl_name(text,    offset, at, before) {
            offset = 0
            while ((at = match(text, "general[[:space:]]+public[[:space:]]+licen[cs]e")) > 0) {
                before = substr(text, 1, at - 1)
                if (before !~ /(lesser|library)[[:space:]]+$/) return offset + at
                offset += at + RLENGTH - 1
                text = substr(text, at + RLENGTH)
            }
            return 0
        }
        function first(a, b) { return !a ? b : (!b ? a : (a < b ? a : b)) }
        {
            lower = tolower($0)
            lesser = first(match(lower, "(lesser|library)[[:space:]]+general[[:space:]]+public[[:space:]]+licen[cs]e"),
                           match($0, "(^|[^A-Za-z])LGPL"))
            gpl = first(gpl_name(lower), match($0, "(^|[^A-Za-z])A?GPL([^A-Za-z]|v[0-9]|$)"))
            if (gpl && (!lesser || gpl < lesser)) { print "GPL"; exit }
            if (lesser) { print "LGPL"; exit }
        }'
}

is_text() {  # no NUL in its first 20 KB (grep -I takes such a file for binary)
    head -c 20480 "$1" | LC_ALL=C grep -Iq . 2>/dev/null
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
    if is_mach_o "$file"; then
        binaries=$((binaries + 1))
        if ! licence=$(binary_line "$rel"); then
            fail "a binary without its line in THIRD_PARTY_NOTICES.md" "$rel"
        elif is_gpl_licence "$licence"; then
            fail "a GPL binary ($licence)" "$rel"
        fi
        continue
    fi
    is_text "$file" || continue
    # One line: a name wrapped across two ("GNU Lesser" / "General Public License") is read whole.
    if [ "$({ head -n 40 "$file"; head -c 20480 "$file"; } | LC_ALL=C tr '\r\n' '  ' | first_gnu_licence)" = GPL ]; then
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
