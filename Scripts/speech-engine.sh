#!/bin/sh
# Builds AllInOneIMESpeech, the program that runs voice input's speech model, from SpeechHelper/ and llama.cpp's source
# (MIT, pinned by its sha256): one file for Apple silicon, without llama.cpp's parts that use the network. It isn't in
# the app: SpeechModel in the core pins the published file and downloads it once the trial is on. Needs cmake.
#
# Usage: Scripts/speech-engine.sh OUTPUT
set -eu
version=b13849 sha256=6f6edb47440543c691c1e92ca986102caa2c4ca9d60f30937302e057fe2118a1
output=$1
root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/speech-engine.XXXXXX")
trap 'rm -rf "$work"' EXIT
curl -fsSL -o "$work/source.tar.gz" "https://github.com/ggml-org/llama.cpp/archive/refs/tags/$version.tar.gz"
echo "$sha256  $work/source.tar.gz" | shasum -a 256 -c - >&2
mkdir "$work/source"
tar xzf "$work/source.tar.gz" -C "$work/source" --strip-components 1
cmake -S "$root/SpeechHelper" -B "$work/build" -DCMAKE_BUILD_TYPE=Release -DLLAMA_SOURCE="$work/source" \
    -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=14.0 >&2
cmake --build "$work/build" --target AllInOneIMESpeech --parallel >&2
strip -x "$work/build/AllInOneIMESpeech"
if nm -gu "$work/build/AllInOneIMESpeech" | grep -E ' _?(socket|connect|listen|bind|accept|getaddrinfo)$'; then
    echo "speech-engine: it can use the network" >&2
    exit 1
fi
mkdir -p "$(dirname "$output")"
mv "$work/build/AllInOneIMESpeech" "$output"
[ "$(uname)" = Darwin ] || exit 0
if [ -n "${SIGN_IDENTITY:-}" ]; then
    codesign --force --options runtime --timestamp --identifier com.allinoneime.speech --sign "$SIGN_IDENTITY" "$output"
else
    codesign --force --options runtime --identifier com.allinoneime.speech --sign - "$output"
fi
