#!/bin/sh
# Builds a language pack archive from an engine's data folder (`make pack`): data, with pack.json at the top, and for
# the Chinese pack (zh-pinyin) its lua/. Writes OUT (.tar.xz), OUT.sha256 and OUT.json, the entry for the signed
# packs.json (Scripts/build-packs-index.swift), pointing at URL.
#
#   make-language-pack.sh DATA ID VERSION MIN_APP_VERSION UPSTREAM URL OUT
#
# rime-ice's Lua scripts are the Chinese pack's since its 1.1.0 (GPL-3.0: the app carries none since 0.7.7): its lua/
# goes in as it is, the scripts (cold_word_drop/ too), lunar.db and rime-ice's LICENSE beside them, and nothing else,
# as the app checks it (LanguagePackStore.validateLua). The files EXCLUDE names are left out (the Zhuyin and Wubi data
# beside rime-ice's: the app carries it, SharedSupport/rime-zhuyin and SharedSupport/rime-wubi). Quick's data and the
# Cangjie shape codes' table beside it are the Chinese pack's own (their source's header says GPL: never in the app),
# with their licenses (rime-quick/, rime-cangjie/).
set -eu
data=$1 id=$2 version=$3 min_app=$4 upstream=$5 url=$6 out=$7

stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
excluded=""
for name in ${EXCLUDE:-}; do excluded="$excluded --exclude $name"; done
# shellcheck disable=SC2086 # one word each
rsync -a --exclude '*.userdb' --exclude user.yaml --exclude installation.yaml $excluded "$data/" "$stage/"
# An empty or missing data folder would make a pack of pack.json alone.
if [ -z "$(find "$stage" -type f -size +0)" ]; then echo "error: no data in $data" >&2; exit 1; fi
printf '{"id":"%s","upstream":"%s","version":"%s"}\n' "$id" "$upstream" "$version" > "$stage/pack.json"

# The app refuses a pack with links or code (LanguagePackStore.validate): fail here first. Only the Chinese pack may
# have a lua/, of Lua scripts, lunar.db and LICENSE alone; a .lua anywhere else is code.
if [ -n "$(find "$stage" -type l)" ]; then echo "error: links in $data" >&2; exit 1; fi
if [ -e "$stage/lua" ]; then
    if [ "$id" != zh-pinyin ]; then echo "error: only the Chinese pack may have lua/ ($id)" >&2; exit 1; fi
    other=$(find "$stage/lua" -mindepth 1 \( -type d -name '*.*' -o -type f ! -name '*.lua' ! -path "$stage/lua/lunar.db" ! -path "$stage/lua/LICENSE" \))
    if [ -n "$other" ]; then echo "error: lua/ may hold only Lua scripts, lunar.db and LICENSE: $other" >&2; exit 1; fi
    compiled=$(find "$stage/lua" -type f -name '*.lua' -exec sh -c 'head -c 1 "$1" | od -An -tx1 | grep -q 1b && echo "$1"' _ {} \;)
    if [ -n "$compiled" ]; then echo "error: compiled Lua in lua/: $compiled" >&2; exit 1; fi
fi
code=$(find "$stage" -path "$stage/lua" -prune -o -type f \( -name '*.lua' -o -name '*.dylib' -o -name '*.so' -o -name '*.sh' -o -name '*.py' -o -name '*.js' \) -print)
if [ -n "$code" ]; then echo "error: code in the pack: $code" >&2; exit 1; fi
chmod -R u=rwX,go=rX "$stage"

mkdir -p "$(dirname "$out")"
rm -f "$out"
# No Mac metadata (._ files, extended attributes) and no owner names from this Mac.
COPYFILE_DISABLE=1 tar -C "$stage" --no-mac-metadata --no-xattrs --uid 0 --gid 0 --uname root --gname wheel -cJf "$out" .

sha=$(shasum -a 256 "$out" | cut -d' ' -f1)
size=$(stat -f %z "$out")
installed=$(find "$stage" -type f -exec stat -f %z {} + | awk '{ s += $1 } END { print s }')
echo "$sha" > "$out.sha256"
printf '{"id":"%s","installedSize":%s,"minAppVersion":"%s","sha256":"%s","size":%s,"upstream":"%s","url":"%s","version":"%s"}\n' \
    "$id" "$installed" "$min_app" "$sha" "$size" "$upstream" "$url" "$version" > "$out.json"
echo "Built $out ($size bytes, $installed unpacked), sha256 $sha"
