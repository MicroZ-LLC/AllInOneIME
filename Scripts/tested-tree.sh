#!/bin/sh
# Which files have passed `make test-mac` on this Mac, so that the push of a merge doesn't test again what its pull
# request just tested (quality.yml's mac-test). A record is an empty file in FOLDER named by the commit's git tree (every
# file of the repository, the core's pin among them), the Swift toolchain and macOS: another file, tool or system is
# another name. Records are kept for three days.
#
#   Scripts/tested-tree.sh passed FOLDER   exit 0 when the checked out files have a record, 1 when not
#   Scripts/tested-tree.sh keep FOLDER     records them; fails, recording nothing, when a tracked file has changes
set -eu
usage() { echo "usage: $0 passed|keep FOLDER" >&2; exit 2; }
[ $# = 2 ] && [ -n "$2" ] || usage
folder=$2
tree=$(git rev-parse --verify 'HEAD^{tree}')
swift=$(swift --version 2>/dev/null)
system=$(sw_vers -buildVersion)
[ -n "$swift" ] && [ -n "$system" ] || { echo "tested-tree: the toolchain or macOS isn't known" >&2; exit 2; }
tools=$(printf '%s\n%s\n' "$swift" "$system" | git hash-object --stdin)
record=$folder/$tree-$tools
case $1 in
passed)
    [ -f "$record" ] && [ -n "$(find "$record" -mtime -3)" ] && git diff --quiet HEAD -- ;;
keep)
    git diff --quiet HEAD -- || { echo "tested-tree: the checkout has changes: not recorded" >&2; exit 1; }
    mkdir -p "$folder"
    find "$folder" -type f -mtime +3 -delete
    : > "$record" ;;
*) usage ;;
esac
