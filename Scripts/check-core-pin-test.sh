#!/bin/sh
# Scripts/check-core-pin.sh against a fake Core repository (a local git repository in a scratch folder, named by
# $ALLINONEIME_CORE_REMOTE): a pin on the release branch passes, one off it fails, a pin that moved back fails, and into
# mainline only the release's version, tagged on the pinned commit, passes. Offline. Run by `make core-pin` (part of
# `make lint`), before the check itself.
#
#   Scripts/check-core-pin-test.sh
set -eu
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/allinoneime-core-pin-test.XXXXXX")
trap 'rm -rf "$work"' EXIT
unset GITHUB_BASE_REF GITHUB_REF_NAME
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid GIT_COMMITTER_NAME=test \
    GIT_COMMITTER_EMAIL=test@example.invalid GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
failures=0
checks=0

# The Core repository: release-0.7.9 is c1-c2-c3 (AppVersion 0.7.9, tagged v0.7.9 on c3), and c4 is an unmerged PR's.
core=$work/core
git init -q -b release-0.7.9 "$core"
mkdir -p "$core/Sources/AllInOneIMECore"
touch "$core/Package.swift"
printf 'public enum AppVersion {\n    public static let string = "0.7.9"\n}\n' >"$core/Sources/AllInOneIMECore/AppVersion.swift"
for n in 1 2 3; do echo "$n" >"$core/file" && git -C "$core" add -A && git -C "$core" commit -qm "c$n"; done
c2=$(git -C "$core" rev-parse HEAD~1) c3=$(git -C "$core" rev-parse HEAD)
git -C "$core" tag v0.7.9
git -C "$core" checkout -qb pr
echo 4 >"$core/file" && git -C "$core" commit -qam c4
c4=$(git -C "$core" rev-parse HEAD)
git -C "$core" checkout -q release-0.7.9
export ALLINONEIME_CORE_REMOTE="$core" ALLINONEIME_CORE_DIR="$core"

# The macOS shell's repository, on 0.7.9/change: the script, and Package.swift and Package.resolved as `resolved` writes
# them.
mac=$work/mac
git init -q -b 0.7.9/change "$mac"
mkdir -p "$mac/Scripts"
cp "$here/check-core-pin.sh" "$here/core-dir.sh" "$mac/Scripts/"

# resolved REVISION [VERSION | branch:NAME | none]: Package.swift and Package.resolved pinning REVISION (by its version,
# a branch, or not at all).
resolved() {
    state="\"revision\" : \"$1\"" requirement="revision: \"$1\""
    case ${2:-} in
    branch:*) state="\"branch\" : \"${2#branch:}\", $state" requirement="branch: \"${2#branch:}\"" ;;
    none) ;;
    ?*) state="$state, \"version\" : \"$2\"" requirement="exact: \"$2\"" ;;
    esac
    printf 'let package = Package(dependencies: [.package(url: "https://example.invalid/Core.git", %s)])\n' \
        "$requirement" >"$mac/Package.swift"
    if [ "${2:-}" = none ]; then
        printf '{ "pins" : [ ], "version" : 3 }\n' >"$mac/Package.resolved"
    else
        printf '{ "pins" : [ { "identity" : "allinoneime-core", "kind" : "remoteSourceControl", "location" : %s, "state" : { %s } } ], "version" : 3 }\n' \
            '"https://example.invalid/Core.git"' "$state" >"$mac/Package.resolved"
    fi
}

# base NAME REVISION [VERSION | none]: a commit of the shell's tagged NAME, pinning REVISION.
base() {
    resolved "$2" "${3:-}"
    git -C "$mac" add -A && git -C "$mac" commit -qm "$1" && git -C "$mac" tag "$1"
}

# expect WHAT pass|fail [ARGUMENT…]: check-core-pin.sh's verdict on the shell's repository as it is.
expect() {
    what=$1 want=$2
    shift 2
    checks=$((checks + 1))
    if (cd "$mac" && Scripts/check-core-pin.sh "$@") >"$work/out" 2>&1; then got=pass; else got=fail; fi
    if [ "$got" = "$want" ]; then
        echo "✔ $what: $got"
    else
        echo "✘ $what: $got, not $want"
        sed 's/^/    /' "$work/out"
        failures=$((failures + 1))
    fi
}

base no-pin "$c2" none
base older "$c2"
base newer "$c3"

resolved "$c2"; expect "a commit on release-0.7.9" pass
resolved "$c3"; expect "release-0.7.9's head" pass
resolved "$c4"; expect "an unmerged PR's head" fail
resolved "$c3" branch:release-0.7.9; expect "a branch" fail
resolved "$c3" none; expect "no pin" fail
resolved "$c3"; expect "descends from the base's pin" pass --base older
resolved "$c3"; expect "the base's own pin" pass --base newer
resolved "$c2"; expect "moved back from the base's pin" fail --base newer
resolved "$c2"; expect "a base that pins no core" pass --base no-pin
git -C "$mac" checkout -qb 0.7.10/change
resolved "$c3"; expect "a release the Core repository has no branch for" fail
git -C "$mac" update-ref refs/remotes/origin/release-0.7.9 newer
resolved "$c3"; expect "the release --base names (not the branch's)" pass --base origin/release-0.7.9
git -C "$mac" checkout -qb mainline
resolved "$c3" 0.7.9; expect "into mainline: the release's version, tagged on the pinned commit" pass
resolved "$c3"; expect "into mainline: a revision" fail
resolved "$c2" 0.7.9; expect "into mainline: the tag on another commit" fail
resolved "$c3" 0.7.8; expect "into mainline: another version than the core's" fail
git -C "$core" tag -d v0.7.9 >/dev/null
resolved "$c3" 0.7.9; expect "into mainline: no tag" fail
git -C "$core" tag -a -m "Release 0.7.9" v0.7.9 "$c3"
resolved "$c3" 0.7.9; expect "into mainline: an annotated tag on the pinned commit" pass

if [ "$failures" -gt 0 ]; then
    echo "check-core-pin-test: $failures of $checks failed (Scripts/check-core-pin.sh, or the table above, is wrong)" >&2
    exit 1
fi
echo "check-core-pin-test: all $checks passed"
