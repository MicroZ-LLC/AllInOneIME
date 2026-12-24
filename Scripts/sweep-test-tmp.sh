#!/bin/sh
# Removes what test runs left in TMPDIR more than 6 hours ago, on the Mac mini's CI runner (quality.yml's mac-test runs
# it first), where a run killed midway can't clean up after itself (Scripts/test-tmpdir.sh) and older runs left one
# folder per test. Only names the tests make: a run's own folder (allinoneime-tests.*), and a name that is a prefix the
# tests give FileManager's temporary directory, then -, _ or ., a UUID, and an extension at most. Nothing outside TMPDIR,
# never Kiro's or Apple's own (kiro*, com.apple*). `--dry-run` lists instead of removing.
# Two names aren't the tests' alone, and have a rule of their own: mktemp's default (tmp.XXXXXXXXXX: the repository's
# scripts make it, and so may anything else) goes after 24 hours, and Swift's swift-generated-sources, which every
# compile on this Mac shares, stays, less its files older than 6 hours.
# Nothing of a run going on: a name goes only when it was made, and anything in it last changed, before its limit, which
# is longer than any run (a test may date its folder in the past, or go on writing deep inside an old one).
set -eu
cd "$(dirname "$0")/.."
dir=${TMPDIR:-/tmp}
dry=${1:-}
# The tests: this package's, and the core's that `make test-mac` runs (in the core's checkout: Scripts/core-dir.sh; none
# when it isn't there yet).
core=$(Scripts/core-dir.sh 2>/dev/null) || core=
set -- Tests
[ -z "$core" ] || set -- Tests "$core/Tests"
in_temporary='((temporaryDirectory|NSTemporaryDirectory\(\))[^"]{0,80}|TestScratch\.temporary\()"[A-Za-z][A-Za-z0-9._-]{3,}'
own='^(kiro|com\.apple|swift-generated-sources)'
# The prefixes the tests name: in FileManager's temporary directory directly or through TestScratch; by name those
# whose calls span two lines or name them with a variable, the wire server's test mode, what the app's child makes
# (AllInOneIME-aws-samples), and what older runs left. Not the apps' own (Sources, the core's Sources).
prefixes=$( { grep -rhoE "$in_temporary" "$@" 2>/dev/null
    for name in source-compiler source-compiler-no_saved_state source-compiler-secure_input_off allinoneime-wire-settings \
        otherappfield-child otherapppoll-child magickey-only-one settings-sidebar AllInOneIME-aws-samples rime-user \
        rime-log keptfield-child ExternalDiskTests light-icons note-dest-acceptance fileread-order gpl-out-make; do echo "\"$name"; done; } |
    grep -oE '"[A-Za-z][A-Za-z0-9._-]+$' | tr -d '"' | sed -E 's/[-_.]+$//' | grep -viE "$own" | sort -u)
# The prefixes a test goes on with a variable ("round8-\(place)-\(UUID().uuidString)"): any words before the UUID.
varied=$(grep -rhoE "$in_temporary"'\\\([^U)]' "$@" 2>/dev/null |
    sed -E 's/.*"([^"\\]+)\\\(.$/\1/; s/[-_.]+$//' | grep -viE "$own" | sort -u) || varied=
uuid='[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}'
# One expression for every name, matched whole: a run's own folder, or a prefix, -, _ or ., a UUID and an extension at
# most (config-<UUID>.json), so another program's folder that merely starts the same way is left alone.
any_of() { printf '%s\n' "$1" | sed 's/[.]/\\./g' | paste -sd'|' -; }
# The Rime tests' folders end in the process's number, not a UUID.
names="allinoneime-tests\.[A-Za-z0-9]+|allinoneime-rime(-sync)?-tests-[0-9]+|($(any_of "$prefixes"))[-_.]$uuid(\.[A-Za-z0-9]+)?"
[ -z "$varied" ] || names="$names|($(any_of "$varied"))[-_.][A-Za-z0-9._-]+[-_.]$uuid(\.[A-Za-z0-9]+)?"
cd "$dir"
sweep() {    # sweep MINUTES NAMES
    find . -mindepth 1 -maxdepth 1 -mmin "+$1" -Bmin "+$1" 2>/dev/null | sed 's#^\./##' | grep -viE "$own" | grep -xE "$2" |
        while IFS= read -r name; do
            [ -z "$(find "./$name" \( -mmin "-$1" -o -Bmin "-$1" \) -print -quit 2>/dev/null)" ] || continue
            if [ "$dry" = --dry-run ]; then echo "$dir/$name"; else rm -rf "./$name"; fi
        done
}
sweep 360 "$names"
sweep 1440 'tmp\.[A-Za-z0-9]{10}'
if [ -d swift-generated-sources ] && [ ! -L swift-generated-sources ]; then
    if [ "$dry" = --dry-run ]; then action=-print; else action=-delete; fi
    find swift-generated-sources -mindepth 1 -type f -mmin +360 -Bmin +360 "$action" 2>/dev/null || true
fi
