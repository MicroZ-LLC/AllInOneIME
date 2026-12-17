#!/bin/sh
# The core's pin (`make core-pin`, part of `make lint`; needs the network). Package.swift depends on the Core repository
# (MicroZ-LLC/AllInOneIME-Core) by URL, Package.resolved holds the commit: during a cycle a revision, at release the
# version (`exact:`), tagged vX.Y.Z on that commit. This checks, against the Core repository:
#   - the pinned commit is on the Core repository's release-X.Y.Z (a commit of a merged Core PR: a Mac PR pinned to an
#     unmerged one fails here until that PR is merged, so it can't merge first; Core merges with merge commits, so a
#     merged PR's head stays on the branch);
#   - with --base REF (CI: the PR's base), it descends from REF's pin: the pin never moves back (a Core PR merged in
#     between: pin the Core repository's release head again);
#   - going into mainline (the release PR, a push to mainline): Package.swift pins `exact: "X.Y.Z"`, X.Y.Z is the
#     pinned core's AppVersion.string, and the Core repository's tag vX.Y.Z is the pinned commit.
# X.Y.Z is the release the change goes into: from --base (origin/release-X.Y.Z), else the branch (release-X.Y.Z, or
# X.Y.Z/<slug> as the pipeline's and the agents' branches are named), else CI's ($GITHUB_BASE_REF, $GITHUB_REF_NAME);
# into mainline, the pinned core's AppVersion.string. $ALLINONEIME_CORE_REMOTE names another repository to ask (a
# test's).
#
#   Scripts/check-core-pin.sh [--base REF]
set -eu
cd "$(dirname "$0")/.."
base=
case ${1:-} in
--base) [ $# -eq 2 ] || { echo "usage: $0 [--base REF]" >&2; exit 2; }; base=$2 ;;
'') ;;
*) echo "usage: $0 [--base REF]" >&2; exit 2 ;;
esac

fail() { echo "core-pin: $*" >&2; exit 1; }

# The pin of the core in a Package.resolved (its text on stdin): "REVISION VERSION LOCATION" (VERSION "-" when none), or
# nothing when it has none; fails when it is pinned to a branch.
pin() {
    python3 -c '
import json, sys
text = sys.stdin.read()
pins = json.loads(text).get("pins", []) if text.strip() else []
for pin in pins:
    if pin.get("identity") == "allinoneime-core":
        state = pin.get("state", {})
        if "branch" in state:
            sys.exit("core-pin: the core is pinned to a branch (%s): pin a revision, or a version at release" % state["branch"])
        print(state.get("revision", ""), state.get("version") or "-", pin.get("location", ""))'
}

pinned=$(pin <Package.resolved) || exit 1
set -- $pinned
[ $# -eq 3 ] || fail "Package.resolved has no pin for allinoneime-core: run swift package resolve, and commit it"
revision=$1 version=$2 location=$3
printf '%s\n' "$revision" | grep -Eqx '[0-9a-f]{40}' || fail "the core's pin isn't a commit: $revision"
remote=${ALLINONEIME_CORE_REMOTE:-$location}

# The branch the change goes into (or is on): the first of these that names a release, or mainline.
target=
for name in "${base#origin/}" "${GITHUB_BASE_REF:-}" "$(git symbolic-ref --quiet --short HEAD 2>/dev/null || true)" \
    "${GITHUB_REF_NAME:-}"; do
    case $name in mainline | release-[0-9]* | [0-9]*.[0-9]*/*) target=$name; break ;; esac
done
case $target in
mainline)
    # The released core: AppVersion.string of the pinned commit, which the core's checkout holds.
    core=$(Scripts/core-dir.sh) || fail "the core's checkout isn't there (swift package resolve)"
    release=$(sed -n 's/^ *public static let string = "\([^"]*\)".*/\1/p' "$core/Sources/AllInOneIMECore/AppVersion.swift")
    [ -n "$release" ] || fail "no AppVersion.string in $core/Sources/AllInOneIMECore/AppVersion.swift"
    grep -v '^ *//' Package.swift | grep -q 'exact:' ||
        fail "into mainline the core is pinned to its release: Package.swift needs exact: \"$release\" (the core's AppVersion.string), not a revision"
    [ "$version" = "$release" ] || fail "Package.resolved pins the core's version $version, not $release: run swift package resolve"
    ;;
release-[0-9]*) release=${target#release-} ;;
[0-9]*.[0-9]*/*) release=${target%%/*} ;;
*) fail "which release the change goes into isn't known (not on mainline, release-X.Y.Z or X.Y.Z/<slug>): give --base origin/release-X.Y.Z" ;;
esac

tmp=$(mktemp -d "${TMPDIR:-/tmp}/allinoneime-core-pin.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
git init -q --bare "$tmp/core.git"
core_git() { git -C "$tmp/core.git" "$@"; }
core_git fetch -q --no-tags "$remote" "+refs/heads/release-$release:refs/heads/release" 2>"$tmp/fetch" || {
    sed 's/^/  /' "$tmp/fetch" >&2
    fail "the Core repository ($remote) has no branch release-$release, or it couldn't be fetched"
}
head=$(core_git rev-parse release)
if ! core_git cat-file -e "$revision^{commit}" 2>/dev/null || ! core_git merge-base --is-ancestor "$revision" release; then
    fail "the pinned commit $revision isn't on the Core repository's release-$release (its head is $head): merge the core's PR first (with a merge commit), or pin a commit of that branch"
fi
echo "core-pin: $revision is on the Core repository's release-$release"

if [ "$target" = mainline ]; then
    tag=$(git ls-remote "$remote" "refs/tags/v$release" "refs/tags/v$release^{}" | awk '{ commit = $1 } END { print commit }')
    [ -n "$tag" ] || fail "the Core repository has no tag v$release: tag the pinned commit (README, Releasing a version)"
    [ "$tag" = "$revision" ] || fail "the Core repository's tag v$release is $tag, not the pinned commit $revision"
    echo "core-pin: the Core repository's tag v$release is the pinned commit"
fi

if [ -n "$base" ]; then
    git rev-parse --verify --quiet "$base^{commit}" >/dev/null || fail "no commit $base to compare the pin with"
    was=$(git show "$base:Package.resolved" 2>/dev/null | pin | cut -d' ' -f1)
    if [ -z "$was" ]; then
        echo "core-pin: $base pins no core (it had the core in its own folder): nothing to compare"
    elif ! core_git cat-file -e "$was^{commit}" 2>/dev/null || ! core_git merge-base --is-ancestor "$was" "$revision"; then
        fail "the pin moved back: $revision doesn't descend from $base's $was (another core PR merged since? pin the Core repository's release-$release head, $head, and run swift package resolve)"
    else
        echo "core-pin: it descends from $base's pin ($was)"
    fi
fi
