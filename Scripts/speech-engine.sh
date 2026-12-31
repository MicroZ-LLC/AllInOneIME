#!/bin/sh
# llama.cpp's libraries and headers for the speech model's helper (Makefile: LLAMA_*), from its official release build for
# Apple silicon and the same version's source. FOLDER is named by the version, so checkouts that share ThirdParty don't
# replace each other's; it appears whole or not at all. Both downloads stay beside it, checked by their sha256.
#
# Usage: Scripts/speech-engine.sh FOLDER VERSION RELEASE_SHA256 SOURCE_SHA256 LIBRARY...
set -eu
folder=$1 version=$2 release_sha256=$3 source_sha256=$4
shift 4
from=https://github.com/ggml-org/llama.cpp
near=$(dirname "$folder")
mkdir -p "$near"
work=$(mktemp -d "$near/speech-engine.XXXXXX")
trap 'rm -rf "$work"' EXIT

fetch() {  # NAME URL SHA256
    archive=$near/$1
    if [ ! -f "$archive" ]; then
        curl -fsSL -o "$work/$1" "$2"
        echo "$3  $work/$1" | shasum -a 256 -c -
        mv "$work/$1" "$archive"
    fi
    echo "$3  $archive" | shasum -a 256 -c -
}
fetch "llama-$version.tar.gz" "$from/releases/download/$version/llama-$version-bin-macos-arm64.tar.gz" "$release_sha256"
fetch "llama-$version-source.tar.gz" "$from/archive/refs/tags/$version.tar.gz" "$source_sha256"
mkdir -p "$work/release" "$work/source" "$work/engine/lib" "$work/engine/include"
tar xzf "$near/llama-$version.tar.gz" -C "$work/release" --strip-components 1
tar xzf "$near/llama-$version-source.tar.gz" -C "$work/source" --strip-components 1
for library in "$@"; do cp -L "$work/release/$library" "$work/engine/lib/$library"; done
cp "$work"/source/include/*.h "$work"/source/ggml/include/*.h "$work"/source/tools/mtmd/mtmd*.h "$work/engine/include/"
[ -d "$folder" ] || mv "$work/engine" "$folder"
