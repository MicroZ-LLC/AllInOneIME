# Rules for working on AllInOneIME

Every change follows these, whoever writes it: a person, Claude Code, Codex, Kiro, or the agent pipeline
(`.github/agent/`). Each rule has its reason; the ones marked **(checked)** are enforced by `make lint`, `make test` or
CI, so a change that breaks them doesn't merge. The rest are checked by the independent review on each PR
(`.github/review/prompt.md`). Changing a rule needs the owner's OK.

## Product

1. **One behaviour everywhere.** The same thing works the same way in every app, input, panel and platform (every
   candidate panel: first row chosen, ↑↓ move, Return/Tab insert, → or Esc give the keys back; on a list longer than
   one page → turns the page, except in a list you narrow by typing (the @ list, clipboard history's filter): there,
   with text typed, → puts it in as typed and gives the keys back). A per-app, per-input, per-feature or per-platform
   difference needs the owner's OK: stop and ask, with the reason.
   *Why: users learn one product, not a list of exceptions.*
2. **Subtract.** No new `@` command, shortcut or setting without the owner's OK (an issue labelled for the pipeline
   that asks for one in so many words has it). Reuse an existing command, key or per-app setting; prefer learning from
   use (as "Use the selected text" is learned per app) over a new switch.
   *Why: small and instant, like Raycast; every setting is a question every user has to answer.*
3. **Fixed identity.** AllInOneIME is listed under English (U.S.) in Input Sources: in `Resources/Info.plist`
   `TISIntendedLanguage` stays `en`, `tsInputMethodCharacterRepertoireKey` starts with `Latn`, and the bundle and source
   IDs stay `com.allinoneime.inputmethod.AllInOneIME` **(checked: InputSourceGroupTests)**.
   *Why: macOS ties the input source and the permissions users granted to them.*
4. **Privacy.** Nothing leaves the Mac except what the user sent on purpose (the action key, a command), through the
   path the privacy text describes (`docs/privacy.md`, and the items README's Privacy section holds itself); a new
   kind of data going out, or a new place it goes, updates that text in English and Chinese and needs the owner's
   OK. Nothing typed is logged.
   *Why: an input method sees everything a user types.*

## Code

5. **The core stays portable.** The core (MicroZ-LLC/AllInOneIME-Core, rule 19) builds on its own (no path above
   it), and its `Sources/` imports no AppKit, UIKit or other Apple-only framework outside `Platform/Apple/` (wholly
   under `#if canImport`), starts processes only through the ProcessLauncher, and guards FoundationNetworking
   **(checked: the Core repository's `make lint` and its `make test`'s iOS build)**. Logic goes in the core, with unit
   tests (Swift Testing). *Why: every platform shares the core.*
6. **Never block the main thread** on file or network I/O, a process (`waitUntilExit`), a semaphore, a sleep or
   `DispatchQueue.main.sync` **(checked for new calls: SwiftLint `blocking_call`)**. Where one runs on another thread,
   disable the rule on that line and say which thread in the directive (`// swiftlint:disable:next blocking_call -
   <thread>`). *Why: InputMethodKit calls in on the main thread; a wait there freezes typing in every app.*
7. **No crash shortcuts in shipped code** (`Sources/`, in both repositories): no `try!`, `as!`, force unwrap, `[unowned
   self]`, or empty `catch`/`if`/`else` **(checked: SwiftLint)**. In tests use `throws` and `#require`. *Why: a crash
   in an input method takes the user's typing with it.*
8. **Small units.** New functions at most 60 lines of code, complexity 15, types 400 lines, files 400 lines of code
   (not counting comments and blank lines); a file over 400 today may not grow, so a change there moves code out first
   **(checked: SwiftLint, `make ratchet`: the core's Scripts/check-ratchet.sh)**. *Why: what one reviewer can hold in their head.*
9. **Match the code around it**: naming, idiom, Swift 6 strict concurrency; no unrelated refactors, version bumps or
   reformatting in a change. New code does without three habits: a line over 140 characters, a `? :` in a branch of
   another (use `switch`, `if` or a function), and four or more variables set in one line (`(a, b, c, d) = (…)`)
   **(checked in this repository: `make style`, Scripts/check-style.py)**. No style rules beyond that.
   *Why: reviewable diffs, and code that reads easily.*
10. **No secrets or private content**: no keys, tokens, certificates, personal data, internal hostnames, or anything
    specific to a company or a person's machine, in code, tests, docs or commits. Fake keys in tests are obviously fake
    (AWS's documented `…EXAMPLE` keys). *Why: the repository is public and its history is forever.*

## Tests

11. **Acceptance tests are the spec's.** Files under `Tests/*/Acceptance/`, in this repository and in the Core
    repository, are written only by a separate agent (or person) from the issue's text; whoever implements the change
    never edits them (the pipeline puts them back). If one looks wrong, say so in the PR. *Why: the implementer can't
    grade their own work.*
12. **Tests are offline and free**: no network, no paid AI call, no real credentials. Stub the provider; `make test`
    points the AWS files at nothing **(checked: CI runs the tests with no keys)**. Live tests run only behind their
    `ALLINONEIME_*_LIVE=1` switch. *Why: CI runs on every PR; a real request costs money and flakes.*
13. **A test that passed before still passes** (`make test`). *Why: the pipeline merges without a person.*

## Text and docs

14. **Interface text in every language**: write `tr("中文", "English")`, then `make strings` for the other languages'
    catalogs **(checked: `make strings-check`)**. *Why: the interface ships in every language the catalogs list.*
15. **Every user-visible change gets a changelog fragment**, in this repository (a change of the core gets it in the PR
    here that pins it, rule 19; a PR to the Core repository has none): one file of its own, `changes/<slug>.md` (the
    slug unique to the branch: the pipeline's `issue-N`, or the branch's name after its version), with `section: Added`,
    `Changed` or `Fixed` in its front matter and the entry in English under `## en` and in Chinese under `## zh-CN`
    (`changes/README.md` shows one), written like the entries in `CHANGELOG.md`: what the user sees and does, keys,
    commands and config names in backticks. `CHANGELOG.md` and `CHANGELOG.zh-CN.md` aren't edited by hand: the release
    writes the fragments into them (`Scripts/changelog.py release`) **(checked: `make lint`)**.
    The page that describes it changes too: the README stays short and links to one page per feature under `docs/`
    (Chinese: `docs/zh-CN/`), and `docs/app-support.md` says in which apps each feature works (what was tested, or
    what the code does, marked as such). README.md and README.zh-CN.md change where they themselves describe it;
    English docs are English only. Leave `docs/readme/` (other languages) and the wiki: they're updated at release
    time. *Why: the changelog is the release notes, and one
    file per change keeps parallel PRs from colliding in it.*

## Process

16. **Every change passes the same gate**: `make lint` (static checks) and `make test`, together `make check`, run by
    CI (`.github/workflows/quality.yml`, each repository's own) on every PR into `mainline` or `release-*`, with the
    checks of the PR's body (repro-check and follow-up-check, rules 20 and 22), plus the independent review (its own
    workflow, `.github/workflows/review.yml`, on the Mac mini, in parallel with mac-test when the second runner is free). Their scripts are read from the base branch pinned to its commit SHA (the base must be `mainline` or `release-N.N`; actions/checkout stands in when the base has no checkout script yet). Nothing
    merges around them, the pipeline included. Here `make test` is `make test-mac` (on the
    Mac mini), which also runs the pinned core's tests that need the input method or the Mac mini; the core's own
    `make test` runs in the Core repository's gate, on GitHub's machines (on Linux: its `Scripts/test.sh`). A PR runs
    the tests its paths can affect (`Scripts/test-scope.sh`), a push all of them. A change that needs both
    repositories is a Core PR first, then a PR here that pins its head (`coreRevision` in `Package.swift`, then `swift
    package resolve`): its mac-test runs the app on that core, and `make lint`'s `core-pin` fails until the Core PR is
    merged (with a merge commit, once that mac-test passed), so they merge in that order; then the PR here pins the
    merge commit. *Why: quality by machines, not memory.*
17. **Baselines only go down.** Each repository's `.swiftlint.baseline.json` and `Scripts/oversized-files.txt` hold
    its debt today; after fixing some, `make lint-baseline` lowers them. This repository has two more:
    `Scripts/style-debt.txt` (rule 9's habits), lowered the same way, and `Scripts/compiler-warnings.txt` (the
    compiler's warnings in `Sources/`: a new one fails `make test-mac`), lowered by `make warnings-baseline` with the
    Mac mini's Xcode. A PR that raises any of them fails CI **(checked)**.
    *Why: a ratchet.*
18. **Commit messages** read like the repository's: `Area: what changed, as the user sees it`, plain English, no
    `feat:` prefix. Code and commits are in English.
19. **Core lives in AllInOneIME-Core**: the core's only source is MicroZ-LLC/AllInOneIME-Core (since 0.7.9; its
    branches and versions are this repository's: `mainline`, `release-X.Y.Z`, tags `vX.Y.Z`). This repository
    depends on it by URL, pinned to a commit on the Core repository's `release-X.Y.Z` during a cycle and to its version
    (`exact:`, the tag on that commit) at release **(checked: `make lint`'s `core-pin`)**. Its issues are filed here
    (one tracker), and a change of it reaches users through a pin here, whose PR writes the changelog fragment (rule
    15). The Windows shell moved, with its history, to MicroZ-LLC/AllInOneIME-Windows in 0.7.5 (on hold); it builds on
    the core's tags. Keep the core standalone for it (rule 5). *Why: one source of the core, and each app release names
    the core it shipped.*

## Bugs

20. **Every bug is reproduced first**, before any fix: a test that fails because of it (written by a separate agent
    where the rules above ask for one). The test is part of the fix's PR: it fails on the PR's base and passes on its
    head, and the PR's body says `Bug fix: yes` and names it (`Reproduction test:`, as
    `.github/pull_request_template.md` shows) **(checked: CI's repro-check builds the PR's tests on the base's code and
    runs them: a named one must fail there, twice, then pass on the head, in the same job)**. What a test can't drive
    directly (the window server, focus, keys, other apps) it reaches through a simulated environment, a fake host that
    plays the app or the system (as the tests' `FakeHost` does). Where a script can reach the real thing, a scripted
    run on a real Mac shows the bug too, with the exact steps and what was seen; where no script can (the Teams or Lark
    magic key, Accessibility), the fake host's test is the reproduction. A crash is reproduced with an exit test
    (`#expect(processExitsWith:)`), so that the run itself doesn't crash. The fix is verified by the same reproduction
    now passing. A bug that can't be reproduced is reported as such, with what was tried; a fix is then only a
    defensive change plus the logging that would catch it next time, said so plainly, and its PR says `Bug fix: no`.
    repro-check runs the Swift tests under `Tests/`, so these say `Bug fix: no` too and name their reproduction in the
    body: a fix of a script, a workflow or the pipeline (reproduced by that script's own offline test); a PR to the
    Mac app that only pins a Core fix (the Core PR carries the test, and its repro-check ran there); a Core PR whose
    bug only a test running the input method shows (the reproduction goes in the Mac app's tests, in the PR that pins
    the fix, which says `yes`). Any other PR that fixes a bug says `yes` (the independent review checks it). A GitHub
    issue for a bug that we (a person or an agent: a review, a bug hunt, the pipeline) found is opened only once it's
    verified real this way, with the reproduction in it; an unverified suspicion stays in the notes, not in the issue
    list.
    *Why: the owner, 2026-11-14: fixes made from a guess came back; a reproduction proves the cause and the fix; the
    issue list holds only real bugs. The owner, 2026-12-19: the failing test goes in the PR, and CI checks it.*

## Comments

21. **Code explains itself**: names, types and small functions say what the code does and why. No code comments:
    code is the source of truth. `make lint` fails on any Swift comment (Scripts/check-no-comments.py); only tool
    directives such as `// swift-tools-version` and `// swiftlint:` stay. Where code is hard to follow, make the code
    clearer (rename, extract, add a type), never add a comment. **(checked: `make lint`)**
    *Why: the owner, 2026-12-19: code is the source of truth.*

## Follow-ups

22. **Three tries, then the design.** A PR that fixes a problem a merged PR was meant to fix is a follow-up of it, and
    its body says so: `Follow-up of: #N` (a PR of the other repository: `MicroZ-LLC/AllInOneIME-Core#N` or
    `MicroZ-LLC/AllInOneIME#N`); any other PR says `Follow-up of: none`. Follow-ups of one problem make one chain:
    each names the one before it. The second follow-up in a chain (a follow-up of a follow-up) also says why the last
    fix didn't hold (`Why the last fix didn't hold:`, the cause it missed). At the third, the work stops: it goes on,
    and the PR merges, only once the owner has looked at the design and labelled the PR `owner-design-ok` (only the
    owner adds that label) **(checked: CI's follow-up-check walks the chain through the linked PRs' bodies)**.
    A PR whose behaviour only shows in real apps on screen (Teams, Lark, WeChat, Slack, focus, drafts, AX timing) gets
    the label `needs-manual-verification`. No follow-up PR in that area is merged until the owner has tried it by hand:
    the earlier PR then carries the label `manually-verified` (only the owner adds it; an agent never adds it). The
    Mac mini's on-screen runs come first, but they don't replace the owner's try **(checked: follow-up-check fails a
    follow-up of a PR labelled `needs-manual-verification` that lacks `manually-verified`, or whose label an admin
    didn't add)**.
    *Why: the owner, 2026-12-19: the Teams fix took four PRs (Core #27, #32, #33, #35); a fix that keeps coming back
    is a design problem, and another patch hides it.*

## Agents

23. **At most three agent jobs at once**, across both repositories and every machine (a pipeline build, a job handed
    to another machine, a coding session on a branch; a job's own helpers are part of it). Small fixes are batched
    into fewer PRs (several small fixes of one area in one PR), not one PR each.
    *Why: the owner, 2026-12-19: each job and each PR loads the one Mac mini (its builds, CI, the reviews) and the
    owner's reading, and parallel PRs on the same code collide.*
