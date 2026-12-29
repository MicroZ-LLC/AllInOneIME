[← Back to the README](../README.md)

# Development details

```sh
make test         # unit tests, plus tests that run the real Rime engine (and make strings-check): make test-mac
make test-mac     # the Mac app's tests, the Rime ones among them, and the pinned core's tests that run the input method
make test-pack    # installs a language pack from a library and types with it (PACK_LIBRARY, PACK_KEY, PACK_ID)
make lint         # the static checks every change passes: SwiftLint and the file size ratchet (new problems only), make strings-check, the core's pin
make check        # make lint, then make test: what CI requires of a pull request
make strings      # adds new interface text to Resources/Localizable.xcstrings, marks what's unused stale
make deps         # downloads what a build and the tests need, the published Chinese language pack (for the tests) among it
make selftest     # drives the input method through a simulated text field: real Bedrock calls
make realtest     # types into a real app's text field (needs the screen unlocked; takes over the foreground for about 1 minute)
make screenshots  # regenerates the screenshots in docs/
make cli && .build/release/allinoneime-cli "this is a blocker bug your team need fix it asap"   # try @improve's versions in the terminal (--prompt for another prompt)
make icon         # regenerates the app icon and the menu bar icon from Resources/AppIcon.png
make dmg          # the release installer, build/AllInOneIME-<version>.dmg (universal; needs the Developer ID certificate it's signed with and DIST_PROFILE, the provisioning profile; optionally notarized), and the in-app update, build/AllInOneIME-<version>-update.zip
make release-parts PARTS_DIR=<a new folder>   # what the release pipeline builds, signs and ships: the two apps, the installer without them and the disk image's other files, signed ad hoc (after `swift package resolve`; remove the folder afterwards)
make app PROFILE=<profile> SIGN_IDENTITY=<a certificate it lists>   # a build with the keychain entitlements: it can sync keys through iCloud Keychain
make update-test  # the in-app updater end to end: a temporary install, a test server on 127.0.0.1, a test key (never the installed app)
```

`make selftest` and `make realtest` don't depend on your settings. The self-test uses a config of its own (Amazon Bedrock with the AWS profile and region from yours, everything else the defaults); the real-app test sets the provider to Bedrock while it runs and puts yours back. What they can't check at the moment is skipped, not failed: live Bedrock checks without credentials for that profile, anything typed while secure input is on (a password field), Apple Intelligence's checks where the on-device model isn't available, and the Electron harness's without `ELECTRON_HARNESS`; a locked screen ends the self-test at once. The summary counts passed, failed and skipped checks, with why each was skipped, and the exit status says how the run went: 0 (PASSED) when every check ran and passed, 1 (FAILED) when one failed, 2 when none failed but some were skipped or couldn't run (INCOMPLETE, or SKIPPED when nothing that types ran; BLOCKED: the real-app test started on a locked screen). 2 isn't a pass: `make selftest` and `make realtest` fail on it too. The self-test's `--…-only` subsets exit the same way, and its last line says the same for scripts: `SELFTEST-RESULT {"passed":N,"failed":N,"skipped":N,"status":"pass|fail|incomplete"}`.

How a real app's field answers the input method can be recorded, to turn into a host profile or a scenario for the
host tests (the core's [Tests/HostScenarios](https://github.com/MicroZ-LLC/AllInOneIME-Core/tree/mainline/Tests/HostScenarios)): start the input method with `ALLINONEIME_IMK_RECORD` set (`launchctl setenv
ALLINONEIME_IMK_RECORD 1`, then `killall AllInOneIME`; `launchctl unsetenv` and the same to stop), and every call it makes
of the field (IMK's), with the field's answer and the key it came in, goes to
`~/Library/Logs/AllInOneIME/imk-recording.jsonl` (or the absolute path given instead of `1`), one JSON object a line,
until the file is 50 MB. What you type is never in it, only its length. It stays on this Mac, and no setting turns it on.

The apps are built without their debug symbols, which makes them about a third smaller: `make app` moves the symbols to
`build/symbols` (a `.dSYM` for each app), and `make dmg` and `make release-parts` also put them in
`build/AllInOneIME-<version>-symbols.zip`. Keep that file for every version you ship: a build made again, even of the same commit, may not match it. The logs, an issue's "Recent
problems" and macOS's crash reports of such a build name the app's own functions only by place, as `offset:0x1a2b3c`;
`Scripts/symbolicate.py <the symbols' folder> <file>` puts the names, files and lines back (`--arch x86_64` for text from an
Intel Mac; it refuses a crash report of another build,
unless `shipped-code.txt` in that folder shows that it holds the same code, as [releasing.md](releasing.md) says).

Interface text is written as `tr("中文", "English")`: Simplified Chinese and English come from the code, other languages
from the String Catalogs, the core's [Resources/Localizable.xcstrings](https://github.com/MicroZ-LLC/AllInOneIME-Core/tree/mainline/Resources/Localizable.xcstrings) for the core's
text (its own `make strings` keeps it, in its repository) and `Resources/Localizable.xcstrings` for the app's own (merged and compiled into each app by the Makefile with Xcode's `xcstringstool`), keyed by the
English text with `%@` for each interpolation. After adding or changing text, run
`make strings` (`make test` fails until then; the self-tests' text, in `*SelfTest.swift`, isn't for translators). Where
one English text means two things (`make strings` reports them, and `make strings-check` fails on them), give one a key
of its own, a short dotted name for where or how it is used: `tr("删除", "Remove", key: "remove.delete")`; its English is
the key's English value in the catalog. Adding a language is adding its column to the catalog: reviewed translations,
one JSON file per language (`"core\t<key>"` or `"app\t<key>"` → its translation), go in with
`Scripts/import-translations.py <folder> --core <a clone of the core's repository>`, which never touches English and
refuses a translation whose placeholders aren't its key's. The core's own texts take the
interface language's code and look it up the same way (`InterfaceText.lookup`, which each app sets: its `.lproj` bundles
on macOS; elsewhere `StringCatalog` reads the catalog's tables).

Code layout: this repository is the macOS app; the core every platform shares is a Swift package of its own in its own
repository, [AllInOneIME-Core](https://github.com/MicroZ-LLC/AllInOneIME-Core) (it builds and tests on its own, on macOS, Linux and Windows: its
`make check`), with its own pull requests and Quality gate. `Package.swift` here pins it to a commit (`coreRevision`, a
commit on the core's `release-<version>`; into `mainline`, the one tagged `v<version>` there), and SwiftPM
checks it out in `.build/checkouts/AllInOneIME-Core` (`Scripts/core-dir.sh` prints where). To build on a change to the
core, `swift package edit allinoneime-core --path <your clone of it>` (`swift package unedit allinoneime-core` ends it);
a change that needs both repositories is a core pull request first, then one here that pins its head (`make lint`'s
`core-pin` fails until the core's is merged; on a branch not named `<version>/<name>` or `release-<version>` it can't tell
the release, so say it: `make lint LINT_BASE=origin/release-<version>`). The Windows app, on hold, is in its own repository,
MicroZ-LLC/AllInOneIME-Windows, on the core's tags.

- [`Sources/AllInOneIMECore`](https://github.com/MicroZ-LLC/AllInOneIME-Core/tree/mainline/Sources/AllInOneIMECore) (the core's): Bedrock client, SigV4, prompts, the two-level input state machine (including commands); no AppKit dependency
- [`Sources/AllInOneIMEText`](https://github.com/MicroZ-LLC/AllInOneIME-Core/tree/mainline/Sources/AllInOneIMEText) (the core's): the interface text and its language (`UIString`, `InterfaceText`, `InterfaceLanguage`, and `StringCatalog`, which reads the catalog where there are no `.lproj` bundles); all the settings launcher links (`AllInOneIMECore` re-exports it)
- [`Sources/AllInOneIMEQuickJS`](https://github.com/MicroZ-LLC/AllInOneIME-Core/tree/mainline/Sources/AllInOneIMEQuickJS) (the core's): QuickJS-ng (its C sources in its `Sources/CQuickJS`), the JavaScript of plugins and `@js` where there is no JavaScriptCore (Windows, Linux, Android)
- [`Sources/AllInOneIMERime`](https://github.com/MicroZ-LLC/AllInOneIME-Core/tree/mainline/Sources/AllInOneIMERime) (the core's): librime wrapper
- [`Sources/AllInOneIMECLI`](https://github.com/MicroZ-LLC/AllInOneIME-Core/tree/mainline/Sources/AllInOneIMECLI) (the core's): the command line, `allinoneime-cli` (`make cli`), run by each platform's own `main`
- `Sources/AllInOneIMEMac`: what only the Mac has (key layouts, code signing, Spotlight, AppleScript, the updater's install), and `Platform.mac`
- `Sources/AllInOneIME`: the InputMethodKit input method, candidate panel, settings window
- `Sources/AllInOneIMESettings`: the "AllInOneIME Settings" launcher
- `Sources/AllInOneIMEInstaller`: "Install AllInOneIME" on the disk image: installs, updates and uninstalls

Language packs have their own library, apart from the plugins: the repository
[MicroZ-LLC/AllInOneIME-languages](https://github.com/MicroZ-LLC/AllInOneIME-languages), served at
https://languages.allinoneime.com/, signed with their own key. The packs are built, tested and published there (its README
says how); this repository builds none. The Makefile pins one published Chinese pack (`PACK_VERSION`, `PACK_SHA256`), which
`make deps` downloads for the tests; a build of the app doesn't need it. The app reads
https://languages.allinoneime.com/packs.json, checks the signature, then the archive's size and SHA-256. To try a pack from a
local server, with an index signed by a test key: `make test-pack`, or
`AllInOneIME --install-pack zh-pinyin --library http://127.0.0.1:8765/ --key <its public key> --packs-dir <folder>`.

The app checks the manifest's signature with the public key built into it before reading it, never installs a version that
isn't newer, downloads only over https from allinoneime.com or the repository's GitHub release assets (a release asset GitHub
doesn't give is taken from `https://allinoneime.com/download/<file name>`, once the release has put its archive there; the release process
doesn't do that yet), and installs the
archive only once its size and SHA-256 match the manifest, both apps' bundle IDs, versions and code signatures check out and
the new input method starts. The input method then hands over to its own executable as a helper (`--apply-update`), which
waits for it to quit, swaps the apps the way the installer does (the old ones moved aside, put back if anything fails) and
registers the new one.

Whether an update installs by itself is decided by pure functions in the core's `AutomaticUpdate.swift` (the staged share,
whether it's quiet, failed attempts, reminders); `AutomaticUpdater` in `AllInOneIMEMac` drives the download and install,
and `Updates+Automatic.swift` gives it the facts. The manifest's optional `share` (1 to 100) is the percentage of Macs that
install a version by themselves; without it, all do. With `betaUpdates` on, `Updater.latest(beta:)` (the core's
`UpdateChannels.swift`) reads update-beta.json as well and takes the newer of the two; a missing or broken one never holds a
stable update back. Versions decide, so each beta build has a number of its own, higher than the last.

To try it against a local server: `make update-test`, or `--test-key` with
`Scripts/build-update-manifest.swift` and `AllInOneIME --install-update --manifest-url http://127.0.0.1:<port>/update-v2.json --key <its public key> --target-dir <folder>`.

The bundle ID is `com.allinoneime.inputmethod.AllInOneIME` since 0.7.2, AllInOneIME's own system identity (AllInOneIME
Settings: `com.allinoneime.settings`; the keychain access group: `9SR8N3UD5Y.com.allinoneime.shared`): macOS uses it to
remember the added input source and the permissions granted to it. 0.7.1 and 0.7.1.1, the last versions with the earlier
identity, move an install to this one, carrying the preferences and keychain items over (by their own update, or
`AllInOneIME --migrate-identity <the new AllInOneIME.app>`, which the installer and `make install` call); this version
relies on that, and tells an install of another identity only by its bundle ID not being this one's
(`Sources/AllInOneIMEMac/SystemIdentity.swift`). The input method is found by its bundle ID in ~/Library/Input Methods,
whatever its folder's name (`Updater.installedInputMethod`; the installer, `make install`, the updater and AllInOneIME
Settings all do): 0.7.1.1 and new installs put it in `AllInOneIME Input.app`, a path no version with the earlier identity
had, so that macOS files its input source under its own bundle ID at once (Text Input Sources files an input method by
its path, and every running process keeps the bundle it once read there: 0.7.1 put 0.7.2 in `AllInOneIME.app`, the earlier
identity's path, where it can stay filed under the old bundle ID until the user logs out). An update keeps the folder it
finds. The keys 0.7.1 kept in the login keychain come as handover items in this
version's access group: at launch the input method imports each into the login keychain as its own item (so macOS never
asks to allow it) and deletes the handover item; and what 0.7.1's cleanup couldn't remove is listed in
`~/Library/Application Support/AllInOneIME/identity-cleanup.json`, which the input method finishes at launch with the
identifiers listed there, never anything of this identity's (`Sources/AllInOneIMEMac/IdentityHandover.swift`,
`IdentityFinish.swift`). macOS lets only the user add a new input method (0.7.1 never asks to enable it): while this
one's input source isn't enabled, nothing of AllInOneIME types, and the General page shows that step first (System Settings →
Keyboard → Input Sources → + → English → AllInOneIME, with a button to Keyboard settings;
`Sources/AllInOneIME/InputSourceStep.swift`), looked at again when the app becomes active and when a text field activates
it; right after the move the input method opens General on it at once, before any other page. The earlier input source in
the record can't be used any more: its entry is taken out only once this one is enabled.
After the move, the input method says once which permissions to allow again (General, with Troubleshoot).

## Contributing

Every change, whoever writes it (a person, Claude Code, Codex, Kiro or the agent pipeline), follows
[AGENTS.md](../AGENTS.md), the repository's rules (Claude Code reads it through `CLAUDE.md`), and goes into `mainline` or a
`release-*` branch only through a pull request that passed the same two checks:

- **Quality gate** (`.github/workflows/quality.yml`): `make lint`, and `make test` (`make test-mac`) on the
  maintainer's Mac, with the pinned core's tests that need the input method or that Mac. A pull request runs the tests
  only when its files can affect them (`Scripts/test-scope.sh`: `docs/` alone doesn't); a push to `mainline`
  or `release-*` runs them too, unless a pull request with the same files passed them on that Mac in the last three days
  (`Scripts/tested-tree.sh`: the merge of a pull request that was up to date with its branch). The updater's end-to-end test
  (`make update-test`, offline) runs on the maintainer's Mac too when a change touches the updater, the installer, the core's pin or how the apps are built, and
  on every push to `release-*`. On the same changes and pushes, GitHub's machine builds what the release pipeline does
  (`make release-parts`, with the pipeline's Xcode); that only warns yet. CI's full test runs on that Mac and those of the jobs handed to its main user take one lock
  (`Scripts/mac-build-lock.sh <command>`), so they run one at a time (the agent pipeline's builds run as another macOS user
  and don't take it). Run `make check` before you push. The core's own tests run in
  [its repository](https://github.com/MicroZ-LLC/AllInOneIME-Core)'s Quality gate: macOS decides it, Linux and Windows run too and don't yet (`make check` there,
  or `Scripts/test.sh`, which runs them on Linux too).
  The gate also reads the pull request's body (`.github/pull_request_template.md`; AGENTS.md rules 20 and 22), in both
  repositories, with the base branch's copy of `Scripts/check-pr-rules.py` (a pull request's own copy of the script
  isn't the one that runs; its workflow file is still its own, so the review flags a change that weakens the gate):
  - **follow-up-check** (GitHub's Linux machine, seconds): the lines `Bug fix:` (yes or no) and `Follow-up of:` (`#N`
    or none) are there; it follows `Follow-up of:` through the linked pull requests' bodies, and the second follow-up
    in a chain needs `Why the last fix didn't hold:`; the third needs the label `owner-design-ok`, added by an admin of
    the repository (it reads who added it).
  - **repro-check** (only with `Bug fix: yes`): the tests named in `Reproduction test:` are built on the base's code
    with the pull request's `Tests/` and run there: one of them must fail, twice; then the same tests run on the pull
    request's code in the same job and must pass. In the core it runs on GitHub's macOS machine; here on the
    maintainer's Mac, as steps of the mac-test job (one checkout for both, made by `Scripts/ci-checkout.sh`, which runs no
    git submodule call: actions/checkout's took about 90 s each; actions/checkout only when the base has no such script), after `make test-mac`, in a temporary folder (nothing
    kept between runs), and never on a draft: like mac-test, it waits until the draft is marked ready.

  Both read the body and labels when they run: after editing them, re-run the job "Quality gate: follow-up-check"
  (GitHub then runs mac-test, where the reproduction check is a step, and the gate again: `make test-mac` runs again too). The label `owner-design-ok` (description "The owner looked at
  the design: a third follow-up may go on", color `0E8A16`) is created once in each repository, and only the owner adds
  it to a pull request.
- **review** (its own workflow, `.github/workflows/review.yml`, on the Mac mini, on a runner of its own beside mac-test's;
  for a pull request that was opened, pushed to, reopened or marked ready, not for an edit of its body or labels; never a
  draft or a fork): an independent review of the diff against AGENTS.md by another model (Codex CLI, else Claude Code; of that
  Mac's files it reads the checkout and the system's own),
  as one comment on the pull request and the status `review`. It fails only for a high-confidence correctness or privacy
  problem. The same workflow runs it again by hand for one pull request (Run workflow, the number; checked first: open,
  from this repository, not a draft, into `mainline` or a release branch). Both read their checkout script (and the review its `review.py`) from the base branch, pinned to the commit SHA its tip has when the run starts (a pull request's base must be `mainline` or `release-N.N`, no other name; a push to a protected branch uses its own pushed commit). When the base has no `Scripts/ci-checkout.sh` yet, the run says so and checks out with actions/checkout (no token kept, the whole history) instead. The review's token
  (which can comment and set statuses) never reaches a script file of the pull request; mac-test does run the pull request's
  Makefile and tests, by design, with a token that only reads. For a pull request event GitHub runs the workflow file of
  the PR's merge commit, so a pull request from this repository that edits `review.yml` runs its own version, with the
  review's token (the review may notice such a change; nothing guarantees it). The required status `review` is also
  accepted from any source, so anyone who can push a branch here can set it, with a workflow of their own, say. What
  protects `review` is who can push to this repository, not the workflow file; closing that needs a GitHub setting (a
  required workflow, or the status pinned to an app), outside this file.

`make lint` holds the code that predates it to baselines: `.swiftlint.baseline.json` (the SwiftLint violations then)
and `Scripts/oversized-files.txt` (the files over 400 lines of code, which may not grow). New code meets the rules, and
old code is fixed as it is touched. After fixing some, `make lint-baseline` lowers the baselines; CI fails a pull
request that raises them. A pull request from a fork doesn't run on the maintainer's Mac: a maintainer who has read it
pushes it to a branch here. Every Monday the Health report workflow updates the pinned "Code health report" issue: the
files over the limit, the baseline, duplicated and unused code, and how each changed, and the tests that failed under
load and passed when run again alone in the last four weeks' checks (each test job keeps their names).
