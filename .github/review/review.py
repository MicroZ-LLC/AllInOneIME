#!/usr/bin/env python3
# The independent review of one PR (.github/workflows/review.yml runs it, on a PR event or by hand): another model than
# the one that likely wrote the change reads its diff with the fixed prompt in .github/review/prompt.md (the base
# branch's copy, or the one REVIEW_PROMPT names outside the checkout, so a PR can't soften its own review) and answers in
# JSON; this posts that as one comment on the PR (edited in place on later pushes) and sets the commit status `review` on
# the PR's head: failure only for a high-confidence correctness or privacy finding
# of high or medium severity, success otherwise, error when no reviewer could run. The reviewer is Codex CLI (its
# ChatGPT sign-in on the runner, no API key), else Claude Code (the Max plan's sign-in); it runs read-only, with no
# GitHub token, and reads the checkout only, where other_repository() puts the other repository's source: a search of
# the home folder brings up macOS's prompts for network volumes and iCloud Drive on the runner's screen, and passes
# private files. Never for a PR from a fork.
#
#   python3 .github/review/review.py PR                  review PR (GITHUB_REPOSITORY, GH_TOKEN set)
#   python3 .github/review/review.py --dry-run BASE HEAD  review `git diff BASE...HEAD` here, print, post nothing

from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

# The checkout: the workflow runs the base branch's copy of this script from elsewhere.
ROOT = Path(os.environ.get("GITHUB_WORKSPACE") or Path(__file__).resolve().parents[2])
MARKER = "<!-- allinoneime-review -->"
MAX_DIFF = 150_000  # characters of diff given inline; the reviewer reads the rest in a file in .git
MAX_LOG = 20_000
MINUTES = 25
GITHUB = "https://github.com"
APP, CORE = "MicroZ-LLC/AllInOneIME", "MicroZ-LLC/AllInOneIME-Core"
# The other repository's part that a review may need, in this folder of the checkout: the sandbox stays the checkout.
OTHER = "other-repository"
OTHER_FILES = ("/Sources/", "/Package.swift", "/README.md", "/docs/privacy.md")
OTHER_SECONDS = 60
CATEGORIES = ["correctness", "privacy", "main-thread", "rules", "tests", "other"]
LEVELS = ["high", "medium", "low"]
SCHEMA = {"type": "object", "additionalProperties": False, "required": ["summary", "findings"], "properties": {
    "summary": {"type": "string"},
    "findings": {"type": "array", "items": {
        "type": "object", "additionalProperties": False,
        "required": ["category", "severity", "confidence", "file", "line", "title", "detail"],
        "properties": {"category": {"type": "string", "enum": CATEGORIES},
                       "severity": {"type": "string", "enum": LEVELS},
                       "confidence": {"type": "string", "enum": LEVELS},
                       "file": {"type": "string"}, "line": {"type": "integer"},
                       "title": {"type": "string"}, "detail": {"type": "string"}}}}}}
# Only these reach the reviewer's process: no GitHub or Actions token. RUNNER_TRACKING_ID is how the runner finds what a
# cancelled job left running, and ends it.
ENV = ("HOME", "USER", "LOGNAME", "PATH", "SHELL", "TMPDIR", "LANG", "LC_ALL", "TERM", "DEVELOPER_DIR", "CODEX_HOME",
       "RUNNER_TRACKING_ID")


def sh(*args: str, input: str | None = None, check: bool = True) -> str:
    result = subprocess.run(args, cwd=ROOT, input=input, text=True, capture_output=True)
    if check and result.returncode:
        raise RuntimeError(f"{' '.join(args[:4])} failed: {result.stderr.strip()[-1000:]}")
    return result.stdout


def gh(*args: str, body: dict | None = None):
    out = sh("gh", "api", *args, *(["--input", "-"] if body is not None else []),
             input=json.dumps(body) if body is not None else None)
    return json.loads(out) if out.strip().startswith(("{", "[")) else out


def in_checkout(path: Path) -> bool:
    """By the folders themselves, not by their names: the Mac's volume ignores letter case."""
    return any(folder.exists() and folder.samefile(ROOT) for folder in (path, *path.parents))


def fixed_prompt(base: str) -> str:
    """The base commit's prompt, or the file REVIEW_PROMPT names: a repository without a prompt of its own (the core)
    has its workflow take it from a clone it trusts. Never a file of the checkout, which the PR writes."""
    named = os.environ.get("REVIEW_PROMPT")
    if named is None:
        fixed, where = sh("git", "show", f"{base}:.github/review/prompt.md", check=False), f"at the base {base}"
    else:
        path, where = Path(named).resolve(), f"at REVIEW_PROMPT ({named})"
        # As named too, not only where it leads: a link in the checkout is the PR's, wherever it points.
        if not named or in_checkout(path) or in_checkout(Path(os.path.abspath(named))):
            raise RuntimeError(f"REVIEW_PROMPT must name a file outside the checkout, not {named!r}")
        try:
            fixed = path.read_text(encoding="utf-8")
        except (OSError, UnicodeDecodeError) as error:
            raise RuntimeError(f"the review's prompt could not be read {where}: {error}") from error
    if not fixed.strip():
        raise RuntimeError(f".github/review/prompt.md could not be read {where}")
    return fixed


def pinned_core(head: str) -> str | None:
    """From Package.resolved, which `make lint` keeps the same as Package.swift's pin (Scripts/check-core-pin.sh)."""
    try:
        pins = json.loads(sh("git", "show", f"{head}:Package.resolved", check=False))["pins"]
        revision = next(pin["state"]["revision"] for pin in pins if pin["identity"] == "allinoneime-core")
    except (ValueError, LookupError, TypeError, StopIteration, RecursionError):  # not as SwiftPM writes it
        return None
    return revision if isinstance(revision, str) and re.fullmatch("[0-9a-f]{40}", revision) else None


def other_version(repo: str, base_ref: str, head: str) -> tuple[str, str, str] | None:
    """(repository, what to fetch, how to say it): the core that an app PR pins, the app's branch that a core PR is for."""
    if repo == APP:
        pin = pinned_core(head)
        return (CORE, pin, "the commit that this pull request pins") if pin else None
    if repo == CORE:
        return APP, f"refs/heads/{base_ref}", f"the tip of its `{base_ref}`"
    return None


def other_repository(repo: str, base_ref: str, head: str) -> str:
    """Puts the other repository's source in the checkout, which is at the PR's head, and says where it is. Without it
    the review goes on, and the reviewer is told. Fetched without a token: both repositories are public."""
    missing, folder = "Its source isn't here.", ROOT / OTHER
    try:
        # By name whatever the letter case: the Mac's volume ignores it.
        if OTHER in sh("git", "-c", "core.quotePath=true", "ls-tree", "--name-only", head).lower().splitlines():
            print(f"{OTHER} is in the pull request: nothing is put there", file=sys.stderr)
            return missing
        if os.path.lexists(folder) and os.environ.get("GITHUB_ACTIONS") != "true":  # someone's own checkout
            print(f"{OTHER} is there already: nothing is put there", file=sys.stderr)
            return missing
        if folder.is_symlink() or folder.is_file():  # left by an earlier run: the workflows' cleaning keeps any .build/
            folder.unlink()
        elif folder.exists():
            shutil.rmtree(folder)
    except (OSError, RuntimeError, ValueError) as error:
        print(f"{OTHER} could not be made ready: {error}", file=sys.stderr)
        return missing
    version = other_version(repo, base_ref, head)
    if version is None:
        return missing
    name, ref, described = version
    env = {k: v for k, v in os.environ.items() if k not in ("GH_TOKEN", "GITHUB_TOKEN")} | {
        "GIT_CONFIG_GLOBAL": os.devnull, "GIT_CONFIG_NOSYSTEM": "1", "GIT_TERMINAL_PROMPT": "0"}

    def git(*args: str) -> str:
        # Links become plain files: one can't lead the reviewer out of the checkout.
        return subprocess.run(["git", "-c", "core.hooksPath=/dev/null", "-c", "core.symlinks=false", "-C", str(folder),
                               *args], text=True, errors="replace", capture_output=True, env=env,
                              timeout=OTHER_SECONDS, check=True).stdout

    try:
        folder.mkdir()
        git("init", "-q")
        git("remote", "add", "origin", f"{GITHUB}/{name}")
        git("sparse-checkout", "set", "--no-cone", *OTHER_FILES)
        git("fetch", "-q", "--no-tags", "--depth", "1", "--filter=blob:none", "origin", ref)
        commit = git("rev-parse", "--verify", "FETCH_HEAD^{commit}").strip()
        git("checkout", "-q", "--detach", commit)
        shutil.rmtree(folder / ".git")
    except (OSError, subprocess.SubprocessError) as error:
        detail = str(getattr(error, "stderr", "") or "").strip()[-500:]
        print(f"{name} could not be fetched for the review: {error} {detail}", file=sys.stderr)
        shutil.rmtree(folder, ignore_errors=True)
        return missing
    return f"The source of {name} at {commit}, {described}, is in the folder `{OTHER}/`."


def prompt_for(base: str, head: str, title: str, description: str, repo: str,
               other: str = "Its source isn't here.") -> str:
    fixed = fixed_prompt(base)
    diff = sh("git", "diff", "--no-color", f"{base}...{head}")
    if len(diff) > MAX_DIFF:
        whole = ROOT / sh("git", "rev-parse", "--git-path", "review.diff").strip()
        whole.write_text(diff, encoding="utf-8")
        diff = diff[:MAX_DIFF] + f"\n[... cut: the whole diff is in the file {whole}]\n"
    files = sh("git", "diff", "--stat=200", f"{base}...{head}")
    # Who wrote what: not every reviewer has a shell for `git log`.
    log = sh("git", "log", "--no-color", "--no-merges", "--name-only", "--format=%n%h %an: %s", f"{base}..{head}").strip()
    if len(log) > MAX_LOG:
        log = log[:MAX_LOG] + "\n[... cut]"
    # The repository by name: the reviewer runs without the workflow's environment (clean_env), GITHUB_REPOSITORY too.
    return (f"{fixed}\n\n## The other repository\n\n{other}"
            f"\n\n## The pull request\n\nRepository: {repo}\n\n### Title\n\n{title}\n\n### Description\n\n{description or '(none)'}"
            f"\n\n### Commits, newest first\n\n```\n{log}\n```"
            f"\n\n### Files\n\n```\n{files}```\n\n### Diff (`git diff {base}...{head}`)\n\n```diff\n{diff}```\n")


def codex_env() -> dict:
    """git in the sandbox: Xcode's own, as /usr/bin/git is a launcher that needs a cache outside it, and without the
    home folder's settings, which it may not read."""
    env = clean_env() | {"GIT_CONFIG_GLOBAL": os.devnull}
    if sys.platform == "darwin":
        env["PATH"] = f"{sh('xcode-select', '-p').strip()}/usr/bin:{env.get('PATH', os.defpath)}"
    return env


def codex_scope(program: Path) -> list[str]:
    """What Codex's commands may read: the system's own files, Codex's (it starts itself again inside the sandbox) and
    the checkout. No writes, no network. In place of `--sandbox read-only`, which reads the whole disk and would win over
    this. `:minimal` has the temporary folders in it."""
    folder, installed = program.parent, program.parent.parent
    if installed.parent.name != "releases":  # its installer's releases/VERSION/bin; not all of ~/.local for ~/.local/bin
        installed = folder
    files = {":workspace_roots": '{"."="read"}', ":minimal": '"read"', str(installed): '"read"',
             "/tmp": '"deny"', "/private/tmp": '"deny"'}
    settings = {"default_permissions": '"review"',
                "permissions.review.filesystem":
                    "{" + ", ".join(f"{json.dumps(path)}={access}" for path, access in files.items()) + "}",
                "permissions.review.network.enabled": "false",
                "allow_login_shell": "false"}
    return [part for key, value in settings.items() for part in ("-c", f"{key}={value}")]


def codex(prompt: str, workdir: Path) -> dict:
    schema, out = workdir / "schema.json", workdir / "answer.json"
    schema.write_text(json.dumps(SCHEMA))
    # The program itself, not the link to it on PATH: the sandbox lets it be started again only by its own path.
    program = Path(shutil.which("codex")).resolve()
    subprocess.run([str(program), "exec", *codex_scope(program), "--ephemeral", "--ignore-user-config",
                    "--skip-git-repo-check", "--color", "never", "--output-schema", str(schema),
                    "--output-last-message", str(out), "-C", str(ROOT), "-"],
                   input=prompt, text=True, capture_output=True, env=codex_env(), timeout=MINUTES * 60, check=True)
    return json.loads(out.read_text())


def claude(prompt: str, workdir: Path) -> dict:
    # Restricted: the file tools stay in the checkout, and the runner's own settings (which may allow everything), hooks
    # and MCP servers don't apply. No shell: a command could read anywhere.
    result = subprocess.run(["claude", "-p", "--output-format", "json", "--json-schema", json.dumps(SCHEMA),
                             "--restricted", "--strict-mcp-config", "--tools", "Read,Grep,Glob",
                             "--allowedTools", "Read", "Grep", "Glob"],
                            cwd=ROOT, input=prompt, text=True, capture_output=True, env=clean_env(),
                            timeout=MINUTES * 60, check=True)
    answer = json.loads(result.stdout).get("structured_output")
    if not isinstance(answer, dict):
        raise RuntimeError(f"no structured answer: {result.stdout[-500:]}")
    return answer


def clean_env() -> dict:
    return {k: os.environ[k] for k in ENV if k in os.environ}


def review(prompt: str) -> tuple[str, dict]:
    """(who, answer) from the first reviewer that answers."""
    errors = []
    with tempfile.TemporaryDirectory() as tmp:
        for name, reviewer in (("Codex", codex), ("Claude Code", claude)):
            if not shutil.which(reviewer.__name__):
                errors.append(f"{name}: not installed")
                continue
            try:
                answer = reviewer(prompt, Path(tmp))
                if isinstance(answer.get("findings"), list) and isinstance(answer.get("summary"), str):
                    return name, answer
                errors.append(f"{name}: an answer without the schema's fields")
            except Exception as error:  # a timeout, a sign-in or usage limit, a malformed answer: try the next one
                detail = getattr(error, "stderr", "") or ""
                errors.append(f"{name}: {error} {detail.strip()[-500:]}")
                print(errors[-1], file=sys.stderr)  # also when the next one answers: a setting that broke this one shows
    raise RuntimeError("no reviewer could answer:\n" + "\n".join(errors))


def blocking(finding: dict) -> bool:
    return finding["category"] in ("correctness", "privacy") and finding["confidence"] == "high" \
        and finding["severity"] in ("high", "medium")


def comment_body(who: str, answer: dict, head: str, run_url: str) -> str:
    findings = answer["findings"]
    blocks = [f for f in findings if blocking(f)]
    verdict = f"**blocks the merge** ({len(blocks)} high-confidence correctness or privacy " \
              f"finding{'s' if len(blocks) != 1 else ''})" if blocks else "nothing that blocks the merge"
    lines = [MARKER, f"### Independent review: {verdict}", "",
             f"By {who}, at {head[:7]}, against [AGENTS.md](../blob/{head}/AGENTS.md) "
             f"([run]({run_url})). {answer['summary'].strip()}", ""]
    for f in findings:
        where = f"`{f['file']}:{f['line']}`" if f["line"] else f"`{f['file']}`" if f["file"] else ""
        tag = "🛑 " if blocking(f) else ""
        lines.append(f"- {tag}**{f['title'].strip()}** {where} ({f['category']}; severity {f['severity']}, "
                     f"confidence {f['confidence']})  \n  {f['detail'].strip()}")
    if not findings:
        lines.append("No findings.")
    lines += ["", "<sub>Advice from a model: the status `review` fails only for 🛑. Disagree? Say why in a reply; a "
                  "maintainer can merge over it.</sub>"]
    return "\n".join(lines)


def main(argv: list[str]) -> int:
    if argv[:1] == ["--dry-run"] and len(argv) == 3:
        who, answer = review(prompt_for(argv[1], argv[2], "(dry run)", "",
                                             os.environ.get("GITHUB_REPOSITORY", "MicroZ-LLC/AllInOneIME")))
        print(comment_body(who, answer, sh("git", "rev-parse", argv[2]).strip(), "local"))
        print(f"\nstatus review: {'failure' if any(map(blocking, answer['findings'])) else 'success'}")
        return 0
    repo, number = os.environ["GITHUB_REPOSITORY"], argv[0]
    run_url = f"{os.environ.get('GITHUB_SERVER_URL', 'https://github.com')}/{repo}/actions/runs/" \
              f"{os.environ.get('GITHUB_RUN_ID', '')}"
    pr = gh(f"repos/{repo}/pulls/{number}")
    if (pr["head"].get("repo") or {}).get("full_name") != repo:
        print("A PR from a fork: not reviewed here.")
        return 0
    head, base = pr["head"]["sha"], f"origin/{pr['base']['ref']}"

    def status(state: str, description: str) -> None:
        gh(f"repos/{repo}/statuses/{head}", body={"state": state, "context": "review",
                                                    "description": description[:140], "target_url": run_url})

    expected = os.environ.get("REVIEW_HEAD")  # the head the workflow's event is about; unset: not checked
    if expected is not None and expected != head:
        print(f"The PR's head is now {head}, not {expected}, which this run was started for: a newer run reviews it.",
              file=sys.stderr)
        return 0

    validated = os.environ.get("REVIEW_BASE")  # the base the workflow read its scripts from; unset: not checked
    if validated is not None and validated != pr["base"]["ref"]:
        print(f"The PR's base is {pr['base']['ref']}, not {validated!r}, which the workflow validated: not reviewed.",
              file=sys.stderr)
        status("error", f"The base is now {pr['base']['ref']}, not {validated or '(none)'}: run the Review workflow again")
        return 1

    status("pending", "Reviewing the change")
    try:
        sh("git", "checkout", "-q", "--detach", head)  # the reviewer reads the files as the PR has them
        other = other_repository(repo, pr["base"]["ref"], head)
        prompt = prompt_for(base, head, pr["title"], pr.get("body") or "", repo, other)
        who, answer = review(prompt)
    except Exception as error:
        print(error, file=sys.stderr)
        status("error", "The reviewer couldn't run: run the Review workflow again")
        return 1
    body = comment_body(who, answer, head, run_url)
    ids = sh("gh", "api", "--paginate", f"repos/{repo}/issues/{number}/comments",
             "--jq", f'.[] | select(.user.login == "github-actions[bot]" and (.body | startswith("{MARKER}"))) | .id')
    if ids.split():
        gh("-X", "PATCH", f"repos/{repo}/issues/comments/{ids.split()[0]}", body={"body": body})
    else:
        gh("-X", "POST", f"repos/{repo}/issues/{number}/comments", body={"body": body})
    blocks = [f for f in answer["findings"] if blocking(f)]
    if blocks:
        status("failure", f"{who}: {blocks[0]['title']}")
    else:
        status("success", f"{who}: {len(answer['findings'])} findings, none blocking")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
