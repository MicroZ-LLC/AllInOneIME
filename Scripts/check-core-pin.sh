#!/bin/sh
# The core's pin (`make core-pin`, part of `make lint`; needs the network). Package.swift depends on the Core repository
# (MicroZ-LLC/AllInOneIME-Core) by its URL, and Package.resolved holds the commit. This checks:
#   - the pair, before SwiftPM can touch it (offline): one dependency on the core, at exactly CORE_URL, with
#     `revision:` (a full 40-hex commit, written out or a `let` constant's) or `exact:` (a version); Package.resolved's
#     pin of allinoneime-core at the same URL, at that commit (or, for `exact:`, that version and a full commit);
#   - the pinned commit is on the Core repository's release-X.Y.Z (a commit of a merged Core PR: a Mac PR pinned to an
#     unmerged one fails here until that PR is merged, so it can't merge first; Core merges with merge commits, so a
#     merged PR's head stays on the branch);
#   - going into mainline (the release PR, once it is published, or a push to mainline) the pin is a released core: the
#     Core repository's tag vX.Y.Z is the pinned commit, whose AppVersion.string is X.Y.Z. `revision:` says that as well
#     as `exact:` (X.Y.Z is then this app's version, Resources/Info.plist), so the commit the release was built from
#     goes in as it is: the release pipeline takes a `revision:` pin only, and the core is tagged after it;
#   - `exact:` on a cycle only for the release itself, checked the same way: its version is X.Y.Z (an earlier release's
#     pin fails);
#   - it never moves back: it descends from the base's pin (--base REF; with none, origin/release-X.Y.Z, or
#     origin/mainline, as last fetched, when there is one). A base may lack a pin only when it is from before the split
#     (it has Core/Package.swift: the core was in its own folder).
# X.Y.Z, the release the change goes into: from --base (origin/release-X.Y.Z or origin/mainline), else
# $GITHUB_BASE_REF (CI, a PR), else the branch checked out (release-X.Y.Z, or X.Y.Z/<slug> as the pipeline's and the
# agents' branches are named), else $GITHUB_REF_NAME (CI, a push); into mainline, the version `exact:` names, or the
# app's (Resources/Info.plist) for `revision:`. A name that looks like one of these but isn't well formed fails. Every
# git command's status is checked before its output is used: a failed fetch, ls or show is a failure, never a pass. The Core repository's objects are kept in
# .build/core-pin.git (blobs only when needed): a later run fetches only what is new. $ALLINONEIME_CORE_REMOTE names
# another repository to fetch from (a test's); Package.swift must still name CORE_URL.
#
#   Scripts/check-core-pin.sh [--base REF]   the whole check; REF a branch (above) or a commit (a push's previous one)
#   Scripts/check-core-pin.sh --offline      the pair alone: no network, no SwiftPM
set -eu
cd "$(dirname "$0")/.."
CORE_URL=https://github.com/MicroZ-LLC/AllInOneIME-Core.git

usage() { echo "usage: $0 [--base REF | --offline]" >&2; exit 2; }
base= offline=
case $# in
0) ;;
1) [ "$1" = --offline ] || usage; offline=1 ;;
2) { [ "$1" = --base ] && [ -n "$2" ]; } || usage; base=$2 ;;
*) usage ;;
esac

fail() { echo "core-pin: $*" >&2; exit 1; }
is_commit() { printf '%s\n' "$1" | grep -Eqx '[0-9a-f]{40}'; }
is_version() { printf '%s\n' "$1" | grep -Eqx '[0-9]+(\.[0-9]+){2,3}'; }

# The pair: prints "KIND VALUE REVISION" (KIND revision or exact; VALUE the manifest's commit or version; REVISION the
# lockfile's commit), or fails saying what is wrong.
pair() {
    python3 - "$CORE_URL" Package.swift Package.resolved <<'EOF'
import json, re, sys
url, manifest_path, resolved_path = sys.argv[1:4]

def die(message):
    sys.exit("core-pin: " + message)

def code_of(text):
    """The manifest without its comments (string literals kept as they are)."""
    out, i, n = [], 0, len(text)
    while i < n:
        if text[i] == '"':
            j = i + 1
            while j < n and text[j] != '"':
                j += 2 if text[j] == "\\" else 1
            out.append(text[i:j + 1])
            i = j + 1
        elif text.startswith("//", i):
            j = text.find("\n", i)
            i = n if j < 0 else j
        elif text.startswith("/*", i):
            j = text.find("*/", i + 2)
            if j < 0:
                die("Package.swift has a comment that doesn't end")
            i = j + 2
        else:
            out.append(text[i])
            i += 1
    return "".join(out)

def calls(code):
    """The argument text of each `.package(...)`."""
    for match in re.finditer(r"\.package\s*\(", code):
        depth, i = 1, match.end()
        while i < len(code) and depth:
            depth += {"(": 1, ")": -1}.get(code[i], 0)
            i += 1
        yield code[match.end():i - 1].strip()

try:
    code = code_of(open(manifest_path, encoding="utf-8").read())
except OSError as error:
    die(f"can't read Package.swift: {error}")
constants = {}
for name, value in re.findall(r'\b(?:let|var)\s+(\w+)\s*(?::\s*String\s*)?=\s*"([^"\\]*)"', code):
    constants.setdefault(name, []).append(value)

def value_of(token):
    if token.startswith('"'):
        return token[1:-1]
    values = constants.get(token, [])
    if len(values) != 1:
        die(f"Package.swift: {token} isn't one string constant")
    return values[0]

found = []
for arguments in calls(code):
    path = re.match(r'(?:name:\s*"[^"]*"\s*,\s*)?path:\s*("[^"]*"|\w+)', arguments)
    if path:
        if value_of(path.group(1)).rstrip("/").rsplit("/", 1)[-1].lower() == "allinoneime-core":
            die("Package.swift takes the core from a folder (.package(path:)): depend on " + url +
                " and use swift package edit allinoneime-core --path <clone> to build on a local one")
        continue
    dependency = re.match(r'url:\s*("[^"]*"|\w+)\s*,\s*(.*)$', arguments, re.S)
    if not dependency:
        continue
    location = value_of(dependency.group(1))
    if re.sub(r"(\.git)?/?$", "", location.rstrip("/")).rsplit("/", 1)[-1].lower() == "allinoneime-core":
        found.append((location, dependency.group(2).strip()))
if len(found) != 1:
    die(f"Package.swift has {len(found)} dependencies on the core, not one (.package(url: \"{url}\", revision: ...))")
location, requirement = found[0]
if location != url:
    die(f"Package.swift takes the core from {location}, not {url}")
pinned = re.fullmatch(r'(\w+)\s*:\s*("[^"]*"|\w+)', requirement)
if not pinned or pinned.group(1) not in ("revision", "exact"):
    die(f"Package.swift's requirement for the core is `{requirement}`: pin `revision:` (a full commit), or `exact:` "
        "(a released version)")
kind, value = pinned.group(1), value_of(pinned.group(2))
if kind == "revision" and not re.fullmatch(r"[0-9a-f]{40}", value):
    die(f"Package.swift pins the core's revision {value!r}: a full 40-hex commit, not a short or symbolic name")
if kind == "exact" and not re.fullmatch(r"[0-9]+(\.[0-9]+){2,3}", value):
    die(f"Package.swift pins the core's version {value!r}: not a version")

try:
    pins = json.load(open(resolved_path, encoding="utf-8")).get("pins", [])
except (OSError, ValueError, AttributeError) as error:
    die(f"can't read Package.resolved: {error}")
cores = [pin for pin in pins if isinstance(pin, dict) and pin.get("identity") == "allinoneime-core"]
if len(cores) != 1:
    die(f"Package.resolved has {len(cores)} pins of allinoneime-core, not one: run swift package resolve, and commit it")
pin = cores[0]
state = pin.get("state") or {}
if pin.get("kind") != "remoteSourceControl" or str(pin.get("location", "")).lower() != url.lower():
    die(f"Package.resolved pins the core from {pin.get('location')!r} ({pin.get('kind')}), not {url}")
if "branch" in state:
    die(f"Package.resolved pins the core to a branch ({state['branch']}): pin a revision, or a released version")
revision = str(state.get("revision", ""))
if not re.fullmatch(r"[0-9a-f]{40}", revision):
    die(f"Package.resolved's pin of the core isn't a full commit: {revision!r}")
if kind == "revision" and (revision != value or state.get("version")):
    die(f"Package.swift pins the core's revision {value}, Package.resolved {revision} "
        f"(version {state.get('version')}): run swift package resolve, and commit it")
if kind == "exact" and state.get("version") != value:
    die(f"Package.swift pins the core's version {value}, Package.resolved {state.get('version')}: run swift package "
        "resolve, and commit it")
print(kind, value, revision)
EOF
}

# The commit a Package.resolved (the file $1) pins the core to, or nothing when it has no pin of it.
was_pinned() {
    python3 - "$1" <<'EOF'
import json, re, sys
try:
    pins = json.load(open(sys.argv[1], encoding="utf-8")).get("pins", [])
except (OSError, ValueError, AttributeError) as error:
    sys.exit(f"core-pin: the base's Package.resolved can't be read: {error}")
cores = [pin for pin in pins if isinstance(pin, dict) and pin.get("identity") == "allinoneime-core"]
if len(cores) > 1:
    sys.exit("core-pin: the base's Package.resolved pins allinoneime-core more than once")
revision = str((cores[0].get("state") or {}).get("revision", "")) if cores else ""
if cores and not re.fullmatch(r"[0-9a-f]{40}", revision):
    sys.exit(f"core-pin: the base's pin of the core isn't a full commit: {revision!r}")
print(revision)
EOF
}

# This app's version, as Resources/Info.plist has it.
app_version() {
    python3 - Resources/Info.plist <<'EOF'
import plistlib, re, sys
try:
    with open(sys.argv[1], "rb") as file:
        version = str(plistlib.load(file).get("CFBundleShortVersionString"))
except Exception as error:
    sys.exit(f"core-pin: can't read the app's version in {sys.argv[1]}: {error}")
if not re.fullmatch(r"[0-9]+(\.[0-9]+){2,3}", version):
    sys.exit(f"core-pin: {sys.argv[1]}'s CFBundleShortVersionString is {version!r}: not a version")
print(version)
EOF
}

pinned=$(pair) || exit 1
# shellcheck disable=SC2086 # three words
set -- $pinned
kind=$1 value=$2 revision=$3
if [ -n "$offline" ]; then
    echo "core-pin: Package.swift and Package.resolved agree: the core at $kind $value ($revision)"
    exit 0
fi

# A branch's name as a target: mainline, release-X.Y.Z or X.Y.Z/<slug> (prints mainline or release-X.Y.Z); nothing for a
# name that is none of these; fails for one that looks like one but isn't well formed.
target_of() {
    case $1 in
    mainline) echo mainline ;;
    release-*)
        is_version "${1#release-}" || fail "the branch $1 isn't release-X.Y.Z"
        echo "$1" ;;
    [0-9]*.*/*)
        version=${1%%/*} slug=${1#*/}
        { is_version "$version" && printf '%s\n' "$slug" | grep -Eqx '[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)*'; } ||
            fail "the branch $1 isn't X.Y.Z/<slug>"
        echo "release-$version" ;;
    esac
}

target= base_commit=
if [ -n "$base" ]; then
    if is_commit "$base"; then
        base_commit=$base
    else
        case ${base#origin/} in
        mainline | release-*) target=$(target_of "${base#origin/}") ;;
        esac
        [ -n "$target" ] || fail "--base $base: not origin/mainline, origin/release-X.Y.Z or a full commit"
        base_commit=$base
    fi
fi
if [ -z "$target" ] && [ -n "${GITHUB_BASE_REF:-}" ]; then
    case $GITHUB_BASE_REF in
    mainline | release-*) target=$(target_of "$GITHUB_BASE_REF") ;;
    *) fail "the PR goes into $GITHUB_BASE_REF: only mainline and release-X.Y.Z are checked" ;;
    esac
fi
if [ -z "$target" ]; then
    branch=$(git symbolic-ref --quiet --short HEAD) || branch=
    target=$(target_of "$branch")
fi
if [ -z "$target" ] && [ -n "${GITHUB_REF_NAME:-}" ]; then
    target=$(target_of "$GITHUB_REF_NAME")
fi
case $target in
mainline)
    if [ "$kind" = exact ]; then
        release=$value
    else
        release=$(app_version) || exit 1
    fi ;;
release-*)
    release=${target#release-}
    [ "$kind" = revision ] || [ "$value" = "$release" ] ||
        fail "on $target's cycle the core is pinned by revision: exact: \"$value\" is another release's (only $release's own release pins exact: \"$release\")" ;;
*) fail "which release the change goes into isn't known (not on mainline, release-X.Y.Z or X.Y.Z/<slug>): give --base origin/release-X.Y.Z" ;;
esac
if [ -z "$base_commit" ] && [ -z "$base" ]; then
    # No base given: the branch it goes into, as last fetched, when there is one.
    if git rev-parse --verify --quiet "refs/remotes/origin/$target^{commit}" >/dev/null; then
        base_commit=origin/$target
    else
        echo "core-pin: no origin/$target here: not compared with an earlier pin (git fetch origin $target, or --base)"
    fi
fi

# The Core repository's objects, kept: blobs are fetched only when one is read.
remote=${ALLINONEIME_CORE_REMOTE:-$CORE_URL}
store=.build/core-pin.git
tmp=$(mktemp -d "${TMPDIR:-/tmp}/allinoneime-core-pin.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
core_git() { git -C "$store" "$@"; }
if [ ! -f "$store/HEAD" ]; then
    mkdir -p .build && rm -rf "$store" && git init -q --bare "$store" || fail "couldn't make $store"
fi
if core_git remote get-url origin >/dev/null 2>&1; then
    core_git remote set-url origin "$remote" || fail "couldn't set $store's remote"
else
    core_git remote add origin "$remote" || fail "couldn't set $store's remote"
fi
# fetch WHAT REFSPEC: fails (with git's message) unless git says it fetched.
fetch() {
    what=$1
    shift
    core_git fetch -q --no-tags --filter=blob:none origin "$@" 2>"$tmp/fetch" || {
        sed 's/^/  /' "$tmp/fetch" >&2
        fail "$what couldn't be fetched from the Core repository ($remote)"
    }
}
fetch "release-$release" "+refs/heads/release-$release:refs/remotes/origin/release-$release"
head=$(core_git rev-parse --verify --quiet "refs/remotes/origin/release-$release^{commit}") ||
    fail "the Core repository's release-$release wasn't fetched"
on_branch() {  # COMMIT: 0 when on release-$release's history, 1 when not; fails when git can't tell
    core_git cat-file -e "$1^{commit}" 2>/dev/null || return 1
    status=0
    core_git merge-base --is-ancestor "$1" "$head" || status=$?
    [ "$status" -le 1 ] || fail "couldn't compare $1 with the Core repository's release-$release"
    return "$status"
}
on_branch "$revision" ||
    fail "the pinned commit $revision isn't on the Core repository's release-$release (its head is $head): merge the core's PR first (with a merge commit), or pin a commit of that branch"
echo "core-pin: $revision is on the Core repository's release-$release"

if [ "$kind" = exact ] || [ "$target" = mainline ]; then
    source=$(core_git show "$revision:Sources/AllInOneIMECore/AppVersion.swift" 2>"$tmp/show") || {
        sed 's/^/  /' "$tmp/show" >&2
        fail "couldn't read the pinned core's Sources/AllInOneIMECore/AppVersion.swift"
    }
    version=$(printf '%s\n' "$source" | sed -n 's/^ *public static let string = "\([^"]*\)".*/\1/p')
    [ "$version" = "$release" ] ||
        fail "the core is pinned as the release $release, but the pinned core's AppVersion.string is ${version:-missing}"
    [ "$kind" = exact ] ||
        echo "core-pin: into mainline the core is a released one: its tag v$release, made once the release is published"
    core_git update-ref -d "refs/tags/v$release" 2>/dev/null || true
    fetch "the tag v$release" "+refs/tags/v$release:refs/tags/v$release"
    tagged=$(core_git rev-parse --verify --quiet "refs/tags/v$release^{commit}") || fail "the tag v$release wasn't fetched"
    [ "$tagged" = "$revision" ] || fail "the Core repository's tag v$release is $tagged, not the pinned commit $revision"
    echo "core-pin: the Core repository's tag v$release is the pinned commit, whose AppVersion.string is $release"
fi

if [ -n "$base_commit" ]; then
    git rev-parse --verify --quiet "$base_commit^{commit}" >/dev/null || fail "no commit $base_commit to compare the pin with"
    was=
    if git cat-file -e "$base_commit:Package.resolved" 2>/dev/null; then
        git show "$base_commit:Package.resolved" >"$tmp/base.resolved" || fail "couldn't read $base_commit's Package.resolved"
        was=$(was_pinned "$tmp/base.resolved") || exit 1
    fi
    if [ -z "$was" ]; then
        git cat-file -e "$base_commit:Core/Package.swift" 2>/dev/null ||
            fail "$base_commit pins no core, and isn't from before the split (no Core/Package.swift there): its Package.resolved is missing or has no pin of allinoneime-core"
        echo "core-pin: $base_commit pins no core (it had the core in its own folder): nothing to compare"
    elif [ "$was" = "$revision" ]; then
        echo "core-pin: the same pin as $base_commit's"
    elif on_branch "$was" && core_git merge-base --is-ancestor "$was" "$revision"; then
        echo "core-pin: it descends from $base_commit's pin ($was)"
    else
        fail "the pin moved back: $revision doesn't descend from $base_commit's $was (another core PR merged since? pin the Core repository's release-$release head, $head, and run swift package resolve)"
    fi
fi
