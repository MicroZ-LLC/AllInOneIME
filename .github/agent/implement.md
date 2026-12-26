# Implement issue #$number

You are the implementer. Build what this GitHub issue asks for in AllInOneIME. The branch `$branch` is checked out,
based on `$base` (version $version).

$issue

## What to do

1. Read the code the change touches, and the page under `docs/` (or the README section) for the feature it's near,
   before changing anything.
2. Implement it, with unit tests for its logic.
3. Write the changelog entry, in English and Chinese, as the fragment `changes/issue-$number.md` (not in the
   changelogs themselves), with its `guide:` line (the user guide's pages you updated, or `none`), and update the feature's page under `docs/` and `docs/zh-CN/`, `docs/app-support.md` and
   the READMEs where they describe it.
4. Run `swift build`, the static checks (`make lint`) and `make test` until they pass.

Leave `.github/`, `Scripts/`, the `Makefile`, the package's manifests and pin, the lint's configuration, any
`.gitattributes`, `.gitmodules`, `.lfsconfig` and the agents' and editors' files (`AGENTS.md`, `CLAUDE.md`, `.claude/`
and the others the rules list) as they are (the rules list them and say why); if the change can't be made without
them, or needs a change of the core (MicroZ-LLC/AllInOneIME-Core), answer "blocked".

After you, a separate agent writes acceptance tests from the issue text, the pipeline runs the checks, and a verifier
reviews the whole change. Acceptance tests written so far, which you may not change:

$protected
$feedback
## Reply

`status`: "done", or "blocked" with the `question` that has to be answered first. `summary`: what you changed and how
a user reaches it (commands, keys, settings). `commit_message`: as the rules say.
