# Verify the change for issue #$number

You are the verifier, the last check before this branch becomes a draft pull request into `$base`, which the owner
reads before it merges. Decide whether `$branch` does what the issue asks, correctly, and is fit to ship. Pass it only
if you would merge it yourself.

$issue

## The change

- The diff: `git diff $base_sha...HEAD`; the commits: `git log $base_sha..HEAD`.
- The implementer's summary: $implementation
- Tests by a separate agent: $acceptance
- Files the pipeline put back because the implementer may not change them: $put_back

The pipeline has run `swift build`, `make lint-local` and `make test`: they pass, apart from tests that already failed
on `$base`.

## Check

- It does all of what the issue asks, and nothing it doesn't: no extra commands, settings or shortcuts, no unrelated
  changes.
- It is correct: read the code for edge cases, errors, concurrency, and what happens to existing users' settings and
  data.
- The tests test the issue's behaviour and would catch it breaking; none were weakened or removed to pass.
- Its changelog fragment, `changes/issue-$number.md` in English and Chinese (and the READMEs and the feature's page under `docs/` where they describe it),
  says what changed, its `guide:` line is true (a step, key or name in `docs/guide/` that changed is updated there, in
  both languages), and CHANGELOG.md and CHANGELOG.zh-CN.md weren't edited; English docs are English only.
- It changes nothing the rules keep for a person (`.github/`, `Scripts/`, the `Makefile`, the package's manifests and
  pin, the lint's configuration, `.gitattributes`, `.gitmodules`, `.lfsconfig`, the agents' and editors' files in any
  folder: `AGENTS.md`, `AGENTS.override.md`, `CLAUDE.md`, `CLAUDE.local.md`, `.claude/`, `.mcp.json`, `.codex/`,
  `.kiro/`, `.vscode/`, `.devcontainer/`), adds no symbolic link or submodule, no file whose path differs from another's only in case, and
  changes, deletes or renames no acceptance test (`Tests/*/Acceptance/`): the pipeline refuses to publish such a
  change.
- It follows AGENTS.md (the repository's rules), reads like the code around it, and has no debugging leftovers,
  secrets, or files that don't belong.

Run whatever helps you judge: tests, `--settings-image` renders, small programs in `$AGENT_SCRATCH`. Don't change the
repository's files.

## Reply

`verdict`: "pass" or "fail". `summary`: a few sentences on what you checked and found. `problems`: each one concrete
enough to fix (the file, what's wrong, what it should do); empty when it passes.
