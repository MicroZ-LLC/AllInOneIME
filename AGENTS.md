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

5. **The core stays portable.** The core (rule 19) builds on its own, with Apple-only frameworks nowhere but in its
   `Platform/Apple/` **(checked)**. Logic goes in the core, with unit tests (Swift Testing). *Why: every platform shares
   the core.*
6. **Never block the main thread** on file or network I/O, a process, a semaphore, a sleep or `DispatchQueue.main.sync`
   **(new waits are checked: SwiftLint `blocking_call`, whose message says how to mark one on another thread)**. *Why:
   InputMethodKit calls in on the main thread; a wait there freezes typing in every app.*
7. **No crash shortcuts in shipped code**, such as `try!` or a force unwrap **(checked)**; in tests use `throws` and
   `#require`. *Why: a crash in an input method takes the user's typing with it.*
8. **Small units**: new functions of at most 60 lines, types and files of at most 400 **(checked)**. *Why: what one reviewer
   can hold in their head.*
9. **Match the code around it**: naming, idiom, Swift 6 strict concurrency. The layout is `make format`'s
   **(checked)**. No unrelated refactors or version bumps in a change.
   *Why: reviewable diffs.*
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

14. **Interface text in every language**: write `tr("中文", "English")`, then run `make strings` **(checked)**. *Why: the
    interface ships in every language the catalogs list.*
15. **Every user-visible change brings its texts.** *Why: the changelog is the release notes, and a guide nobody has to
    remember is the only one that stays right.*
    - A changelog fragment in this repository, `changes/<slug>.md`, in English and Chinese, as `changes/README.md` shows
      **(checked)**. A change of the core gets it in the PR here that pins it. `CHANGELOG.md` and `CHANGELOG.zh-CN.md`
      aren't edited by hand.
    - The user guide (`docs/guide/`, `docs/zh-CN/guide/`), in both languages, when a step, key or name in it changes; the
      fragment's `guide:` line names the pages, or says `none`. A new feature or command gets a page of its own.
    - The feature's page under `docs/` and `docs/zh-CN/`, and `docs/app-support.md`: in which apps it works, and whether
      that was tested or only read from the code. The READMEs stay short and change only where they describe it. English
      docs are English only.
    - Not `docs/readme/` (other languages) or the wiki: they're updated at release time.

## Process

16. **Every change passes the same gate** before it merges into `mainline` or `release-*`, the pipeline's too: `make
    check` (`make lint` and `make test`), the checks of the PR's body (rules 20 and 22) and the independent review. *Why:
    quality by machines, not memory.*
    A change that needs both repositories is a Core PR first, then a PR here that pins its head (`coreRevision` in
    `Package.swift`, then `swift package resolve`); `core-pin` fails until the Core PR is merged. Once mac-test passed
    here, the Core PR merges, with a merge commit; then the PR here pins that commit and merges.

## Commits and repositories

18. **Commit messages** read like the repository's: `Area: what changed, as the user sees it`, plain English, no
    `feat:` prefix. Code and commits are in English.
19. **Core lives in AllInOneIME-Core**: MicroZ-LLC/AllInOneIME-Core is the core's only source, with the same branches and
    version tags as here. This repository pins it to a commit of its `release-X.Y.Z` **(checked)**, tagged with the version
    once the release is out. Its issues are filed here. The Windows shell, MicroZ-LLC/AllInOneIME-Windows (on
    hold), builds on the core's tags too. *Why: one source of the core, and each app release names the core it shipped.*

## Bugs

20. **Every bug is reproduced first**, before any fix: a test that fails because of it (written by a separate agent where
    the rules above ask for one). *Why: fixes made from a guess came back; a reproduction proves the cause and the fix.*
    - The test is part of the fix's PR, whose body says `Bug fix: yes` and names it **(checked: it fails on the base and
      passes on the head)**.
    - What a test can't drive directly (the window server, focus, keys, other apps) it reaches through a fake host, such
      as the tests' `FakeHost`. Where a script can reach the real thing, a scripted run on a real Mac shows the bug too,
      with the exact steps and what was seen. A crash is reproduced with an exit test (`#expect(processExitsWith:)`).
    - A bug that can't be reproduced is reported as such, with what was tried. A fix is then only a defensive change plus
      the logging that would catch it next time, said so plainly, with `Bug fix: no`.
    - These say `Bug fix: no` too, and name their reproduction in the body: a fix of a script, a workflow or the pipeline
      (its own offline test); a PR here that only pins a Core fix (the Core PR's test); a Core PR whose bug only a test
      running the input method shows (that test goes in the PR here that pins it, which says `yes`).
    - A GitHub issue for a bug that we (a person or an agent) found is opened only once it's reproduced, with the
      reproduction in it; an unverified suspicion stays in the notes.

## Comments

21. **Code explains itself**, with no comments but tool directives **(checked)**: where it is hard to follow, rename,
    extract or add a type. *Why: code is the source of truth.*

## Follow-ups

22. **Three tries, then the design.** *Why: a fix that keeps coming back is a design problem, and another patch hides it.*
    - A PR that fixes a problem a merged PR was meant to fix is a follow-up of it, and its body says `Follow-up of: #N`
      (`OWNER/REPO#N` for the other repository); any other PR says `Follow-up of: none`. Each names the one before it.
    - The second follow-up in a chain also says `Why the last fix didn't hold:`, the cause it missed. At the third,
      the work stops until the owner has looked at the design and labelled the PR `owner-design-ok` **(checked)**.
    - A PR whose behaviour only shows in real apps on screen (Teams, Lark, WeChat, Slack, focus, drafts, AX timing) gets
      the label `needs-manual-verification`. No follow-up in that area merges until the owner has tried it by hand and
      labelled it `manually-verified` **(checked for its follow-ups)**; the Mac mini's on-screen runs come first, but
      don't replace that.
    - Only the owner adds `owner-design-ok` and `manually-verified`, never an agent.

## Agents

23. **At most three agent jobs at once**, across both repositories and every machine (a pipeline build, a job handed
    to another machine, a coding session on a branch; a job's own helpers are part of it). Small fixes are batched
    into fewer PRs (several small fixes of one area in one PR), not one PR each.
    *Why: the owner, 2026-12-19: each job and each PR loads the one Mac mini (its builds, CI, the reviews) and the
    owner's reading, and parallel PRs on the same code collide.*
