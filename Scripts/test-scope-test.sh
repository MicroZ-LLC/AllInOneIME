#!/bin/sh
# Scripts/test-scope.sh against a table: the paths a change touched, and the test jobs it then needs, written as
# "mac update" with "-" for one it doesn't (mac: mac-test, update: the updater's test in mac-test). A wrong line in
# test-scope.sh skips a test job without a word; this fails instead. Run by `make lint`.
#
#   Scripts/test-scope-test.sh
set -eu
here=$(cd "$(dirname "$0")" && pwd)
scope=$here/test-scope.sh
work=$(mktemp -d "${TMPDIR:-/tmp}/allinoneime-scope-test.XXXXXX")
trap 'rm -rf "$work"' EXIT
failures=0
checks=0

# verdict INPUT: test-scope.sh's answer for INPUT (the paths, a line each), as "mac update" with "-" for false. In an
# empty folder: the answer is the paths', not the files there.
verdict() {
    (cd "$work" && printf '%s' "$1" | "$scope") | awk -F= '{ printf "%s%s", (NR > 1 ? " " : ""), ($2 == "true" ? $1 : "-") }'
}

# expect WHAT WANT INPUT
expect() {
    checks=$((checks + 1))
    got=$(verdict "$3") || got="failed"
    if [ "$got" = "$2" ]; then
        echo "✔ $1: $got"
    else
        echo "✘ $1: $got, not $2"
        failures=$((failures + 1))
    fi
}

# together WHAT WANT PATH…: the paths as one change.
together() {
    what=$1 want=$2
    shift 2
    expect "$what" "$want" "$(printf '%s\n' "$@")"
}

# each WHAT WANT PATH…: each path as a change of its own.
each() {
    what=$1 want=$2
    shift 2
    for path in "$@"; do expect "$what ($path)" "$want" "$path
"; done
}

expect "nothing changed" "- -" ""
each "docs nobody's tests read" "- -" docs/user-guide.md AGENTS.md CLAUDE.md
together "docs nobody's tests read, together" "- -" docs/user-guide.md AGENTS.md CLAUDE.md
each "the shell's code, tests and scripts" "mac -" Sources/AllInOneIME/CandidatePanel.swift \
    Sources/AllInOneIMEMac/FieldReading.swift Tests/AllInOneIMEMacTests/UpdateInstallTests.swift \
    Tests/AllInOneIMEMacTests/SourceCompiler.swift Scripts/test-scope.sh Scripts/test-scope-test.sh \
    Scripts/core-tests-with-app.sh Scripts/core-dir.sh Scripts/check-core-pin.sh
each "the files the shell's tests read" "mac -" README.md README.zh-CN.md CHANGELOG.md CHANGELOG.zh-CN.md \
    THIRD_PARTY_NOTICES.md LICENSE
each "anything else" "mac -" .github/workflows/release.yml .swiftlint.yml .swiftlint.baseline.json \
    changes/issue-12.md NewFolder/file.txt docs-old/page.md
each "the updater, the installer and the apps' packaging" "mac update" Sources/AllInOneIMEInstaller/Installer.swift \
    Sources/AllInOneIMEMac/UpdateInstall.swift Sources/AllInOneIME/Updates.swift Sources/AllInOneIME/main.swift \
    Sources/AllInOneIMEMac/AppBundles.swift Sources/AllInOneIMESettings/main.swift Scripts/test-update.sh \
    Scripts/build-update-manifest.swift Scripts/pack-update.sh Scripts/installed-input-method.sh Scripts/strip-rpaths.sh Scripts/split-symbols.sh Scripts/code-hashes.py \
    Scripts/check-weak-links.sh Scripts/sign-identity.sh Scripts/profile-entitlements.sh Scripts/check-bundle-licenses.sh \
    Scripts/rime-ice-files.sha256 Resources/Info.plist \
    Resources/Settings-Info.plist Resources/Installer-Info.plist Resources/AllInOneIME.entitlements \
    Resources/Signing/AllInOneIME-DeveloperID.provisionprofile
each "the resources that go into the apps" "mac update" Resources/Localizable.xcstrings Resources/user-guide.md \
    Resources/icon.tiff Resources/panel-icon.tiff Resources/AppIcon.icns Resources/AILogos/anthropic.pdf \
    Resources/en.lproj/InfoPlist.strings Resources/Settings-zh-Hans.lproj/InfoPlist.strings \
    Resources/rime/lua/allinoneime_removed.lua Resources/AppIcon.png
each "the core's pin and how the apps are built" "mac update" Package.swift Package.resolved Makefile \
    .github/workflows/quality.yml
together "the core's pin, both files" "mac update" Package.swift Package.resolved
together "docs and the shell's code" "mac -" docs/a.md Sources/AllInOneIME/CandidatePanel.swift
together "docs and the installer" "mac update" docs/a.md Sources/AllInOneIMEInstaller/main.swift
expect "the last path without its line break" "mac -" "docs/a.md
Sources/AllInOneIME/CandidatePanel.swift"

if [ "$failures" -gt 0 ]; then
    echo "test-scope-test: $failures of $checks failed (Scripts/test-scope.sh, or the table above, is wrong)" >&2
    exit 1
fi
echo "test-scope-test: all $checks passed"
