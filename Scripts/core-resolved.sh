#!/bin/sh
# The core's pin as committed, then SwiftPM's checkout of it (`make core-resolved`: first in `make lint`, and CI's
# mac-test runs it before `make test-mac`):
#   - Package.swift and Package.resolved agree (Scripts/check-core-pin.sh --offline), checked before SwiftPM reads them:
#     SwiftPM rewrites Package.resolved to fit Package.swift without a word (a coreRevision changed and the old
#     Package.resolved left alone: `swift package show-dependencies` pinned the new commit and rewrote the file), and
#     everything after it would check the rewritten file;
#   - `swift package resolve` leaves Package.resolved as it is: when it changes it, the committed file isn't what builds;
#   - the core's folder the build uses (Scripts/core-dir.sh) is SwiftPM's checkout, at the pinned commit, with nothing
#     changed in it (CI keeps .build between runs, from other pins too). In its place a `swift package edit` clone or
#     $ALLINONEIME_CORE_DIR is the local way to build on a change of the core: it fails in CI ($CI=true) and is only
#     reported elsewhere. While the core is edited this fails at once: SwiftPM drops the core's pin from
#     Package.resolved when it resolves then, so these checks are for after `swift package unedit allinoneime-core`.
#
#   Scripts/core-resolved.sh
set -eu
cd "$(dirname "$0")/.."
fail() { echo "core-resolved: $*" >&2; exit 1; }

Scripts/check-core-pin.sh --offline
if [ -f .build/workspace-state.json ] && python3 -c '
import json, sys
state = json.load(open(".build/workspace-state.json"))
sys.exit(0 if any(d["packageRef"]["identity"] == "allinoneime-core" and d["state"]["name"] == "edited"
                  for d in state["object"]["dependencies"]) else 1)' 2>/dev/null; then
    fail "the core is edited (swift package edit): the pinned checks run after swift package unedit allinoneime-core (then git checkout -- Package.resolved if it changed)"
fi

before=$(mktemp "${TMPDIR:-/tmp}/allinoneime-resolved.XXXXXX")
trap 'rm -f "$before"' EXIT
cp Package.resolved "$before"
swift package resolve || fail "swift package resolve failed"
if ! cmp -s "$before" Package.resolved; then
    diff -u "$before" Package.resolved >&2 || true
    fail "swift package resolve changed Package.resolved (above): the committed file doesn't fit Package.swift. Check that the pin is the one you meant, then commit Package.resolved as it is now (or set Package.swift back)"
fi

dir=$(Scripts/core-dir.sh)
checkout=.build/checkouts/AllInOneIME-Core
if [ ! -d "$checkout" ] || [ "$(cd "$dir" && pwd -P)" != "$(cd "$checkout" && pwd -P)" ]; then
    [ "${CI:-}" != true ] || fail "the build uses $dir, not SwiftPM's checkout of the pin ($checkout): CI builds the pinned core only"
    echo "core-resolved: the build uses $dir in place of the pinned core (swift package edit, or ALLINONEIME_CORE_DIR)"
    exit 0
fi
revision=$(python3 -c '
import json
print(next(p["state"]["revision"] for p in json.load(open("Package.resolved"))["pins"] if p["identity"] == "allinoneime-core"))')
head=$(git -C "$checkout" rev-parse HEAD) || fail "can't read $checkout's commit"
[ "$head" = "$revision" ] || fail "$checkout is at $head, not the pinned $revision: rm -rf $checkout, then swift package resolve"
changed=$(git -C "$checkout" status --porcelain --untracked-files=all) || fail "can't read $checkout's status"
[ -z "$changed" ] || fail "$checkout has changes (a pinned checkout is never edited: swift package edit for that):
$changed"
echo "core-resolved: Package.resolved is as committed; $checkout is at the pin ($revision), unchanged"
