#!/bin/sh
# The core's package folder: MicroZ-LLC/AllInOneIME-Core, which Package.swift depends on by URL at a pinned commit.
# That is SwiftPM's checkout of it (.build/checkouts/AllInOneIME-Core), or the folder `swift package edit
# allinoneime-core --path <a clone of it>` put in its place (to build on an unmerged change of the core; `swift package
# unedit allinoneime-core` ends that): `swift package show-dependencies` says which, and resolves the packages first
# when they aren't (network, once); it must name one folder for allinoneime-core. $ALLINONEIME_CORE_DIR, when it is set
# and not empty, wins (offline: a folder given by hand, or by `make` to the tests). Prints the folder's absolute path;
# fails unless it is the core's package: a Package.swift naming AllInOneIME-Core, and Sources/AllInOneIMECore.
# The Makefile's $(CORE) is what this prints (the core's scripts it runs: SwiftLint, the size ratchet, the test retry,
# the hosted-runner skips; its coding and language packs), and `make test-mac` passes it on to the tests as
# ALLINONEIME_CORE_DIR (Tests/AllInOneIMEMacTests/CoreCheckout.swift reads it).
#
#   Scripts/core-dir.sh
set -eu
if [ -n "${ALLINONEIME_CORE_DIR:-}" ]; then
    dir=$ALLINONEIME_CORE_DIR
else
    cd "$(dirname "$0")/.."
    # Its progress lines ("Fetching …") aside: the JSON starts at the first line that is "{".
    graph=$(swift package show-dependencies --format json 2>/dev/null) || {
        echo "core-dir: swift package show-dependencies failed in $(pwd) (run swift package resolve)" >&2
        exit 1
    }
    dir=$(printf '%s\n' "$graph" | python3 -c '
import json, sys
text = sys.stdin.read()
start = text.find("\n{") + 1 if not text.startswith("{") else 0
def paths(package):
    for dependency in package.get("dependencies", []):
        if dependency.get("identity") == "allinoneime-core":
            yield dependency.get("path", "")
        yield from paths(dependency)
found = sorted(set(paths(json.loads(text[start:]))))
if len(found) != 1:
    sys.exit("core-dir: swift package show-dependencies names %d folders for allinoneime-core, not one: %s"
             % (len(found), ", ".join(found) or "none"))
print(found[0])') || exit 1
fi
if [ ! -f "$dir/Package.swift" ] || [ ! -d "$dir/Sources/AllInOneIMECore" ] ||
    ! grep -Eq 'name: *"AllInOneIME-Core"' "$dir/Package.swift"; then
    echo "core-dir: $dir isn't the core's package (MicroZ-LLC/AllInOneIME-Core: a Package.swift named AllInOneIME-Core, and Sources/AllInOneIMECore; run swift package resolve)" >&2
    exit 1
fi
cd "$dir" && pwd
