#!/bin/bash
# The pinyin hint's trial app, with names no other trial uses. It sits beside the installed AllInOneIME and shares nothing with it: an identity, folders and a keychain
# service of its own, no updates, and no clean-up of other identities. It rewrites the sources of THROWAWAY clones:
#   Scripts/make-trial.sh <this repository's clone> <the core's clone> [--scripted-test]
# --scripted-test: for a script's own typing on a test Mac, without the Accessibility permission. A field whose kind can't
# be told then counts as no password field (secure input still blocks it). Never for a build a person types with.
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
rewrite 'com.allinoneime.' 'com.allinoneimepinyin.' "${all[@]}"
rewrite '.config/allinoneime' '.config/allinoneime-pinyin' "${all[@]}"
rewrite 'Application Support/AllInOneIME' 'Application Support/AllInOneIME Pinyin' "$app/Sources" "$core/Sources"
rewrite 'appendingPathComponent("AllInOneIME/usage.json")' 'appendingPathComponent("AllInOneIME Pinyin/usage.json")' "$app/Sources"
rewrite 'Library/Logs/AllInOneIME' 'Library/Logs/AllInOneIME Pinyin' "$app/Sources" "$core/Sources"
rewrite 'Library/Caches/AllInOneIME' 'Library/Caches/AllInOneIME Pinyin' "$core/Sources"
rewrite '"AllInOneIME API key"' '"AllInOneIME Pinyin API key"' "$core/Sources"
rewrite '"AllInOneIME replaced API key"' '"AllInOneIME Pinyin replaced API key"' "$core/Sources"
rewrite '"AllInOneIME week stats"' '"AllInOneIME Pinyin week stats"' "$app/Sources"
rewrite 'folderName = "AllInOneIME"' 'folderName = "AllInOneIME Pinyin"' "$core/Sources"
rewrite 'installedInputMethodName = "AllInOneIME Input.app"' 'installedInputMethodName = "AllInOneIME Pinyin.app"' "$core/Sources"
rewrite 'var checksInBackground = true' 'var checksInBackground = false' "$app/Sources"
rewrite 'if UpdateLocations.runningIsInstalled {' 'if false {' "$app/Sources/AllInOneIME"
rewrite 'if finish.waitsForInputSource {' 'if false {' "$app/Sources/AllInOneIME"
rewrite '"CFBundleName" = "AllInOneIME"' '"CFBundleName" = "AllInOneIME 拼音提示试用"' "$app/Resources"
rewrite '"CFBundleDisplayName" = "AllInOneIME"' '"CFBundleDisplayName" = "AllInOneIME 拼音提示试用"' "$app/Resources"
rewrite 'inputmethod.AllInOneIME" = "AllInOneIME"' 'inputmethod.AllInOneIME" = "AllInOneIME 拼音提示试用"' "$app/Resources"

if [ "${3:-}" = --scripted-test ]; then
  rewrite '{ FocusedField.isSecure(in: $0) }' '{ FocusedField.isSecure(in: $0) ?? false }' "$app/Sources/AllInOneIME"
  rewrite '"AllInOneIME 拼音提示试用"' '"AllInOneIME 拼音提示自测"' "$app/Resources"
fi

left=$(grep -rnE --include='*.swift' --include='*.plist' 'com\.allinoneime\.|\.config/allinoneime([^-]|$)|(Application Support|Logs|Caches)/AllInOneIME([^ ]|$)' "${all[@]}" || true)
[ -z "$left" ] || { echo "make-trial: these still name the real app:" >&2; echo "$left" >&2; exit 1; }
echo "make-trial: ready"
