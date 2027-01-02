#!/bin/sh
# Which of the quality gate's test jobs a change needs (quality.yml's `changes` job): reads the paths it changed, one a
# line, from a checkout of it, and prints `mac=true|false` and `update=true|false` for $GITHUB_OUTPUT. mac: the macOS
# shell's tests (`make test-mac`, mac-test on the Mac mini), which also run the pinned core's tests that need the input
# method or the Mac mini; update: the updater's end-to-end test too (`make update-test`, Scripts/test-update.sh, the
# job update-test on GitHub's machine). The core's own tests run in the Core repository's gate, on its own pull requests: a change here reaches the
# core only through its pin (Package.swift, Package.resolved). A path counts for
#   - neither: the docs nobody's tests read (docs/, AGENTS.md, CLAUDE.md);
#   - mac: anything else: Sources/, Tests/, Scripts/, Resources/, the files the shell's tests read (README.md,
#     CHANGELOG.md and their translations, THIRD_PARTY_NOTICES.md, LICENSE), .github/, the Package files (the core's
#     pin), the Makefile, a new folder.
# And for update (with mac): what the updater's test runs (the updater's code, the input method's command line that
# starts it, the apps' code-signature checks and bundle swap, the Settings app it updates too, the installer, the update
# manifest's tool) and what makes and signs the apps it updates (the Makefile, the Package files: a new pin is new core
# code in every app, its updater, version and resources among it; the scripts `make app` runs, and Resources/: the
# apps' Info.plist files, entitlements and provisioning profile, and what `make app` and `make settings-app` put in them
# or make from, the interface text's catalog, the user guide, the icons and AI logos, the Info.plist's strings, the Lua
# filter), and the workflow that runs the updater's test and decides when (quality.yml).
# A push to mainline or a release branch, or a run with no base to compare with, runs both without asking this (and the
# updater's test on a release branch).
#
#   git diff --name-only --no-renames origin/<base>...HEAD | Scripts/test-scope.sh
#
# Scripts/test-scope-test.sh, part of `make lint`, checks it against a table of paths.
set -eu
mac=false update=false
while IFS= read -r path || [ -n "$path" ]; do
    case $path in
    '' | docs/* | AGENTS.md | CLAUDE.md) ;;
    *) mac=true ;;
    esac
    case $path in
    Sources/AllInOneIMEInstaller/* | Sources/*/Update*.swift \
        | Sources/AllInOneIME/main.swift | Sources/AllInOneIMEMac/AppBundles.swift | Sources/AllInOneIMESettings/* \
        | .github/workflows/quality.yml \
        | Scripts/test-update.sh | Scripts/build-update-manifest.swift | Scripts/pack-update.sh | Scripts/installed-input-method.sh \
        | Scripts/strip-rpaths.sh | Scripts/split-symbols.sh | Scripts/code-hashes.py | Scripts/check-weak-links.sh | Scripts/sign-identity.sh | Scripts/profile-entitlements.sh \
        | Scripts/check-bundle-licenses.sh | Scripts/rime-ice-files.sha256 \
        | Makefile | Package.swift | Package.resolved \
        | Resources/*) update=true mac=true ;;
    esac
done
echo "mac=$mac"
echo "update=$update"
