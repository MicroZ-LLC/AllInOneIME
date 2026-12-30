#!/bin/bash
# A trial app that sits beside the installed AllInOneIME and shares nothing with it: an identity, folders and a keychain
# service of its own, no updates, and no clean-up of other identities. It rewrites the sources of THROWAWAY clones:
#   Scripts/make-trial.sh <this repository's clone> <the core's clone>
# then `swift package edit allinoneime-core --path <the core's clone>` and `make app` in the first one.
set -euo pipefail
app=$(cd "$1" && pwd) core=$(cd "$2" && pwd)
[ -f "$app/.trial-clone" ] && [ -f "$core/.trial-clone" ] || { echo "make-trial: 'touch .trial-clone' in both clones first" >&2; exit 2; }

rewrite() {  # WHAT TO FOLDER...
  local what=$1 to=$2; shift 2
  local files; files=$(grep -rlF --include='*.swift' --include='*.plist' --include='*.strings' --include='*.entitlements' -- "$what" "$@") \
    || { echo "make-trial: nothing says '$what'" >&2; exit 1; }
  WHAT=$what TO=$to perl -pi -e 's/\Q$ENV{WHAT}\E/$ENV{TO}/g' $files
}

all=("$app/Sources" "$app/Resources" "$core/Sources")
rewrite 'com.allinoneime.' 'com.allinoneimetrial.' "${all[@]}"
rewrite '.config/allinoneime' '.config/allinoneime-trial' "${all[@]}"
rewrite 'Application Support/AllInOneIME' 'Application Support/AllInOneIME Trial' "$app/Sources" "$core/Sources"
rewrite 'appendingPathComponent("AllInOneIME/usage.json")' 'appendingPathComponent("AllInOneIME Trial/usage.json")' "$app/Sources"
rewrite 'Library/Logs/AllInOneIME' 'Library/Logs/AllInOneIME Trial' "$app/Sources" "$core/Sources"
rewrite 'Library/Caches/AllInOneIME' 'Library/Caches/AllInOneIME Trial' "$core/Sources"
rewrite '"AllInOneIME API key"' '"AllInOneIME Trial API key"' "$core/Sources"
rewrite '"AllInOneIME replaced API key"' '"AllInOneIME Trial replaced API key"' "$core/Sources"
rewrite '"AllInOneIME week stats"' '"AllInOneIME Trial week stats"' "$app/Sources"
rewrite 'folderName = "AllInOneIME"' 'folderName = "AllInOneIME Trial"' "$core/Sources"
rewrite 'installedInputMethodName = "AllInOneIME Input.app"' 'installedInputMethodName = "AllInOneIME Trial.app"' "$core/Sources"
rewrite 'var checksInBackground = true' 'var checksInBackground = false' "$app/Sources"
rewrite 'if UpdateLocations.runningIsInstalled {' 'if false {' "$app/Sources/AllInOneIME"
rewrite 'if finish.waitsForInputSource {' 'if false {' "$app/Sources/AllInOneIME"
rewrite '"CFBundleName" = "AllInOneIME"' '"CFBundleName" = "AllInOneIME 试用"' "$app/Resources"
rewrite '"CFBundleDisplayName" = "AllInOneIME"' '"CFBundleDisplayName" = "AllInOneIME 试用"' "$app/Resources"
rewrite 'inputmethod.AllInOneIME" = "AllInOneIME"' 'inputmethod.AllInOneIME" = "AllInOneIME 试用"' "$app/Resources"

left=$(grep -rnE --include='*.swift' --include='*.plist' 'com\.allinoneime\.|\.config/allinoneime([^-]|$)|(Application Support|Logs|Caches)/AllInOneIME([^ ]|$)' "${all[@]}" || true)
[ -z "$left" ] || { echo "make-trial: these still name the real app:" >&2; echo "$left" >&2; exit 1; }
echo "make-trial: ready"
