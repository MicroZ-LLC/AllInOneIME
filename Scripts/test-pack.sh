#!/bin/bash
# Installs a language pack from a library, as the app does, and types with it: what `make test-pack` runs.
#   Scripts/test-pack.sh LIBRARY_URL PUBLIC_KEY PACK_ID "ZHUYIN_FILES" "WUBI_FILES"
# The AllInOneIME-languages repository runs it at the app's release tags, for every new pack before it is published. The
# library may be a plain http server on this Mac. Korean and Hindi packs are only installed: the Core tests their tables.
set -euo pipefail
cd "$(dirname "$0")/.."

if [ $# -ne 5 ] || [ -z "$1" ] || [ -z "$2" ] || [ -z "$3" ]; then
    echo "usage: make test-pack PACK_LIBRARY=<url> PACK_KEY=<base64 public key> [PACK_ID=zh-pinyin]" >&2
    exit 2
fi
library=$1 key=$2 pack=$3 zhuyin=$4 wubi=$5
deps=${ALLINONEIME_THIRDPARTY:-$PWD/ThirdParty}
work=$(mktemp -d "${TMPDIR:-/tmp}/test-pack.XXXXXX")
trap 'rm -rf "$work"' EXIT

swift build --build-tests
"$(swift build --show-bin-path)/AllInOneIME" --install-pack "$pack" --library "$library" --key "$key" --packs-dir "$work/packs"
[ "$pack" = zh-pinyin ] || exit 0

mkdir "$work/deps"
for part in librime opencc rime-aux-code rime-zhuyin rime-wubi; do cp -cR "$deps/$part" "$work/deps/"; done
cp -cR "$work/packs/$pack" "$work/deps/rime-data"
for file in $zhuyin; do cp -c "$deps/rime-zhuyin/$file" "$work/deps/rime-data/"; done
for file in $wubi; do cp -c "$deps/rime-wubi/$file" "$work/deps/rime-data/"; done

ALLINONEIME_THIRDPARTY="$work/deps" ALLINONEIME_REQUIRE_RIME_DATA=1 \
    Scripts/test-tmpdir.sh swift test --skip-build --filter '^AllInOneIMERimeTests\.PackTypingTests' 2>&1 | tee "$work/log"
grep -Eq "Test fullPinyinTypesTheWord\(.* passed after" "$work/log" || { echo "test-pack: no typing test ran" >&2; exit 1; }
echo "test-pack: $pack installs and types"
