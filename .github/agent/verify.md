# Verify the change for issue #$number

You are the verifier, the last check before this branch merges into `$base` with no human review. Decide whether
`$branch` does what the issue asks, correctly, and is fit to ship. Pass it only if you would merge it yourself.

$issue

## The change

- The diff: `git diff $base_sha...HEAD`; the commits: `git log $base_sha..HEAD`. The core's, in its clone
  (`$core_dir`, edited in): `git -C $core_dir diff $core_base_sha...HEAD`, `git -C $core_dir log $core_base_sha..HEAD`.
- The implementer's summary: $implementation
- Tests by a separate agent: $acceptance
- Files the pipeline put back because the implementer may not change them: $put_back

The pipeline has run `swift build`, `make lint-local` and `make test` here, and `make lint` and `Scripts/test.sh` in
the core's clone: they pass, apart from tests that already failed on `$base`.

## Check

- It does all of what the issue asks, and nothing it doesn't: no extra commands, settings or shortcuts, no unrelated
  changes.
- It is correct: read the code for edge cases, errors, concurrency, and what happens to existing users' settings and
  data.
- The tests test the issue's behaviour and would catch it breaking; none were weakened or removed to pass.
- Its changelog fragment, `changes/issue-$number.md` in English and Chinese (and the READMEs and the feature's page under `docs/` where they describe it),
  says what changed, and CHANGELOG.md and CHANGELOG.zh-CN.md weren't edited; English docs are English only.
- It changes nothing under `.github/` or `Scripts/`, nor the `Makefile` or `Package.swift`, and deletes or
  renames no acceptance test (`Tests/*/Acceptance/`): the pipeline refuses to publish such a change.
- It follows AGENTS.md (the repository's rules), reads like the code around it, and has no debugging leftovers,
  secrets, or files that don't belong.

Run whatever helps you judge: tests, `--settings-image` renders, small programs in `$AGENT_SCRATCH`. Don't change the
repository's files.

## Reply

`verdict`: "pass" or "fail". `summary`: a few sentences on what you checked and found. `problems`: each one concrete
enough to fix (the file, what's wrong, what it should do); empty when it passes.
