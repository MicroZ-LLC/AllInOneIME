[← Back to the README](../README.md)

# Releasing a version

The release pipeline, [AllInOneIME-release](https://github.com/MicroZ-LLC/AllInOneIME-release), builds,
signs, notarizes and publishes it from one commit here; its README has the owner's part and what to do when a job fails.
The in-app updater reads https://allinoneime.com/update-v2.json, signed with the releases' own key. The core stays pinned
by `revision:` to the end: the pipeline refuses `exact:`.

1. The core's version, in [the core's repository](https://github.com/MicroZ-LLC/AllInOneIME-Core): a pull request on
   its `release-<version>` bumps `Sources/AllInOneIMECore/AppVersion.swift`; merge it once its Quality gate passes
   (with a merge commit). That commit, the branch's tip, is the core the release ships. Don't tag it yet: a tag is never
   moved, so it waits until the release is out (step 8).
2. When the app needs a newer Chinese pack, publish the pack **before** the app, in
   [MicroZ-LLC/AllInOneIME-languages](https://github.com/MicroZ-LLC/AllInOneIME-languages) (its README says how: it builds,
   tests and publishes the pack and signs `packs.json`). Then raise the pin here: `PACK_VERSION` and `PACK_SHA256` in the Makefile, for
   the published `zh-pinyin-<version>.tar.xz`. `make deps` downloads it and the tests type with it; if it is made from
   another rime-ice release, `make deps` stops and says how to renew `Scripts/rime-ice-files.sha256`. The pipeline checks
   that the pinned pack's release is there. Once the app is out, it updates an older pack it finds by itself
   (`LanguagePackAutoUpdate`); an app published first would lack what the new pack brings until the pack is.
3. The release commit, here, on a branch `<version>/release` off `release-<version>`:
   - Pin the core's commit of step 1, by revision as during the cycle: `coreRevision` in `Package.swift` takes it, then
     `swift package resolve`.
   - Bump the three Info.plists: the version (`AppVersionTests` checks they agree with the core's `AppVersion.swift`) and
     one build number, higher than the last release's.
   - Write the changelogs: `mkdir -p build && python3 Scripts/changelog.py release <version> <YYYY-MM-DD>
     --summary-en "…" --summary-zh "…" > build/release-notes.md` dates the unreleased section of both, with the fragments
     in `changes/` added to it (each change writes one, AGENTS.md rule 15), and removes the fragments with `git rm`. The
     summaries (a sentence or two each, 10 to 300 characters, plain text without links) become each section's first line,
     `**New:** …` and `**新功能：** …`: the pipeline takes the update window's text from there, and the release's notes
     from the two sections. `python3 Scripts/changelog.py preview` prints them beforehand, changing nothing.
   - `make lint`, then commit all of it (`Package.swift`, `Package.resolved`, the Info.plists, the changelogs, the
     removed fragments) and open a pull request into `release-<version>`. Merge it once its "Quality gate" and
     "review" pass. The branch's tip is now the release commit.
   - Wait until the Quality runs of the two pushes, `release-<version>`'s here on that commit and in the core's repository
     on the commit pinned, have finished green. Merge nothing more into either branch until the release is out: the
     pipeline takes only their tips.
   - On an unlocked Mac, `make test-screen`: the tests that need windows drawn on screen, which CI skips while the Mac
     mini's screen is locked (its Quality run says so in a warning and in its summary, and the weekly health report
     counts the runs that skipped them). Not optional unless the release commit's own Quality run didn't skip them.
4. Start the pipeline for that commit: `gh workflow run release.yml -R MicroZ-LLC/AllInOneIME-release -f version=<version>
   -f commit=<the release commit>`. Its first job checks all of the above and that no issue labelled `release-blocker` is
   open; `python3 tools/release.py status <version>`, in a checkout of that repository, lists beforehand what it would
   refuse. It builds with `make release-parts` and keeps no debug
   symbols, without which that build's crash reports name no functions. The Quality run of the release commit builds the same in the
   same folder and keeps its symbols for 90 days (`release-parts`, the artifact `symbols-…`). The UUIDs
   differ even between two builds of the same commit, so before the second click check that the code is the same: `Scripts/code-hashes.py`
   with the executables of the candidate's three apps (the input method, Settings and the installer) must print the hashes that `code.txt` in their `.dSYM`s has. Save what it
   prints as `shipped-code.txt` beside the `.dSYM`s, so that `Scripts/symbolicate.py` takes the shipped build's crash reports, and
   keep that folder elsewhere for good. What it signs is pinned in
   its `pins.json`: a change of the provisioning profile, the entitlements, the apps' binaries or the disk image's files needs a pull request there first.
5. The first click, about 50 minutes later, is the owner's: approve `1-sign-rc` on GitHub Mobile. The pipeline signs and
   notarizes the apps and the disk image, and checks them.
6. Install that candidate, `python3 tools/onscreen.py install <version> --run <the run's ID>` (in the pipeline's
   checkout), run the on-screen checks and tell the owner the run number it prints. The second click is the owner's too,
   after trying it: approve `2-ship-to-all-users` for that run number. The pipeline then publishes the GitHub release
   `v<version>`, which makes the tag `v<version>` here on the release commit, with its notes, the disk image's SHA-256
   and the signed update manifest.
7. The website, only once that job is green (if it failed, leave the website as it is: the pipeline's README says what to
   do), in two pushes to MicroZ-LLC/AllInOneIME-site by whoever started the release, as people in mainland China cannot
   reach GitHub. First the files: `./add-release.sh <version>` there puts the release's disk image and update archive on
   the site (until then `/download` goes to GitHub). Once
   `https://allinoneime.com/download/AllInOneIME-<version>-update.zip` downloads, a pull request that puts
   `update-v2.json` and `update-v2.json.sig` into `public/`, with that address as the manifest's `url`: 0.7.9 and earlier
   download from it only, and never turn from GitHub to the site by themselves. The pipeline's manifest still names the
   GitHub release, so until it names the site, sign one that does with `Scripts/build-update-manifest.swift` (the
   release's archive, notes address and summaries) on the Mac that has the releases' key. Merging deploys the site (its
   `Deploy` workflow). Check both files live; the apps check once a day, and `AllInOneIME --check-update` shows what they see.
   `update.json` (and its `.sig`), which 0.7.0 and earlier read, stays as it is: it names 0.7.1 for good.
8. Tag the core: `git push <the core's remote> <the pinned commit>:refs/tags/v<version>`. The Windows shell
   (MicroZ-LLC/AllInOneIME-Windows) builds on that tag, and the core's "Release tags" rule refuses to move or delete it: a
   core bug found after this needs a new version.
9. Only then the release pull request, from `release-<version>` into `mainline`: its gate's `make core-pin` wants the
   pinned commit to be the core's tag `v<version>` (as `revision:`, the way it was released, or as `exact:`). Merge it
   with a merge commit once its "Quality gate" and "review" pass, so that the tagged release commit is on `mainline`; the
   merge commit gets no tag.
10. In [the core's repository](https://github.com/MicroZ-LLC/AllInOneIME-Core), a pull request from `release-<version>`
    into its `mainline`; merge it (a merge commit). Then cut the next `release-<next>` from `mainline` in both
    repositories together, and here open the next cycle with a pull request into the new `release-<next>` that pins
    the head of the core's `release-<next>` (`coreRevision`, then `swift package resolve`).

**By hand, if the pipeline can't be used** (GitHub Actions is down for days, and the release can't wait), on a Mac that has
the Developer ID certificate and the releases' key in its keychain. Steps 1 to 3 are the same; then, from the release
commit (`git checkout <it>`):

- `make dmg NOTARY_PROFILE=<profile>`: `build/AllInOneIME-<version>.dmg` with its `.sha256`,
  `build/AllInOneIME-<version>-update.zip` (both apps, as the disk image's installer carries them), and
  `build/AllInOneIME-<version>-symbols.zip`: keep that one, not published, since only it names the functions in that
  build's crash reports (`docs/development.md`). The apps and the
  image are signed with the Developer ID Application certificate in the keychain, and the image is notarized with
  that `xcrun notarytool` keychain profile and stapled. The input method carries the Developer ID provisioning profile
  (`Resources/Signing/AllInOneIME-DeveloperID.provisionprofile`, `DIST_PROFILE`), which grants its keychain entitlements;
  the build stops if the profile doesn't list the signing certificate, provision all devices, or have 30 days left
  (`Scripts/profile-entitlements.sh`) or the signature lacks the keychain entitlements, and runs the signed input method
  once (macOS kills one whose profile doesn't fit). An empty `DIST_PROFILE` stops it too: a release without the
  entitlements would lose sight of every key that moved into iCloud Keychain. It stops as well if anything GPL is in the
  app (`Scripts/check-bundle-licenses.sh`).
  The profile lists the team's three Developer ID Application certificates (all G1) only: before signing with another
  (a G2 one), make a new profile in the developer portal (by hand: the App ID's signing isn't left to Xcode) that lists
  it, and commit it.
- `make update-manifest RELEASE_DOWNLOADS=https://allinoneime.com/download UPDATE_SUMMARY_EN="…" UPDATE_SUMMARY_ZH="…"`,
  with the changelogs' summaries (for a staged release
  also `UPDATE_SHARE=25`, the percentage of Macs that install it by themselves: run it again with a larger number to raise
  it, and leave it out for everyone): writes `public/update-v2.json` in the website's repository,
  MicroZ-LLC/AllInOneIME-site, checked out beside this one (`../AllInOneIME-site`, or where `SITE_DIR` says) (version,
  build and minimum macOS read from the apps, the asset's address, size and SHA-256, the release notes' address and the
  summary) and signs it into `update-v2.json.sig` with the key from the login keychain (`allinoneime-releases-signing`;
  macOS may ask to allow access). Don't commit them yet.
- For a beta first, the same with `UPDATE_BETA=1`: it writes `update-beta.json` and its `.sig`, which only the Macs with
  "Get beta updates" on read, and leave the GitHub release out of "Latest", which the download links follow. Once it has held
  up, `make update-promote` copies those two files over `update-v2.json` and its `.sig`: the same build, for everyone, and
  its GitHub release becomes "Latest". A beta with a problem is replaced by the next one, under a higher version.
- The GitHub release `v<version>`, as a draft on the release commit: the disk image, its `.sha256` and the update archive,
  with `build/release-notes.md` as its notes and the disk image's SHA-256 line at the end. Publishing it makes the tag,
  and is the owner's to do (only an admin and the pipeline's App may make tags here); nothing in it can be changed after
  that, so every file goes in first. When it is published in MicroZ-LLC/AllInOneIME-releases instead, add
  `RELEASE_REPOSITORY=MicroZ-LLC/AllInOneIME-releases` to `make update-manifest`.
- Once its files download, `./add-release.sh <version>` in the website's checkout (step 7): commit only what it changed
  (`worker.js`, `public/packs/`) and push that to its `main`. Once the update archive downloads from the website, commit
  the manifest `make update-manifest` wrote (`update-v2.json`, or `update-beta.json` for a beta) and its `.sig`, and push
  them too; each push deploys the site. Then steps 8 to 10.
