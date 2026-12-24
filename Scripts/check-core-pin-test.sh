#!/bin/sh
# Scripts/check-core-pin.sh against a fake Core repository (a local git repository in a scratch folder, named by
# $ALLINONEIME_CORE_REMOTE), with Package.swift and Package.resolved written apart (so that they can disagree): a pin
# on the release branch passes; one off it, one that disagrees with the other file, one with a short or symbolic
# commit, another requirement or another URL fails; a pin that moved back from its base fails (a PR's base, a push's
# previous commit, or the release branch as last fetched); `exact:` passes only for the release itself, tagged on the
# pinned commit; into mainline only a released core passes, `exact:` or the tagged commit as `revision:`; a malformed branch or base fails; and a git command that fails after its output (a broken connection
# once the fetch is in, a show cut short) fails the check. Offline. Run by `make core-pin` (part of `make lint`), before
# the check itself.
#
#   Scripts/check-core-pin-test.sh
set -eu
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/allinoneime-core-pin-test.XXXXXX")
trap 'rm -rf "$work"' EXIT
unset GITHUB_BASE_REF GITHUB_REF_NAME FAKE_GIT_FAIL
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid GIT_COMMITTER_NAME=test \
    GIT_COMMITTER_EMAIL=test@example.invalid GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
url=https://github.com/MicroZ-LLC/AllInOneIME-Core.git
failures=0
checks=0

# git, as the check runs it: when $FAKE_GIT_FAIL is part of its arguments, it runs, then fails as a broken connection
# would (its output, all of it, already given).
real_git=$(command -v git)
mkdir -p "$work/bin"
cat >"$work/bin/git" <<EOF
#!/bin/sh
if [ -n "\${FAKE_GIT_FAIL:-}" ]; then
    case " \$* " in *"\$FAKE_GIT_FAIL"*) "$real_git" "\$@"; echo "fatal: the remote end hung up unexpectedly" >&2; exit 128 ;; esac
fi
exec "$real_git" "\$@"
EOF
chmod +x "$work/bin/git"
PATH=$work/bin:$PATH

# The Core repository: release-0.7.8 is c1 (AppVersion 0.7.8, tagged v0.7.8); release-0.7.9 is c1-c2-c3 (AppVersion
# 0.7.9 from c2, tagged v0.7.9 on c3); c4 is an unmerged PR's.
core=$work/core
git init -q -b release-0.7.9 "$core"
mkdir -p "$core/Sources/AllInOneIMECore"
touch "$core/Package.swift"
for n in 1 2 3; do
    [ "$n" = 1 ] && v=0.7.8 || v=0.7.9
    printf 'public enum AppVersion {\n    public static let string = "%s"\n}\n' "$v" >"$core/Sources/AllInOneIMECore/AppVersion.swift"
    echo "$n" >"$core/file" && git -C "$core" add -A && git -C "$core" commit -qm "c$n"
done
c1=$(git -C "$core" rev-parse HEAD~2) c2=$(git -C "$core" rev-parse HEAD~1) c3=$(git -C "$core" rev-parse HEAD)
git -C "$core" branch release-0.7.8 "$c1" && git -C "$core" tag v0.7.8 "$c1" && git -C "$core" tag v0.7.9 "$c3"
git -C "$core" checkout -qb pr
echo 4 >"$core/file" && git -C "$core" commit -qam c4
c4=$(git -C "$core" rev-parse HEAD)
git -C "$core" checkout -q release-0.7.9
export ALLINONEIME_CORE_REMOTE="$core"

# The macOS shell's repository, on 0.7.9/change.
mac=$work/mac
git init -q -b 0.7.9/change "$mac"
mkdir -p "$mac/Scripts"
cp "$here/check-core-pin.sh" "$mac/Scripts/"
echo .build/ >"$mac/.gitignore"

# manifest REQUIREMENT [URL]: Package.swift with the core's dependency, coreRevision a constant of c3 (as the real one).
manifest() {
    printf '// .package(url: "https://example.invalid/old.git", exact: "1.0.0") in a comment counts for nothing\nlet coreRevision = "%s"\nlet package = Package(dependencies: [.package(url: "%s", %s)])\n' \
        "$c3" "${2:-$url}" "$1" >"$mac/Package.swift"
}
# lockfile REVISION [VERSION | branch:NAME | none | -] [LOCATION]: Package.resolved pinning REVISION (with a version, a
# branch, or no pin at all).
lockfile() {
    state="\"revision\" : \"$1\""
    case ${2:--} in
    branch:*) state="\"branch\" : \"${2#branch:}\", $state" ;;
    none | -) ;;
    *) state="$state, \"version\" : \"$2\"" ;;
    esac
    if [ "${2:-}" = none ]; then
        printf '{ "pins" : [ ], "version" : 3 }\n' >"$mac/Package.resolved"
    else
        printf '{ "pins" : [ { "identity" : "allinoneime-core", "kind" : "remoteSourceControl", "location" : "%s", "state" : { %s } } ], "version" : 3 }\n' \
            "${3:-$url}" "$state" >"$mac/Package.resolved"
    fi
}
# revision COMMIT: a matching pair pinning COMMIT; release VERSION COMMIT: a matching pair, exact: VERSION at COMMIT.
revision() { manifest "revision: \"$1\""; lockfile "$1"; }
release() { manifest "exact: \"$1\""; lockfile "$2" "$1"; }

# version X.Y.Z: this app's version (Resources/Info.plist).
version() {
    mkdir -p "$mac/Resources"
    printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>CFBundleShortVersionString</key><string>%s</string></dict></plist>\n' \
        "$1" >"$mac/Resources/Info.plist"
}

# base NAME: a commit of the shell's, as it is now; $NAME is that commit.
base() {
    git -C "$mac" add -A && git -C "$mac" commit -qm "$1" && eval "$(echo "$1" | tr - _)=\$(git -C \"\$mac\" rev-parse HEAD)"
}

# expect WHAT pass|fail[~WHY] [ARGUMENT…]: check-core-pin.sh's verdict on the shell's repository as it is (and, for a
# failure, that its message has WHY: it failed for that reason, not another).
expect() {
    what=$1 want=${2%%~*} why=
    case $2 in *~*) why=${2#*~} ;; esac
    shift 2
    checks=$((checks + 1))
    if (cd "$mac" && Scripts/check-core-pin.sh "$@") >"$work/out" 2>&1; then got=pass; else got=fail; fi
    if [ "$got" = fail ] && [ -n "$why" ] && ! grep -Fq -- "$why" "$work/out"; then got="fail for another reason"; fi
    if [ "$got" = "$want" ]; then
        echo "✔ $what: $got"
    else
        echo "✘ $what: $got, not $want"
        sed 's/^/    /' "$work/out"
        failures=$((failures + 1))
    fi
}

# Bases: from before the split (the core in Core/, no pin), one with no pin and no Core/, one whose Package.resolved is
# broken, and two pins.
mkdir -p "$mac/Core" && touch "$mac/Core/Package.swift"
revision "$c2"; lockfile "$c2" none; base pre-split
git -C "$mac" rm -rqf Core
base no-pin
printf '{ "pins" : [ \n' >"$mac/Package.resolved"; base broken
revision "$c2"; base older
revision "$c3"; base newer

# The pair (offline as well).
revision "$c2"; expect "a commit on release-0.7.9" pass
revision "$c3"; expect "release-0.7.9's head" pass
manifest "revision: coreRevision"; lockfile "$c3"; expect "revision: a constant of the commit" pass
expect "the pair alone" pass --offline
revision "$c4"; expect "an unmerged PR's head" "fail~isn't on the Core repository's release-0.7.9"
manifest "revision: \"$c3\""; lockfile "$c2"; expect "Package.swift and Package.resolved disagree" "fail~run swift package resolve"
expect "the pair alone, disagreeing" "fail~run swift package resolve" --offline
manifest "revision: \"$(printf %.12s "$c3")\""; lockfile "$c3"; expect "a short revision" "fail~a full 40-hex commit"
manifest 'revision: "release-0.7.9"'; lockfile "$c3"; expect "a symbolic revision" "fail~a full 40-hex commit"
lockfile "$(printf %.12s "$c3")"; manifest "revision: \"$c3\""; expect "a short commit in Package.resolved" "fail~isn't a full commit"
manifest 'branch: "release-0.7.9"'; lockfile "$c3" branch:release-0.7.9; expect "a branch" 'fail~requirement for the core is `branch:'
manifest 'from: "0.7.9"'; lockfile "$c3" 0.7.9; expect "from: (a range)" 'fail~requirement for the core is `from:'
manifest "revision: \"$c3\""; lockfile "$c3" none; expect "no pin in Package.resolved" "fail~0 pins of allinoneime-core"
manifest "revision: \"$c3\"" https://github.com/someone/AllInOneIME-Core.git; lockfile "$c3"; expect "another URL in Package.swift" "fail~takes the core from https://github.com/someone"
manifest "revision: \"$c3\""; lockfile "$c3" - https://github.com/someone/AllInOneIME-Core.git; expect "another location in Package.resolved" "fail~pins the core from"
printf 'let package = Package(dependencies: [.package(path: "../AllInOneIME-Core")])\n' >"$mac/Package.swift"; lockfile "$c3"
expect "the core from a folder" "fail~from a folder"

# exact: on a cycle: only the release's own, tagged.
release 0.7.8 "$c1"; expect "on 0.7.9's cycle, 0.7.8's exact:" "fail~another release's"
release 0.7.9 "$c3"; expect "on 0.7.9's cycle, its own release, tagged on the pinned commit" pass
manifest 'exact: "0.7.9"'; lockfile "$c3"; expect "exact: and a lockfile without the version" "fail~pins the core's version 0.7.9, Package.resolved None"

# Never back: from a PR's base, a push's previous commit, the release branch as last fetched.
revision "$c3"; expect "descends from the base's pin" pass --base "$older"
revision "$c3"; expect "the base's own pin" pass --base "$newer"
revision "$c2"; expect "moved back from the base's pin" "fail~the pin moved back" --base "$newer"
revision "$c2"; expect "a base from before the split" pass --base "$pre_split"
revision "$c2"; expect "a base with no pin, not from before the split" "fail~isn't from before the split" --base "$no_pin"
revision "$c2"; expect "a base whose Package.resolved is broken" "fail~can't be read" --base "$broken"
revision "$c2"; expect "a push's previous commit, newer" "fail~the pin moved back" --base "$newer"
revision "$c3"; expect "a push's previous commit, older" pass --base "$older"
FAKE_GIT_FAIL="show $older:"; export FAKE_GIT_FAIL
revision "$c3"; expect "reading the base's Package.resolved fails after its output" "fail~couldn't read" --base "$older"
unset FAKE_GIT_FAIL
revision "$c3"; expect "and once git works again" pass --base "$older"
git -C "$mac" update-ref refs/remotes/origin/release-0.7.9 "$newer"
revision "$c2"; expect "no base given: back from origin/release-0.7.9" "fail~the pin moved back"
revision "$c3"; expect "no base given: origin/release-0.7.9's pin" pass
revision "$c3"; expect "the release --base names" pass --base origin/release-0.7.9

# Which release: malformed names fail instead of falling through.
revision "$c3"; expect "--base origin/feature" "fail~not origin/mainline" --base origin/feature
revision "$c3"; expect "--base origin/release-0.7" "fail~isn't release-X.Y.Z" --base origin/release-0.7
revision "$c3"; expect "--base and nothing" "fail~usage" --base
GITHUB_BASE_REF=release-next; export GITHUB_BASE_REF
revision "$c3"; expect "a PR into release-next" "fail~isn't release-X.Y.Z"
unset GITHUB_BASE_REF
git -C "$mac" checkout -qb 0.7/change
revision "$c3"; expect "the branch 0.7/change" "fail~isn't X.Y.Z/<slug>"
git -C "$mac" checkout -qb release-0.7.9x
revision "$c3"; expect "the branch release-0.7.9x" "fail~isn't release-X.Y.Z"
git -C "$mac" checkout -qb 0.7.10/change
revision "$c3"; expect "a release the Core repository has no branch for" "fail~release-0.7.10 couldn't be fetched"
git -C "$mac" checkout -q --detach
GITHUB_REF_NAME=release-0.7.9; export GITHUB_REF_NAME
revision "$c3"; expect "a push to release-0.7.9 (detached)" pass
unset GITHUB_REF_NAME
revision "$c3"; expect "detached, nothing named" "fail~which release"

# Into mainline: the release's version, tagged on the pinned commit.
git -C "$mac" checkout -qb mainline
release 0.7.9 "$c3"; expect "into mainline: the release's version, tagged on the pinned commit" pass
version 0.7.9
revision "$c3"; expect "into mainline: a revision, the commit of the app's version's tag" pass
revision "$c2"; expect "into mainline: a revision on the release branch, not the tagged one" "fail~not the pinned commit"
revision "$c1"; expect "into mainline: a revision of an earlier version" "fail~AppVersion.string is 0.7.8"
revision "$c4"; expect "into mainline: an unmerged PR's head" "fail~isn't on the Core repository's release-0.7.9"
version 0.7.8
revision "$c1"; expect "into mainline: 0.7.8's app with 0.7.8's commit" pass
revision "$c3"; expect "into mainline: 0.7.8's app with 0.7.9's commit" "fail~isn't on the Core repository's release-0.7.8"
version next
revision "$c3"; expect "into mainline: an app version that isn't one" "fail~not a version"
rm "$mac/Resources/Info.plist"
revision "$c3"; expect "into mainline: no Info.plist" "fail~can't read the app's version"
version 0.7.9
release 0.7.9 "$c2"; expect "into mainline: the tag on another commit" "fail~not the pinned commit"
release 0.7.9 "$c1"; expect "into mainline: AppVersion another version" "fail~AppVersion.string is 0.7.8"
git -C "$core" tag -d v0.7.9 >/dev/null
release 0.7.9 "$c3"; expect "into mainline: no tag" "fail~the tag v0.7.9 couldn't be fetched"
revision "$c3"; expect "into mainline: a revision, before the core is tagged" "fail~the tag v0.7.9 couldn't be fetched"
git -C "$core" tag -a -m "Release 0.7.9" v0.7.9 "$c3"
release 0.7.9 "$c3"; expect "into mainline: an annotated tag on the pinned commit" pass
revision "$c3"; expect "into mainline: a revision, an annotated tag on it" pass

# A command that fails once its output is in (and the base's Package.resolved above).
export FAKE_GIT_FAIL="refs/tags/v0.7.9"
release 0.7.9 "$c3"; expect "into mainline: the tag's fetch fails after it came" "fail~the tag v0.7.9 couldn't be fetched"
revision "$c3"; expect "into mainline: a revision, the tag's fetch fails after it came" "fail~the tag v0.7.9 couldn't be fetched"
export FAKE_GIT_FAIL="refs/heads/release-0.7.9"
release 0.7.9 "$c3"; expect "the release branch's fetch fails after it came" "fail~release-0.7.9 couldn't be fetched"
export FAKE_GIT_FAIL="show $c3:"
release 0.7.9 "$c3"; expect "reading AppVersion fails after its output" "fail~couldn't read the pinned core"

if [ "$failures" -gt 0 ]; then
    echo "check-core-pin-test: $failures of $checks failed (Scripts/check-core-pin.sh, or the table above, is wrong)" >&2
    exit 1
fi
echo "check-core-pin-test: all $checks passed"
