#!/usr/bin/env python3
# Works on one GitHub issue, unattended, in the three jobs of .github/workflows/agent.yml:
#
#   python3 .github/agent/pipeline.py gate ISSUE          GitHub's machine: the base, the kind, the issue's digest
#   python3 .github/agent/pipeline.py build ISSUE OUT     the Mac mini: the agents; their work as data in OUT
#   python3 .github/agent/pipeline.py publish ISSUE OUT   GitHub's machine: checks OUT, pushes a branch, opens a draft
#
# The owner (or a maintainer: the label's sender has admin or maintain) labels an issue agent:build (a feature) or
# agent:fix (a bug). `gate` takes the release branch to build on from vars.AGENT_BASE (a canonical release-X.Y.Z that
# is a branch here) and the issue's digest (`digest`: its title and body as the label event carried them), refused when
# the issue already says otherwise. `build` reads the issue anonymously and stops unless it still has that digest, then
# works on a branch X.Y.Z/issue-N off the base, in one clone of this repository. The core
# (MicroZ-LLC/AllInOneIME-Core, AGENTS.md rule 19) is changed by hand: an agent whose issue needs it answers "blocked".
# The work is done by Claude Code agents that share no session:
#   build: implementer → independent acceptance-test author → checks → verifier
#   fix:   reproducer (a failing test) → fixer → checks → verifier
# The checks (`swift build`, `make lint-local` and `make test`) run here, not on the agents' word: no test that passed
# on the release branch may fail, and lint may not fail where it passed. The test author's files and the acceptance
# tests are put back if anyone else touches them, and nothing the pipeline owns changes (`owned_by_pipeline`). A failed
# check or a "fail" from the verifier goes back to the implementer, twice at most. Any stop (out of the Max plan's usage
# included) is said in the build's result as "stuck", with the work so far, if any, for a draft too; so is the build's
# own deadline (BUDGET, under the job's timeout-minutes). A cancelled job (the runner's SIGINT or SIGTERM) kills
# everything the build started and ends it without a result (`stopped`); the agents also get the job's
# RUNNER_TRACKING_ID, by which the runner kills what is left of a job when it ends.
#
# What each job holds. `build` holds no token at all (the repository is public): the agents run as the Mac mini's
# agents' user and can read whatever that user holds, so the job gives it nothing. Its work leaves as data, one artifact
# of two files: result.json (`read_result`) and mac.bundle, a git bundle of the one branch. `publish` runs this script
# from the workflow's own checkout, never anything from the artifact, with the job's token for the issue (its one
# comment, agent:stuck) and the GitHub App's for this repository alone (contents and pull requests: the push and the
# PR; the key is a secret of the environment agent-app, which only the default branch can use). It checks the issue
# again (`current_issue`), the result, then the bundle (`verify_bundle`: on the base's tip; git there reads no
# configuration but the clone's and fscks what it fetches: UBUNTU_GIT), refuses when the branch or any PR from it exists
# (`unused`: it only creates) or the base moved since (`unmoved`), pushes the new branch as one commit of its own with
# the bundle's tree (`own_commit`: none of the build's messages or names) and opens a draft PR that closes the issue
# (`open_pr`). The owner reads it, marks it ready (the quality gate's Mac tests and the review run then) and merges it:
# nothing here merges, marks a PR ready, or changes a branch or PR it didn't just create (nor deletes one: when GitHub
# doesn't open the PR after the push, the comment names the branch for a person to delete). What it says on GitHub is
# display text (`inert`) within GitHub's limits (`cut`), and what it logs holds no workflow command (`log`).
#
# The agents run on the Max plan through this Mac's Claude Code sign-in, never an API key. They don't commit or push:
# this script commits their work (author from AGENT_GIT_AUTHOR, dated when it commits), and publish pushes none of
# those commits, only its own.

from __future__ import annotations

import base64
import contextlib
import datetime as dt
import hashlib
import json
import os
import re
import shutil
import signal
import stat
import string
import subprocess
import sys
import tempfile
import traceback
import unicodedata
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = os.environ["GITHUB_REPOSITORY"]
OWNER, NAME = REPO.split("/")
URL = f"https://github.com/{REPO}.git"
WORK = Path.home() / ".agent-pipeline" / NAME
SCRATCH = Path(os.environ.get("RUNNER_TEMP", "/tmp")) / "agent-scratch"
RUN_URL = f"{os.environ.get('GITHUB_SERVER_URL', 'https://github.com')}/{REPO}/actions/runs/{os.environ.get('GITHUB_RUN_ID', '')}"
TRAILER = "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
# The author and committer of the one commit publish pushes (`own_commit`): the Actions bot, as GitHub's machine makes
# it (wiki-zh.yml commits as it too).
PUBLISHER = dict(GIT_AUTHOR_NAME="github-actions[bot]",
                 GIT_AUTHOR_EMAIL="41898282+github-actions[bot]@users.noreply.github.com",
                 GIT_COMMITTER_NAME="github-actions[bot]",
                 GIT_COMMITTER_EMAIL="41898282+github-actions[bot]@users.noreply.github.com")

# The labels: the owner's two (the kinds of work), and the one the pipeline adds when a person has to look.
BUILD, FIX, STUCK = "agent:build", "agent:fix", "agent:stuck"
KINDS = {"build": BUILD, "fix": FIX}
# Names the pipeline makes and reads back: a full commit id, a release branch (canonical: ASCII digits, no leading
# zero), an issue's digest.
SHA = re.compile(r"[0-9a-f]{40}")
RELEASE = re.compile(r"release-((?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*))")
DIGEST = re.compile(r"[0-9a-f]{64}")
# Git on GitHub's machine (gate, publish): no configuration but the clone's own, no LFS filter.
UBUNTU_GIT = dict(GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL="/dev/null", GIT_LFS_SKIP_SMUDGE="1")
ROUNDS = 3  # the first try, then two more after a failed check or verdict
MINUTES = {"implement": 120, "fix": 90, "acceptance": 60, "reproduce": 60, "verify": 60}
# The build's own deadline, in minutes: the steps' limits (MINUTES, `checks`) add up to more than the build job's
# timeout-minutes (600, agent.yml), so the build stops here first, as stuck with its work so far, leaving time to upload
# it.
BUDGET = 570
# Where the test author and the reproducer write: the tests.
TESTS = ("Tests/",)
# The acceptance tests, the test authors' alone (AGENTS.md rule 11: Tests/*/Acceptance/): whatever an implementer or
# fixer changes there is put back. Matched as `folded` paths.
ACCEPTANCE = re.compile(r"tests/[^/]+/acceptance/")
# What only a person changes (`folded` paths): what runs the gate and the pipeline (.github/, Scripts/, the Makefile by
# each name make reads), the package's manifests, pin and SwiftPM configuration (its dependency on the core, where it is
# fetched from), the lint's configuration and baseline; and in any folder .gitattributes (how git and GitHub show a
# change, `-diff` or `linguist-generated` folding it away in the PR, and what a checkout runs), git's other
# configuration a checkout carries (.gitmodules: where a later `git submodule` fetches from and what it runs;
# .lfsconfig: where git-lfs sends and fetches) and what a coding agent or an editor reads and acts on when it opens the
# folder: Claude Code's .claude/ (its settings' hooks run commands), CLAUDE.md, CLAUDE.local.md and .mcp.json (the
# servers it starts), Codex's .codex/, AGENTS.md and AGENTS.override.md (read in its place), Kiro's .kiro/, VS Code's
# .vscode/ (a task that runs when the folder opens) and .devcontainer/. A draft branch that changed one would run it on
# the machine of whoever opens the branch with that tool, and the instruction files steer every later agent and review.
OWNED_DIRS = (".github/", "scripts/", ".swiftpm/")
OWNED_FILES = ("makefile", "gnumakefile", "package.swift", "package.resolved", ".swiftlint.yml",
               ".swiftlint.baseline.json")
OWNED_MANIFEST = re.compile(r"package@swift-[^/]*\.swift")
OWNED_NAMES = {".gitattributes", ".gitmodules", ".lfsconfig", ".claude", "claude.md", "claude.local.md", ".mcp.json",
               ".codex", "agents.md", "agents.override.md", ".kiro", ".vscode",
               ".devcontainer"}  # a file or folder so named, in any folder
OFF_LIMITS = (".github/, Scripts/, the Makefile, the package's manifests, pin and SwiftPM configuration (and with them "
              "the dependency on the core), the lint's configuration and baseline, and in any folder .gitattributes, "
              ".gitmodules, .lfsconfig and the agents' and editors' configuration and instructions (.claude/, "
              "CLAUDE.md, CLAUDE.local.md, .mcp.json, .codex/, AGENTS.md, AGENTS.override.md, .kiro/, .vscode/, "
              ".devcontainer/)")
# The artifact `build` leaves for `publish`: its two files, each with its largest size; result.json's keys and the
# longest report.
ARTIFACT = {"result.json": 64 << 10, "mac.bundle": 200 << 20}
RESULT = {"issue", "base", "status", "report"}
REPORT_LIMIT = 10_000
# What would act on GitHub in text the build wrote: HTML and its entities, mentions, issue references (and the closing
# keywords with them), links (an issue's URL closes it too): a URL's `:/`, a `]` (which ends the text of every Markdown
# link and link definition: none follows, whatever its destination, `//host` or escaped slashes too) and the `www` of a
# bare `www.` (GitHub's autolink). `inert` puts a zero-width space (ZWSP) after each.
INERT = re.compile(r"[<&@#\]]|:/|(?i:www)(?=\.)")
ZWSP = "\u200b"
# GitHub takes a comment or a PR's body of at most 65,536 characters: what publish sends is cut to this many bytes of
# UTF-8 (`cut`), under that limit however it counts.
GITHUB_LIMIT = 60_000


def folded(path: str) -> str:
    """A path as a case-insensitive file system (the Mac's) and Unicode normalisation see it: two spellings of one
    folder compare equal."""
    return unicodedata.normalize("NFKC", path).casefold()


def owned_by_pipeline(path: str) -> bool:
    """What no agent changes: OWNED_DIRS, OWNED_FILES, Package@swift-<version>.swift at the root, and whatever is or is
    in a file or folder of OWNED_NAMES, in any folder."""
    path = folded(path)
    return path.startswith(OWNED_DIRS) or path in OWNED_FILES or OWNED_MANIFEST.fullmatch(path) is not None or \
        not OWNED_NAMES.isdisjoint(path.split("/"))


def is_acceptance(path: str) -> bool:
    return ACCEPTANCE.match(folded(path)) is not None


def branch_for(base: str, number: int) -> str:
    """0.6.5/issue-N beside release-0.6.5: the only branch the pipeline pushes for an issue. ValueError unless `base` is
    a canonical release branch's name (RELEASE) and `number` an issue's (an int, not a bool)."""
    m = RELEASE.fullmatch(base) if isinstance(base, str) else None
    if not m or type(number) is not int or number < 1:
        raise ValueError(f"not a release branch and an issue: {base!r}, {number!r}")
    return f"{m.group(1)}/issue-{number}"


def digest(title: str, body: str | None) -> str:
    """The issue as the label found it: the SHA-256 of its title, a newline and its body (none: empty), in UTF-8."""
    return hashlib.sha256(f"{title}\n{body or ''}".encode()).hexdigest()


class Queued(Exception):
    """The plan's usage is used up: the build stops, to be labelled again later."""


class Stuck(Exception):
    """A person has to look: the reason, then details."""

    def __init__(self, reason: str, details: str = ""):
        super().__init__(reason)
        self.reason, self.details = reason, details


class Refused(Stuck):
    """What the gate or `publish` won't take: said on the issue, nothing pushed."""


def log(message: str) -> None:
    """A line of the job's log (`scrub`bed). The runner acts on workflow commands in it (a line that starts with `::`,
    one that holds `##[`: an annotation, a mask, an output), and a message may hold an agent's words or a bundle's
    paths: a zero-width space goes between each `::` and in each `##[`."""
    text = re.sub(r":(?=:)|#(?=#\[)", lambda m: m.group() + ZWSP, scrub(message))
    print(f"[{dt.datetime.now():%H:%M:%S}] {text}", flush=True)


TOKENS = ("GH_TOKEN", "GITHUB_TOKEN", "AGENT_APP_TOKEN")


def scrub(text: str) -> str:
    """Text that goes to GitHub or the log, without the job's tokens in any form."""
    for token in {os.environ.get(name, "") for name in TOKENS} - {""}:
        text = text.replace(token, "***").replace(basic_auth(token), "***")
    return re.sub(r"(?i)(authorization:\s*\w+\s+)\S+", r"\1***", text)


def basic_auth(token: str) -> str:
    return base64.b64encode(f"x-access-token:{token}".encode()).decode()


def inert(text: str) -> str:
    """Text the build wrote, as display text on GitHub: a zero-width space after each start of HTML, an entity, a
    mention, an issue reference or a link (INERT), so it opens, mentions, references and closes nothing."""
    return INERT.sub(lambda m: m.group() + ZWSP, text)


def quoted(text: str) -> str:
    """The build's report as a block quote of display text (`inert`)."""
    return "\n".join(f"> {line}" for line in (inert(text.strip()) or "(empty)").splitlines())


def cut(text: str, limit: int = GITHUB_LIMIT) -> str:
    """`text` in at most `limit` bytes of UTF-8 (whole characters), saying where it was cut."""
    data = text.encode()
    return text if len(data) <= limit else data[:limit - 40].decode(errors="ignore") + "\n\n[cut: too long for GitHub]"


def shown(paths: list[str]) -> str:
    """The first 20 of the bundle's paths (or refs), for a refusal: each cut to 200 characters, its control and format
    characters (a line break, a bidirectional override) written as escapes, so a comment or the log shows it as it
    is."""
    def one(path: str) -> str:
        path = "".join(f"\\u{ord(c):04x}" if unicodedata.category(c) in ("Cc", "Cf", "Zl", "Zp") else c for c in path)
        return path if len(path) <= 200 else path[:200] + "…"
    return ", ".join(map(one, paths[:20])) + (f" and {len(paths) - 20} more" if len(paths) > 20 else "")


# The runner's files that change later steps of the job (their outputs, environment, PATH): no command but this script
# writes them.
STEP_FILES = ("GITHUB_OUTPUT", "GITHUB_ENV", "GITHUB_PATH", "GITHUB_STATE", "GITHUB_STEP_SUMMARY")


def tokenless_env() -> dict:
    """The environment of every command but `gh`: no token of any kind, nor the job's step files."""
    return {k: v for k, v in os.environ.items()
            if k not in TOKENS and k not in STEP_FILES and not k.startswith("ACTIONS_")}


# The process groups `run` started that may still be running (each command leads one): a cancelled build kills them
# (`stopped`) even when `ps` can't list what is under it.
ACTIVE: set[int] = set()


def run(args: list[str], cwd: Path | None = None, env: dict | None = None, input: str | None = None,
        timeout: float | None = None, check: bool = False, stderr_apart: bool = False,
        raw: bool = False) -> subprocess.CompletedProcess:
    """Runs a command in its own process group, so a timeout stops everything it started (`kill_tree`); without a token
    unless `env` gives one. Its stderr goes into stdout unless `stderr_apart`; its stdout is bytes as they are when
    `raw` (`paths`), else text (`text_of`). Its output goes to files, not pipes: a
    helper it left running (in a session of its own, out of reach) that holds them open doesn't keep `run` waiting
    once the command itself ended. Whatever ends `run` (a timeout, a signal's exception), the command's group is
    killed first."""
    with tempfile.TemporaryFile() as out_file, tempfile.TemporaryFile() as err_file:
        process = subprocess.Popen(args, cwd=cwd, env=tokenless_env() if env is None else env,
                                   start_new_session=True,
                                   stdin=subprocess.PIPE if input is not None else subprocess.DEVNULL,
                                   stdout=out_file, stderr=err_file if stderr_apart else subprocess.STDOUT)
        ACTIVE.add(process.pid)
        timed_out = False
        try:
            process.communicate(None if input is None else input.encode(), timeout=timeout)
        except subprocess.TimeoutExpired:
            kill_tree(process.pid)
            timed_out = True
        finally:  # what it left running in its group (an agent's background job) ends with it
            if process.pid > 1:
                with contextlib.suppress(OSError):
                    os.killpg(process.pid, signal.SIGKILL)
            if process.returncode is None:
                process.wait()
            ACTIVE.discard(process.pid)
        out_file.seek(0)
        out = out_file.read() if raw else text_of(out_file)
        err = text_of(err_file)
    if timed_out:
        err += f"\n[timed out after {timeout / 60:.0f} min]"
        process.returncode = 124
    result = subprocess.CompletedProcess(args, process.returncode, out, err)
    if check and result.returncode:
        said = out.decode(errors="replace") if raw else out
        raise RuntimeError(f"{' '.join(args[:3])} failed ({result.returncode}):\n{(said + result.stderr)[-3000:]}")
    return result


def text_of(file) -> str:
    """A command's output file as text: UTF-8 (a byte that isn't, replaced), its line ends as `\\n`."""
    file.seek(0)
    return file.read().decode(errors="replace").replace("\r\n", "\n").replace("\r", "\n")


def kill_tree(root: int) -> None:
    """SIGKILL for every process under `root` and its process group (an agent's command may start a session of its
    own), and for `root`'s group unless `root` is this script (what `run` starts leads a group); never this script's
    group. Read from `ps` before any is killed: a process whose parent dies moves under launchd."""
    if root <= 1:
        return
    listed, mine = "", os.getpgrp()
    with contextlib.suppress(OSError, subprocess.SubprocessError):
        listed = subprocess.run(["ps", "-A", "-o", "pid=", "-o", "ppid=", "-o", "pgid="], capture_output=True,
                                text=True, timeout=10, env=tokenless_env()).stdout
    under: dict[int, list[tuple[int, int]]] = {}
    for row in (line.split() for line in listed.splitlines()):
        if len(row) == 3 and all(n.isdigit() for n in row) and int(row[2]) != mine:  # not `ps` itself
            under.setdefault(int(row[1]), []).append((int(row[0]), int(row[2])))
    doomed, groups, todo = set(), {root} - {os.getpid()}, [root]
    while todo:
        for pid, group in under.get(todo.pop(), []):
            if pid not in doomed:
                doomed.add(pid)
                groups.add(group)
                todo.append(pid)
    for kill, target in [*((os.killpg, g) for g in groups - {mine}), *((os.kill, p) for p in doomed)]:
        with contextlib.suppress(OSError):
            kill(target, signal.SIGKILL)


GIT = ["git", "-c", "core.hooksPath=/dev/null"]


def git(*args: str, check: bool = True, env: dict | None = None, input: str | None = None, cwd: Path = WORK) -> str:
    return run([*GIT, *args], cwd=cwd, check=check, env=env, input=input).stdout.strip()


def gh_run(*args: str, input: str | None = None, app: bool = False) -> subprocess.CompletedProcess:
    """`gh` with the job's `github.token` (the issue), or the App's token (`app`: the push's repository); stderr
    apart."""
    token = os.environ.get("AGENT_APP_TOKEN" if app else "GH_TOKEN", "")
    return run(["gh", *args], input=input, stderr_apart=True, env=dict(tokenless_env(), GH_TOKEN=token))


def gh(*args: str, input: str | None = None, app: bool = False):
    result = gh_run(*args, input=input, app=app)
    if result.returncode:
        raise RuntimeError(f"gh {' '.join(args[:3])} failed ({result.returncode}):\n"
                           f"{(result.stdout + result.stderr)[-3000:]}")
    return json.loads(result.stdout) if result.stdout.strip() else None


def commit_env() -> dict:
    """The environment the pipeline commits and merges in: git dates them as it makes them (no date from outside)."""
    env = tokenless_env()
    env.pop("GIT_AUTHOR_DATE", None)
    env.pop("GIT_COMMITTER_DATE", None)
    return env


# MARK: GitHub

def labels(number: int, add: list[str] = (), remove: list[str] = ()) -> None:
    """With the job's token (the issue's), never the App's."""
    if add:
        gh("api", "-X", "POST", f"repos/{REPO}/issues/{number}/labels", "--input", "-",
           input=json.dumps({"labels": list(add)}))
    for name in remove:
        gh_run("api", "-X", "DELETE", f"repos/{REPO}/issues/{number}/labels/{name}")  # absent is fine


def comment(number: int, body: str) -> None:
    """With the job's token (the issue's), never the App's; `cut` to GitHub's limit."""
    gh("api", "-X", "POST", f"repos/{REPO}/issues/{number}/comments", "--input", "-",
       input=json.dumps({"body": cut(scrub(body))}))


def stop(number: int, heading: str, reason: str, details: str = "") -> None:
    """Says on the issue, in one comment of display text (`inert`, each part `cut` so the run's link stays), why nothing
    (more) happens; labels it agent:stuck, even when the comment fails."""
    try:
        comment(number, "\n\n".join(part for part in (f"**{heading}:** {cut(inert(reason), 20_000)}",
                                                       cut(inert(details), 30_000), f"([run]({RUN_URL}))") if part))
    finally:
        labels(number, add=[STUCK])


def fetch_issue(number: int) -> dict:
    """The issue as anyone reads it, from GitHub's API: `build` holds no token (the repository is public)."""
    result = run(["curl", "-fsS", "--proto", "=https", "--max-time", "60", "-H", "Accept: application/vnd.github+json",
                  f"https://api.github.com/repos/{REPO}/issues/{number}"], stderr_apart=True, timeout=120)
    if result.returncode:
        raise Stuck(f"GitHub's API didn't give the issue (curl's exit {result.returncode}): relabel to start again.",
                    result.stderr[-1000:])
    return json.loads(result.stdout)


def withdrawn(issue, kind: str, expected: str) -> str | None:
    """Why `issue` (as GitHub's API gives it) no longer has the label's approval, the one check of gate, build and
    publish: closed or not an issue (a PR), no longer labelled for `kind` (KINDS), or no longer what the gate hashed at
    the label (`expected`: its `digest`). None while it has it."""
    if not isinstance(issue, dict) or issue.get("state") != "open" or "pull_request" in issue:
        return "The issue is closed (or isn't an issue)."
    names = {label.get("name") for label in issue.get("labels") or [] if isinstance(label, dict)}
    if kind not in KINDS or KINDS[kind] not in names:
        return f"The issue has no {KINDS.get(kind, 'agent:build or agent:fix')} label any more."
    if digest(issue.get("title"), issue.get("body")) != expected:
        return ("The issue changed after the label (its title or body isn't what the gate read): relabel to build it "
                "as it is now.")
    return None


def current_issue(number: int, kind: str, expected: str) -> dict:
    """The issue now (the job's token), while it has the label's approval (`withdrawn`). Raises Refused."""
    issue = gh("api", f"repos/{REPO}/issues/{number}")
    if reason := withdrawn(issue, kind, expected):
        raise Refused(reason)
    return issue


def listed(folder: Path, ref: str, check: bool = True) -> bool:
    """Whether `ref` is in the repository now (`folder`: a clone of it), as anyone reads it."""
    return bool(run([*GIT, "ls-remote", "origin", ref], cwd=folder, check=check, stderr_apart=True).stdout.strip())


def unused(folder: Path, branch: str) -> None:
    """Create-only: refused when `branch` is in the repository (`folder`: a clone of it) already, or any PR, open or
    not, came from it."""
    if listed(folder, f"refs/heads/{branch}"):
        raise Refused(f"`{branch}` is in {REPO} already: publish only creates a branch, never replaces one. Keep what "
                      f"it holds, delete it, and relabel to start again.")
    if prs := gh("api", f"repos/{REPO}/pulls?head={OWNER}:{branch}&state=all", app=True):
        first = prs[0] if isinstance(prs, list) and isinstance(prs[0], dict) else {}
        raise Refused(f"`{branch}` has had a pull request already (#{first.get('number')}, {first.get('state')}): "
                      f"publish only opens new ones. This issue is built again on another release, or by hand.")


def pr_fields(kind: str, number: int) -> str:
    if kind == "fix":
        return f"Bug fix: yes\nReproduction test: Issue{number}Tests\nFollow-up of: none"
    return "Bug fix: no\nReproduction test: none\nFollow-up of: none"


def open_pr(number: int, title: str, base: str, branch: str, result: dict, kind: str) -> dict:
    """The one PR publish opens, with the App's token: a draft from `branch` into `base`, titled as the issue (cut to
    200 characters; "[stuck] " first for unfinished work), whose body closes the issue and quotes the build's report as
    display text (`quoted`)."""
    stuck = result["status"] == "stuck"
    what = ("The build stopped before it was done: this is its work so far, for a person to finish or close." if stuck
            else "Read the change, then mark it ready for review (the quality gate's Mac tests and the independent "
                 "review run then), and merge it once they pass.")
    body = (f"Closes #{number}.\n\n{pr_fields(kind, number)}\n\nBuilt by the agent pipeline from the issue as it was "
            f"when it was labelled. {what}\n\n**The build's report** ({result['status']}):\n\n"
            f"{quoted(result['report'])}\n\n"
            f"[Run]({RUN_URL})\n\n🤖 Generated with [Claude Code](https://claude.com/claude-code)")
    return gh("api", "-X", "POST", f"repos/{REPO}/pulls", "--input", "-", app=True,
              input=json.dumps({"title": ("[stuck] " if stuck else "") + title[:200], "head": branch, "base": base,
                                "body": cut(scrub(body)), "draft": True}))


# MARK: git

def push(refspec: str, cwd: Path) -> bool:
    """Creates the ref of one `<commit>:<ref>` with the App's token, which is never stored in the clone nor on a command
    line. Only on GitHub's machine, in a fresh clone (`scratch_clone`). Never a plain force: the lease names the ref with
    no value, so git sends it only while the ref isn't there (create-only). False (logged) when the ref is there now;
    when the push failed otherwise (a rule of the repository, the App's permission, the network), raises Refused with
    what git said."""
    ref = refspec.split(":", 1)[1]
    env = dict(tokenless_env(), GIT_CONFIG_COUNT="1", GIT_CONFIG_KEY_0="http.https://github.com/.extraheader",
               GIT_CONFIG_VALUE_0=f"AUTHORIZATION: basic {basic_auth(os.environ['AGENT_APP_TOKEN'])}")
    lease = f"--force-with-lease={ref}:"
    result = run([*GIT, "push", "-q", lease, "origin", refspec], env=env, cwd=cwd)
    if not result.returncode:
        return True
    log(f"not pushed: {refspec}\n{result.stdout[-1000:]}")
    if listed(cwd, ref, check=False):
        return False
    raise Refused(f"{REPO} refused the push of `{ref.removeprefix('refs/heads/')}`, or it didn't get there: nothing "
                  f"was pushed. What git said is below.", f"```\n{cut(result.stdout.strip(), 20_000)}\n```")


def own_commit(cwd: Path, head: str, base: str, number: int) -> str:
    """The one commit publish pushes for the build's verified `head` (`verify_bundle`): `head`'s tree, on the commit of
    `base` where the branch leaves it (their one merge-base: the base's tip, `verify_bundle`), its message and author
    the pipeline's (PUBLISHER), dated now. The build's commits are its word, as its report is: pushed as they are, a
    "Fixes #N" in a message closes issue N when the branch merges, a "[skip ci]" skips the quality gate's runs, and an
    author or a trailer names anyone."""
    start = git("merge-base", f"refs/remotes/origin/{base}", head, cwd=cwd)
    message = (f"Agent pipeline: the work for issue #{number}\n\nBuilt on {base} by the agent pipeline, as one commit: "
               f"its draft PR quotes the build's report.\n\n{TRAILER}\n")
    return git("commit-tree", f"{head}^{{tree}}", "-p", start, "-F", "-", input=message, cwd=cwd,
               env=dict(commit_env(), **PUBLISHER))


def commit(message: str, start: str, cwd: Path = WORK) -> str | None:
    """Commits whatever the agent left (its own commits since `start` folded in). None if it changed nothing."""
    if git("rev-parse", "HEAD", cwd=cwd) != start:
        git("reset", "-q", "--soft", start, cwd=cwd)
    git("add", "-A", cwd=cwd)
    if not git("diff", "--cached", "--name-only", cwd=cwd):
        return None
    git("commit", "-q", "-F", "-", env=commit_env(), input=f"{message.strip()}\n\n{TRAILER}\n", cwd=cwd)
    return git("rev-parse", "HEAD", cwd=cwd)


def paths(*args: str, cwd: Path) -> list[str]:
    """The paths a git command lists with `-z`, as they are: its bytes split at NUL (no quoting, no line end turned
    into another), each read as UTF-8. Refused for one that isn't (a name the pipeline can't check or put back)."""
    listed = run([*GIT, *args], cwd=cwd, check=True, stderr_apart=True, raw=True).stdout.split(b"\0")
    try:
        return [path.decode() for path in listed if path]
    except UnicodeDecodeError:
        odd = [path.decode(errors="backslashreplace") for path in listed if not is_utf8(path)]
        raise Refused(f"The change has paths that aren't UTF-8: {shown(odd)}.") from None


def is_utf8(data: bytes) -> bool:
    try:
        data.decode()
    except UnicodeDecodeError:
        return False
    return True


def changed_since(at: str, cwd: Path = WORK) -> list[str]:
    """Paths that differ from commit `at`: committed since, staged, unstaged or untracked (not ignored). A rename is
    its old path and its new one."""
    tracked = paths("diff", "-z", "--name-only", "--no-renames", at, cwd=cwd)
    untracked = paths("ls-files", "-z", "--others", "--exclude-standard", cwd=cwd)
    return sorted(set(tracked) | set(untracked))


def put_back(paths: list[str], at: str, cwd: Path = WORK) -> list[str]:
    """Restores these paths as they were at commit `at` (deleting ones that didn't exist). Those that differed."""
    differed = []
    for path in paths:
        if run([*GIT, "cat-file", "-e", f"{at}:{path}"], cwd=cwd).returncode == 0:
            if run([*GIT, "diff", "--quiet", at, "--", path], cwd=cwd).returncode:
                git("checkout", at, "--", path, cwd=cwd)
                differed.append(path)
        elif (cwd / path).exists():
            git("rm", "-q", "-f", "--cached", "--ignore-unmatch", "--", path, cwd=cwd)
            (cwd / path).unlink()
            differed.append(path)
    return differed


def guard(protected: list[str], protected_at: str | None, base_sha: str, start: str, cwd: Path = WORK) -> list[str]:
    """Puts back what an implementer may not change: the test author's files (as at `protected_at`, its commit), the
    acceptance tests already there when it started (`start`), and what the pipeline owns (as on the base). What it put
    back, said."""
    notes = [f"{p} (written by the test author)" for p in put_back(protected, protected_at, cwd)] \
        if protected_at else []
    accepted = [p for p in changed_since(start, cwd) if is_acceptance(p) and p not in protected]
    notes += [f"{p} (an acceptance test)" for p in put_back(accepted, start, cwd)]
    owned = [p for p in changed_since(base_sha, cwd) if owned_by_pipeline(p)]
    return notes + [f"{p} (the pipeline's: {OFF_LIMITS} are off limits)" for p in put_back(owned, base_sha, cwd)]


def tests_only(start: str, cwd: Path = WORK) -> list[str]:
    """For the test author and the reproducer: drops their changes outside the tests (TESTS), and what the pipeline owns
    in them (`owned_by_pipeline`); returns the test files."""
    put_back([p for p in changed_since(start, cwd) if not p.startswith(TESTS) or owned_by_pipeline(p)], start, cwd)
    return changed_since(start, cwd)


def set_author(cwd: Path) -> None:
    """The commits' author: AGENT_GIT_AUTHOR ("Name <email>"), when it is set."""
    if m := re.fullmatch(r"\s*(.+?)\s*<(.+)>\s*", os.environ.get("AGENT_GIT_AUTHOR") or ""):
        git("config", "user.name", m.group(1), cwd=cwd)
        git("config", "user.email", m.group(2), cwd=cwd)


def fetch_base(base: str) -> str:
    """`base` from origin into refs/remotes/origin/<base>, the full name every revision argument for it uses (no tag or
    other ref can stand for it); its commit."""
    git("fetch", "-q", "--prune", "--force", "origin", f"+refs/heads/{base}:refs/remotes/origin/{base}")
    return git("rev-parse", "--verify", f"refs/remotes/origin/{base}^{{commit}}")


def prepare(base: str, branch: str) -> str:
    """A fresh clone on `branch` at `base`'s tip: nothing of the last build's is kept (the agents could change all of
    it: its git configuration, what is ignored, .build and ThirdParty, which the next build compiles and links). That
    commit."""
    if WORK.exists():
        run(["chmod", "-R", "u+w", str(WORK)])  # a folder an agent made read-only
        shutil.rmtree(WORK, ignore_errors=True)
        if WORK.exists():
            raise Stuck(f"The last build's clone ({WORK.name}) can't be removed.")
    WORK.parent.mkdir(parents=True, exist_ok=True)
    run([*GIT, "clone", "-q", URL, str(WORK)], check=True)
    set_author(WORK)
    at = fetch_base(base)
    git("checkout", "-q", "-f", "-B", branch, f"refs/remotes/origin/{base}")
    SCRATCH.mkdir(parents=True, exist_ok=True)
    return at


# MARK: checks

class Checks:
    def __init__(self, built: bool, passed: bool, failures: set[str], log: str, linted: bool = False,
                 lint_log: str = ""):
        self.built, self.passed, self.failures, self.log = built, passed, failures, log
        self.linted, self.lint_log = linted, lint_log

    def summary(self) -> str:
        # `make test` runs the pinned core's tests that need the input method, then the app's: each prints its own
        # total.
        m = re.findall(r"Test run with (\d+) tests? in \d+ suites? (?:passed|failed)", self.log)
        return f"{sum(map(int, m))} tests" if m else "the tests"


FAILURE = [re.compile(r"^✘ Test (?!run with )(.+?)(?: with \d+ test cases?)? failed after", re.M),
           re.compile(r"^Test Case '-\[(\S+ \S+)\]' failed", re.M)]
PASSED = [re.compile(r"^✔ Test (?!run with )(.+?)(?: with \d+ test cases?)? passed after", re.M),
          re.compile(r"^Test Case '-\[(\S+ \S+)\]' passed", re.M)]


def named(patterns: list[re.Pattern], log: str) -> set[str]:
    """The tests a run's log names in lines of `patterns` (FAILURE, PASSED)."""
    return {name for pattern in patterns for name in pattern.findall(log)}


def checks(base: str) -> Checks:
    """Builds, lints (its baselines compared with the base branch's, as CI does) and tests what the agents left, in an
    environment without any token: their code runs here. The lint is `make lint-local`, `make lint` without the pin's
    part (core-resolved, core-pin): the pin is the pipeline's (`owned_by_pipeline`), as it is on the base."""
    env = tokenless_env()
    build = run(["make", "deps"], cwd=WORK, env=env, timeout=1800)
    if build.returncode == 0:
        build = run(["swift", "build"], cwd=WORK, env=env, timeout=1800)
    if build.returncode:
        return Checks(False, False, set(), build.stdout[-8000:])
    lint = run(["make", "-k", "lint-local", f"LINT_BASE=refs/remotes/origin/{base}"], cwd=WORK, env=env, timeout=1800)
    test = run(["make", "test"], cwd=WORK, env=env, timeout=3600)
    return Checks(True, test.returncode == 0, named(FAILURE, test.stdout), test.stdout, lint.returncode == 0,
                  lint.stdout)


def regressions(baseline: Checks, now: Checks, base: str) -> str | None:
    """What fails now that didn't on the release branch: `make lint-local`, and the tests (one that fails only once is
    run again)."""
    if not now.built:
        return f"`swift build` fails:\n\n```\n{now.log[-6000:]}\n```"
    lint = None
    if baseline.linted and not now.linted:
        noise = re.compile(r"^\[\d+/\d+\]|^(?:Building|Build complete|Compiling|Fetch|Comput|Creating|Working copy"
                           r"|Planning)")
        lines = "\n".join(line for line in now.lint_log.splitlines() if not noise.match(line))
        lint = f"`make lint-local` fails:\n\n```\n{lines[-4000:]}\n```"
    tests = test_regressions(baseline, now, base)
    return "\n\n".join(problem for problem in (lint, tests) if problem) or None


def retest(names: set[str], env: dict) -> Checks | None:
    """Runs only the tests that failed again (`swift test --filter`, the build already there): passed when each of
    them is seen to pass, failed (those) when one is seen to fail; None when one of them isn't seen to run (a test whose
    display name isn't its function's, or the pinned core's: a count of tests can't say which ran) or the run failed
    otherwise (a crash, a timeout, a build error), so the caller runs it all."""
    # An XCTest failure is "Class method"; `--filter` takes "Class/method".
    escaped = [re.escape(re.sub(r"^([\w.]+) (\w+)$", r"\1/\2", name)) for name in sorted(names)]
    quiet = dict(env, AWS_CONFIG_FILE="/nonexistent/aws-config", AWS_SHARED_CREDENTIALS_FILE="/nonexistent/aws-credentials",
                 ALLINONEIME_REQUIRE_RIME_DATA="1")
    result = run(["swift", "test", "--filter", "|".join(escaped)], cwd=WORK, env=quiet, timeout=1800)
    failures = named(FAILURE, result.stdout)
    if not names <= failures | named(PASSED, result.stdout):
        return None
    if failures & names:
        return Checks(True, False, failures & names, result.stdout)
    return None if result.returncode else Checks(True, True, set(), result.stdout)


def test_regressions(baseline: Checks, now: Checks, base: str) -> str | None:
    """What fails now that didn't on the release branch, once run again: the tests that failed, alone (`retest`), else
    the whole suite, which then passes or fails only where the release branch fails."""
    if now.passed or (now.failures and not now.failures - baseline.failures):
        return None
    suspects = now.failures - baseline.failures
    again = retest(suspects, tokenless_env()) if suspects else None
    if again is None:
        again = checks(base)
    new = again.failures - baseline.failures
    if again.passed or (again.failures and not new):
        return None
    lines = [line for line in again.log.splitlines() if line.startswith(("✘", "error:", "Test Case"))]
    names = ", ".join(sorted(new)) if new else "the test run itself (a crash, or a build error in the tests)"
    return f"`make test` fails: {names}\n\n```\n{chr(10).join(lines)[-6000:] or again.log[-6000:]}\n```"


# MARK: agents

SCHEMAS = {
    "work": {"type": "object", "required": ["status", "summary", "commit_message"], "properties": {
        "status": {"type": "string", "enum": ["done", "blocked"]},
        "summary": {"type": "string"}, "commit_message": {"type": "string"},
        "question": {"type": "string"}}},
    "tests": {"type": "object", "required": ["summary", "commit_message"], "properties": {
        "summary": {"type": "string"}, "commit_message": {"type": "string"},
        "reproduced": {"type": "boolean"}, "failing_tests": {"type": "array", "items": {"type": "string"}},
        "notes": {"type": "string"}}},
    "verdict": {"type": "object", "required": ["verdict", "summary", "problems"], "properties": {
        "verdict": {"type": "string", "enum": ["pass", "fail"]},
        "summary": {"type": "string"}, "problems": {"type": "array", "items": {"type": "string"}}}},
}
OUT_OF_USAGE = re.compile(r"usage limit|limit (?:reached|will reset)|hit your (?:usage )?limit|out of (?:extra )?usage"
                          r"|rate.?limit|\b429\b", re.I)
# An agent's environment: these alone. RUNNER_TRACKING_ID (no secret) is how the runner finds and kills what is left of
# a job when it ends, even after a SIGKILL no handler sees.
ENV = ("HOME", "USER", "LOGNAME", "PATH", "SHELL", "TMPDIR", "LANG", "LC_ALL", "TERM", "DEVELOPER_DIR",
       "RUNNER_TRACKING_ID")


PROMPTS: dict[str, str] = {}  # .github/agent/*.md, read once before the first agent runs (`build`): agents can't
# rewrite a later agent's prompt in the runner's checkout


def agent(role: str, schema: str, read_only: bool = False, **values) -> dict:
    prompt = string.Template(PROMPTS[role]).safe_substitute(values, scratch=SCRATCH)
    denied = ["Bash(git push:*)", "Bash(gh:*)"] + (["Edit", "Write", "NotebookEdit"] if read_only else [])
    args = ["claude", "-p", "--permission-mode", "bypassPermissions",
            "--append-system-prompt", PROMPTS["rules"],
            "--output-format", "json", "--json-schema", json.dumps(SCHEMAS[schema]),
            "--disallowedTools", *denied]
    env = {k: os.environ[k] for k in ENV if k in os.environ}  # no GitHub or Actions tokens
    env["AGENT_SCRATCH"] = str(SCRATCH)
    log(f"{role}: started")
    result = run(args, cwd=WORK, env=env, input=prompt, timeout=MINUTES[role] * 60, stderr_apart=True)
    try:
        out = json.loads(result.stdout)
    except ValueError:
        out = {}
    reply = out.get("structured_output")
    if result.returncode == 0 and not out.get("is_error") and isinstance(reply, dict):
        log(f"{role}: {json.dumps(reply, ensure_ascii=False)[:2000]}")
        return reply
    text = f"{out.get('result') or result.stdout[-2000:]}\n{result.stderr[-2000:]}".strip()
    if OUT_OF_USAGE.search(text):
        raise Queued("The Max plan's usage is used up for now.")
    raise Stuck(f"The {role} agent stopped without an answer (exit {result.returncode}).", f"```\n{text[-3000:]}\n```")


# MARK: build (the Mac mini)

def keep_tests(message: str, start: str, cwd: Path = WORK) -> tuple[list[str], str | None]:
    """The test author's or reproducer's work: only its tests kept, committed. Its files and its commit."""
    files = tests_only(start, cwd)
    return files, commit(message, start, cwd)


def listing(files: list[str]) -> str:
    return "\n".join(f"- {p}" for p in files) or "(none)"


def build(number: int, out: Path) -> int:
    """The agents' phase, from the gate's outputs alone (AGENT_BASE, AGENT_KIND, AGENT_DIGEST, in the environment) and
    the issue as anyone reads it (`fetch_issue`). Its work goes to `out` for `publish` (`write_out`: result.json always,
    whatever stops it but a cancelled job: `stopped`); nothing here writes to GitHub."""
    if [k for k in os.environ if k.startswith("AGENT_APP")]:
        sys.exit("build: an App variable is set here: no App credential may reach the Mac mini")
    out = out.resolve()  # git writes the bundle from the clone's folder
    shutil.rmtree(out, ignore_errors=True)
    out.mkdir(parents=True)
    signals = (signal.SIGINT, signal.SIGTERM, signal.SIGALRM)
    before = {signum: signal.signal(signum, stopped) for signum in signals}
    signal.alarm(BUDGET * 60)
    try:
        return build_issue(number, out, os.environ.get("AGENT_BASE", ""))
    finally:
        signal.alarm(0)
        for signum, handler in before.items():
            signal.signal(signum, handler)


def stopped(signum: int, frame) -> None:
    """The build's signals. Whatever it started is killed at once (`kill_tree`), the agents and their commands. SIGALRM
    is its own deadline (BUDGET): it stops as stuck, with its work so far (`give_up`). SIGINT and SIGTERM are the
    runner's, for a cancelled job: it ends, leaving no result (publish says it ended without one)."""
    kill_tree(os.getpid())
    for group in ACTIVE - {0, 1}:  # the commands' groups, even when `ps` listed nothing
        with contextlib.suppress(OSError):
            os.killpg(group, signal.SIGKILL)
    if signum == signal.SIGALRM:
        raise Stuck(f"Out of time: the build stops after {BUDGET} minutes, before its job's limit.")
    log(f"stopped ({signal.Signals(signum).name}): everything the build started is killed")
    sys.exit(128 + signum)


def build_issue(number: int, out: Path, base: str) -> int:
    branch = base_sha = None
    try:
        PROMPTS.update({p.stem: p.read_text() for p in HERE.glob("*.md")})
        try:
            branch = branch_for(base, number)
        except ValueError:
            raise Stuck(f"The base {base[:100]!r} (AGENT_BASE, from the gate) isn't a release branch's name, "
                        f"release-X.Y.Z.") from None
        kind, labelled = os.environ.get("AGENT_KIND", ""), os.environ.get("AGENT_DIGEST", "")
        if kind not in KINDS or not DIGEST.fullmatch(labelled):
            raise Stuck("The gate's kind or digest (AGENT_KIND, AGENT_DIGEST) is missing or malformed.")
        # Before any clone or agent: the issue still has the owner's label and says what they labelled.
        issue = fetch_issue(number)
        if reason := withdrawn(issue, kind, labelled):
            raise Stuck(reason)
        log(f"#{number} ({kind}) on {branch} off {base}")
        base_sha = prepare(base, branch)
        text = f"# #{number} {issue['title']}\n\n{(issue.get('body') or '').strip() or '(no description)'}"
        values = dict(number=number, issue=text, base=base, branch=branch, base_sha=base_sha,
                      version=base.removeprefix("release-"), protected="(none yet)", reproduction="")
        baseline = checks(base)
        if not baseline.built or (not baseline.passed and not baseline.failures):
            raise Stuck(f"`{base}` itself doesn't build or test here.", f"```\n{baseline.log[-4000:]}\n```")
        log(f"baseline: {baseline.summary()}, {len(baseline.failures)} failing")

        protected, protected_at, test_notes = [], None, ""
        if kind == "fix":
            start = git("rev-parse", "HEAD")
            tests = agent("reproduce", "tests", **values)
            protected, protected_at = keep_tests(tests["commit_message"], start)
            test_notes = tests["summary"]
            if not tests.get("reproduced", True):
                test_notes += "\n\nNo test could reproduce it: " + tests.get("notes", "")
            values.update(protected=listing(protected), reproduction=test_notes)

        feedback, tests_written = "", kind == "fix"
        for round in range(1, ROUNDS + 1):
            start = git("rev-parse", "HEAD")
            work = agent("implement" if kind == "build" else "fix", "work",
                         feedback=f"\n## What the last round got wrong\n\n{feedback}\n" if feedback else "", **values)
            if work["status"] == "blocked":
                raise Stuck("The agent needs an answer before it can go on.", work.get("question") or work["summary"])
            notes = guard(protected, protected_at, base_sha, start)
            commit(work["commit_message"], start)

            if not tests_written:
                start = git("rev-parse", "HEAD")
                tests = agent("acceptance", "tests", implementation=work["summary"], **values)
                protected, protected_at = keep_tests(tests["commit_message"], start)
                test_notes, tests_written = tests["summary"], True
                values["protected"] = listing(protected)

            problem = regressions(baseline, checks(base), base)
            if problem is None:
                verdict = agent("verify", "verdict", read_only=True, implementation=work["summary"],
                                acceptance=test_notes or "(none)", put_back="\n".join(notes) or "(nothing)", **values)
                git("reset", "-q", "--hard", "HEAD")
                git("clean", "-q", "-fd")
                if verdict["verdict"] == "pass":
                    break
                problem = verdict["summary"] + "\n\n" + "\n".join(f"- {p}" for p in verdict["problems"])
            if notes:
                problem += "\n\nPut back, because you may not change them:\n" + "\n".join(f"- {n}" for n in notes)
            log(f"round {round} failed: {problem[:1000]}")
            if round == ROUNDS:
                raise Stuck(f"Still not right after {ROUNDS} rounds.", problem)
            feedback = problem

        base_sha = catch_up(base, branch, base_sha, baseline)
        summary = (f"**Change** (implementer): {work['summary']}\n\n**Tests** (a separate agent): "
                   f"{test_notes or '(none)'}\n\n**Verifier:** pass. {verdict['summary']}")
        if not write_out(out, number, base, "ready", summary, branch, base_sha):
            raise Stuck("The verifier passed it, but nothing changed.")
        return 0
    except Queued as reason:
        # No work kept: relabelling later starts it again (publish creates a branch only where there is none).
        log(f"out of usage: {reason}")
        write_out(out, number, base, "stuck", f"Out of usage: {reason} Relabel later to start again.")
        return 1
    except Stuck as stuck:
        give_up(out, number, base, branch, base_sha, stuck.reason, stuck.details)
        return 1
    except Exception:
        give_up(out, number, base, branch, base_sha, "The pipeline itself failed.",
                f"```\n{traceback.format_exc()[-3000:]}\n```")
        return 1


def catch_up(base: str, branch: str, base_sha: str, baseline: Checks) -> str:
    """Merges the base into the branch when it moved while this ran, and checks again. The base's commit now."""
    now = fetch_base(base)
    if now == base_sha:
        return base_sha
    log(f"{base} moved: merging it in")
    merge = ["merge", "--no-ff", "-q", "-m", f"Merge branch '{base}' into {branch}", f"refs/remotes/origin/{base}"]
    if run([*GIT, *merge], cwd=WORK, env=commit_env()).returncode:
        git("merge", "--abort", check=False)
        raise Stuck(f"`{base}` changed while this ran, and merging it in conflicts.")
    if problem := regressions(baseline, checks(base), base):
        raise Stuck(f"After merging the newer `{base}` in, the checks fail.", problem)
    return now


def write_out(out: Path, number: int, base: str, status: str, report: str, branch: str | None = None,
              start: str | None = None) -> bool:
    """For `publish`: result.json (exactly RESULT's keys, the report cut to REPORT_LIMIT, the file to its size in
    ARTIFACT: `read_result` reads it back), and mac.bundle when `branch`
    has commits on `start` (that one branch, on top of it), past the deadline (BUDGET) if need be. Whether it made the
    bundle."""
    signal.alarm(0)
    bundled = bool(branch and start) and git("rev-list", "--count", f"{start}..refs/heads/{branch}") != "0"
    if bundled:
        git("bundle", "create", "-q", str(out / "mac.bundle"), f"refs/heads/{branch}", f"^{start}")
    if len(report) > REPORT_LIMIT:
        report = report[:REPORT_LIMIT - 20] + "\n\n[cut here]"
    # UTF-8 as it is (an emoji is 4 bytes, not 12 of ASCII escapes; what UTF-8 can't hold, a lone surrogate, is "?"),
    # and cut again while the file is over the size publish reads (ARTIFACT).
    while len(data := json.dumps(dict(issue=number, base=base, status=status, report=report), indent=1,
                                 ensure_ascii=False).encode(errors="replace")) > ARTIFACT["result.json"]:
        report = report[:len(report) * 3 // 4] + "\n\n[cut here]"
    (out / "result.json").write_bytes(data)
    return bundled


def give_up(out: Path, number: int, base: str, branch: str | None, base_sha: str | None, reason: str,
            details: str) -> None:
    """The build's stop, as its result ("stuck": why), with the work so far, if any, for a draft (`publish`)."""
    signal.alarm(0)  # the deadline doesn't cut this short
    log(f"stuck: {reason}\n{details}")
    report = f"Stopped: {reason}\n\n{details}".strip()
    try:
        write_out(out, number, base, "stuck", report, branch, base_sha)
    except Exception as error:
        log(f"couldn't keep the work so far: {error}")
        (out / "mac.bundle").unlink(missing_ok=True)
        write_out(out, number, base, "stuck", report)


# MARK: publish (GitHub's machine)

def bundle_header(bundle: Path) -> tuple[list[str], list[tuple[str, str]]]:
    """A bundle's prerequisites (commits) and refs (commit, name), from its header (git's bundle formats v2 and v3), all
    of them: refused unless the blank line that ends it comes within 64 KiB."""
    with open(bundle, "rb") as f:
        data = f.read(1 << 16)
    if b"\n\n" not in data:
        raise Refused("The build's mac.bundle has no header that ends within 64 KiB (the blank line after its refs).")
    head = data.split(b"\n\n", 1)[0].decode(errors="replace").splitlines()
    if not head or head[0] not in ("# v2 git bundle", "# v3 git bundle"):
        raise Refused("It isn't a git bundle.")
    requires, refs = [], []
    for line in head[1:]:
        if line.startswith("-"):
            requires.append(line[1:].split(" ", 1)[0])
        elif not line.startswith("@"):
            sha, _, name = line.partition(" ")
            refs.append((sha, name))
    return requires, refs


def verify_bundle(cwd: Path, bundle: Path, branch: str, base: str) -> str:
    """Checks the build's bundle in a fresh clone of `base` (`cwd`) and fetches it: it verifies; it holds exactly the
    one ref refs/heads/`branch`, on commits of the base (its prerequisites are ancestors of refs/remotes/origin/`base`);
    it leaves the base at its tip (their one merge-base, worked out here: no commit the build names counts; with more
    than one, as after a criss-cross merge, no one diff shows what merging it would undo; an older commit would give
    the draft the base's older files); and its change, from there to its head,
    read with renames as a deletion and an addition, changes something, touches nothing the pipeline owns
    (`owned_by_pipeline`), adds or changes no symbolic link or gitlink (a submodule), only adds acceptance tests
    (`is_acceptance`), and adds no path the Mac's disk takes for another (`clashes`). Returns its commit; raises Refused
    saying which check failed (its paths `shown`)."""
    what, tip = f"The build's mac.bundle for `{branch}`", f"refs/remotes/origin/{base}"

    def on_base(commit: str) -> bool:
        return run([*GIT, "merge-base", "--is-ancestor", commit, tip], cwd=cwd).returncode == 0

    if run([*GIT, "bundle", "verify", "-q", str(bundle)], cwd=cwd).returncode:
        raise Refused(f"{what} doesn't verify (`git bundle verify`).")
    requires, refs = bundle_header(bundle)
    if [name for _, name in refs] != [f"refs/heads/{branch}"]:
        raise Refused(f"{what} holds {shown([name for _, name in refs]) or 'no ref'}, not refs/heads/{branch} alone.")
    if not requires or not all(SHA.fullmatch(r) and on_base(r) for r in requires):
        raise Refused(f"{what} sits on {shown(requires) or 'nothing'}, not on commits of `{base}`.")
    git("-c", "transfer.fsckObjects=true", "-c", "fetch.fsckObjects=true", "fetch", "-q", str(bundle),
        f"+refs/heads/{branch}:refs/heads/{branch}", cwd=cwd)
    head = git("rev-parse", "--verify", f"refs/heads/{branch}^{{commit}}", cwd=cwd)
    starts = run([*GIT, "merge-base", "--all", tip, head], cwd=cwd, stderr_apart=True).stdout.split()
    if len(starts) > 1:
        raise Refused(f"{what} has {len(starts)} merge bases with `{base}` (it merges commits of the base that the "
                      f"base's tip merged too): no one diff shows what merging it would put back.")
    if not starts or not SHA.fullmatch(starts[0]) or not on_base(starts[0]):
        raise Refused(f"{what} shares no history with `{base}`.")
    if starts[0] != git("rev-parse", "--verify", f"{tip}^{{commit}}", cwd=cwd):
        raise Refused(f"{what} leaves `{base}` at an older commit, not at its tip: `{base}` moved on after the build "
                      f"began, and the draft would hold its older files (the workflows, the pin, the acceptance "
                      f"tests). Relabel to build on the tip.")
    listed = paths("diff", "--raw", "-z", "--no-renames", starts[0], head, cwd=cwd)
    changes = [(meta.split()[1], meta.split()[-1][:1], path) for meta, path in zip(listed[0::2], listed[1::2])]
    if not changes:
        raise Refused(f"{what} changes nothing on `{base}`.")
    if off := [path for _, _, path in changes if owned_by_pipeline(path)]:
        raise Refused(f"{what} changes what only a person changes: {shown(off)}. That is {OFF_LIMITS}.")
    if linked := [path for mode, _, path in changes if mode in ("120000", "160000")]:
        raise Refused(f"{what} adds or changes a symbolic link or a submodule: {shown(linked)}.")
    if tests := [path for _, status, path in changes if status != "A" and is_acceptance(path)]:
        raise Refused(f"{what} changes, deletes or renames acceptance tests: {shown(tests)}. It may only add new ones.")
    if clashing := clashes([path for _, status, path in changes if status == "A"],
                           paths("ls-tree", "-r", "-z", "--name-only", head, cwd=cwd)):
        raise Refused(f"{what} adds {shown(clashing)}, which the Mac's case-insensitive disk takes for another file or "
                      f"folder of the branch, or puts in one (the same name in another case): checked out there, one "
                      f"replaces or joins the other.")
    return head


def clashes(added: list[str], tree: list[str]) -> list[str]:
    """The paths of `added` that are another path of `tree` (all of the branch's files) on the Mac's disk (`folded`
    alike, spelt otherwise), or are in a folder that is another's so (`sources/` beside `Sources/`), or a file where it
    has a folder, or a folder where it has a file."""
    files: dict[str, set[str]] = {}
    folders: dict[str, set[str]] = {}  # each folder, folded, and how the tree spells it
    for path in tree:
        files.setdefault(folded(path), set()).add(path)
        for folder in parents(path):
            folders.setdefault(folded(folder), set()).add(folder)

    def clash(path: str) -> bool:
        key = folded(path)
        return bool(files.get(key, set()) - {path}) or key in folders or \
            any(folded(folder) in files or folders.get(folded(folder), set()) - {folder} for folder in parents(path))
    return [path for path in added if clash(path)]


def parents(path: str) -> list[str]:
    """The folders `path` is in, outermost first: a/b/c → a, a/b."""
    parts = path.split("/")
    return ["/".join(parts[:i]) for i in range(1, len(parts))]


def unmoved(folder: Path, base: str) -> None:
    """Refused when `base` in the repository now isn't the tip the scratch clone (`folder`) fetched, which
    `verify_bundle` found the bundle on: the draft is only made on the base's tip."""
    now = run([*GIT, "ls-remote", "origin", f"refs/heads/{base}"], cwd=folder, check=True, stderr_apart=True).stdout
    if now.split()[:1] != [git("rev-parse", "--verify", f"refs/remotes/origin/{base}^{{commit}}", cwd=folder)]:
        raise Refused(f"`{base}` moved while this ran: the draft would hold its older files. Relabel to build on its "
                      f"tip.")


def scratch_clone(base: str) -> Path:
    """A fresh clone of `base` alone (trees and commits, no tags, no checkout: nothing of it is ever written out),
    anonymously: the repository is public."""
    folder = SCRATCH / "mac"
    shutil.rmtree(folder, ignore_errors=True)
    folder.parent.mkdir(parents=True, exist_ok=True)
    run([*GIT, "clone", "-q", "--filter=blob:none", "--no-checkout", "--no-tags", "--single-branch", "--branch", base,
         URL, str(folder)], check=True)
    return folder


def read_result(out: Path, number: int, base: str) -> dict:
    """The build's artifact in `out`, checked before anything is written anywhere: nothing but its two files
    (ARTIFACT), each a regular file (not a link) within its size; and result.json exactly RESULT's keys: this issue
    (an int), the gate's base (AGENT_BASE, `base`: not the file's own word), "ready" or "stuck", and a report of at most
    REPORT_LIMIT characters. The result; raises Refused."""
    for name in sorted(os.listdir(out)):
        if name not in ARTIFACT:
            why = ": a change of the core is made by hand, not by the pipeline" if name.endswith(".bundle") else ""
            raise Refused(f"The build's artifact holds {name[:100]!r}, not only result.json and mac.bundle{why}.")
        info = os.lstat(out / name)
        if not stat.S_ISREG(info.st_mode) or info.st_size > ARTIFACT[name]:
            raise Refused(f"The build's {name} isn't a regular file of at most {ARTIFACT[name] >> 10} KiB.")
    try:
        result = json.loads((out / "result.json").read_bytes())
    except (OSError, ValueError, RecursionError) as error:
        raise Refused(f"The build's artifact has no readable result.json ({error.__class__.__name__}).") from None
    if not isinstance(result, dict) or set(result) != RESULT:
        raise Refused("The build's result.json doesn't have exactly the keys issue, base, status and report.")
    if type(result["issue"]) is not int or result["issue"] != number:
        raise Refused(f"The build's result.json isn't for issue #{number}.")
    if result["base"] != base:
        raise Refused(f"The build's result.json isn't for `{base}`, the gate's base.")
    if result["status"] not in ("ready", "stuck"):
        raise Refused("The build's result.json says neither ready nor stuck.")
    if not isinstance(result["report"], str) or len(result["report"]) > REPORT_LIMIT:
        raise Refused(f"The build's result.json has no report of at most {REPORT_LIMIT} characters.")
    return result


# How the build job ended (AGENT_BUILD_RESULT, its `needs.build.result`) and the one status a result it wrote then
# has: `build` exits 0 after "ready" alone. Any other end (cancelled: the run's publish still runs) publishes nothing.
ENDED = {"success": "ready", "failure": "stuck"}


def publish(number: int, out: Path) -> int:
    """Checks the build's artifact and opens its draft PR (see the top of this file); runs nothing from the artifact,
    and reads it only when the build succeeded or failed (ENDED) and its download did (AGENT_DOWNLOAD, the step's
    outcome). 0 when it opened one; else 1, said on the issue with agent:stuck."""
    out = out.resolve()  # git reads the bundle from the scratch clone's folder
    try:
        base = os.environ.get("AGENT_BASE", "")
        try:
            branch = branch_for(base, number)
        except ValueError:
            raise Refused(f"The base {base[:100]!r} (vars.AGENT_BASE, from the gate) isn't a release branch's name, "
                          f"release-X.Y.Z.") from None
        issue = current_issue(number, os.environ.get("AGENT_KIND", ""), os.environ.get("AGENT_DIGEST", ""))
        ended = os.environ.get("AGENT_BUILD_RESULT", "")
        if ended not in ENDED:
            raise Refused(f"The build was {ended[:20] or 'not run'}: nothing of it is published, whatever it left. "
                          f"Relabel to start again.")
        if os.environ.get("AGENT_DOWNLOAD") != "success" or not out.is_dir() or not any(out.iterdir()):
            raise Refused(f"The build ended ({ended}) without a result: relabel to start again.")
        result = read_result(out, number, base)
        if ENDED[ended] != result["status"]:
            raise Refused(f"The build's result.json says {result['status']}, but its job ended in {ended} (a build "
                          f"that wrote it ends in {'success' if result['status'] == 'ready' else 'failure'}): "
                          f"relabel to start again.")
        if not (out / "mac.bundle").exists():
            if result["status"] == "ready":
                raise Refused("The build's result.json says ready, but the artifact has no mac.bundle.")
            comment(number, f"**Stopped:** the build ended before it changed anything. Its report:\n\n"
                            f"{quoted(result['report'])}\n\n([run]({RUN_URL}))")
            labels(number, add=[STUCK])
            return 1
        folder = scratch_clone(base)
        head = verify_bundle(folder, out / "mac.bundle", branch, base)
        unused(folder, branch)
        unmoved(folder, base)
        kind, labelled = os.environ.get("AGENT_KIND", ""), os.environ.get("AGENT_DIGEST", "")
        current_issue(number, kind, labelled)  # again, just before each write: the approval may be gone by now
        if not push(f"{own_commit(folder, head, base, number)}:refs/heads/{branch}", folder):
            raise Refused(f"`{branch}` appeared in {REPO} while this ran: nothing was pushed.")
        try:
            current_issue(number, kind, labelled)
        except Refused as refused:
            raise Stuck(f"`{branch}` is pushed to {REPO}, but no draft PR was opened: {refused.reason} Delete the "
                        f"branch `{branch}` (and relabel to start again).") from None
        try:
            pr = open_pr(number, issue["title"], base, branch, result, kind)
        except Exception as error:
            # Publish deletes no branch: the person who reads this does, before a relabel can create it again.
            raise Stuck(f"`{branch}` is pushed to {REPO}, but GitHub didn't open its draft PR: delete the branch "
                        f"`{branch}`, then relabel to start again.", f"```\n{str(error)[-2000:]}\n```") from None
        link = f"#{pr.get('number')} ({pr.get('html_url')})"
        if result["status"] == "ready":
            comment(number, f"A draft PR is open: {link}. Read it, mark it ready for review (the Mac tests and the "
                            f"review run then), and merge it once its checks pass. ([run]({RUN_URL}))")
        else:
            comment(number, f"The build stopped before it was done: its work so far is the draft {link}, whose "
                            f"description says why. ([run]({RUN_URL}))")
            labels(number, add=[STUCK])
        log(f"#{number}: {link}")
        return 0
    except Stuck as stuck:
        reason, details = stuck.reason, stuck.details
    except Exception:
        reason, details = "the pipeline itself failed.", f"```\n{traceback.format_exc()[-3000:]}\n```"
    log(f"not published: {reason}\n{details}")
    try:
        stop(number, "Not published", reason, details)
    except Exception:  # the log says it: a traceback of its own would print the reason as it is
        log(f"and not said on the issue:\n{traceback.format_exc()}")
    return 1


# MARK: gate (GitHub's machine)

def gate(number: int) -> int:
    """After the workflow found the label's sender to be a maintainer: the base (AGENT_BASE, from vars.AGENT_BASE: a
    canonical release-X.Y.Z that is a branch here), the kind (LABEL, the label event's), and the issue's digest from the
    label event's title and body (ISSUE_TITLE, ISSUE_BODY, through the step's environment), refused when the issue now
    gives another (`current_issue`). Prints them and writes them as the job's outputs (GITHUB_OUTPUT), and takes
    agent:stuck off; a refusal is said on the issue with agent:stuck, and nothing is output. 0, else 1."""
    try:
        base = os.environ.get("AGENT_BASE", "")
        try:
            branch_for(base, number)
        except ValueError:
            raise Refused(f"vars.AGENT_BASE ({base[:100]!r}) isn't a release branch's name, release-X.Y.Z.") from None
        listed = run([*GIT, "ls-remote", "--exit-code", URL, f"refs/heads/{base}"], stderr_apart=True)
        if listed.returncode or f"refs/heads/{base}" not in [line.partition("\t")[2] for line in
                                                              listed.stdout.splitlines()]:
            raise Refused(f"There's no branch `{base}` (vars.AGENT_BASE) in {REPO} to build on.")
        kind = next((k for k, label in KINDS.items() if label == os.environ.get("LABEL")), "")
        if not kind:
            raise Refused("The label isn't agent:build or agent:fix.")
        labelled = digest(os.environ.get("ISSUE_TITLE", ""), os.environ.get("ISSUE_BODY"))
        current_issue(number, kind, labelled)
    except Stuck as refused:
        log(f"not built: {refused.reason}")
        stop(number, "Not built", refused.reason, refused.details)
        return 1
    labels(number, remove=[STUCK])
    outputs = dict(issue=number, kind=kind, base=base, digest=labelled)
    lines = "".join(f"{key}={value}\n" for key, value in outputs.items())
    print(lines, end="")
    if os.environ.get("GITHUB_OUTPUT"):
        with open(os.environ["GITHUB_OUTPUT"], "a") as output:
            output.write(lines)
    return 0


USAGE = "gate ISSUE | build ISSUE OUT | publish ISSUE OUT"


def main(args: list[str]) -> int:
    command = args[0] if args else ""
    if len(args) != {"gate": 2, "build": 3, "publish": 3}.get(command) or not re.fullmatch(r"[1-9][0-9]{0,8}", args[1]):
        sys.exit(f"usage: {sys.argv[0]} {USAGE}")
    number = int(args[1])
    if command == "build":
        return build(number, Path(args[2]))
    os.environ.update(UBUNTU_GIT)  # GitHub's machine
    return gate(number) if command == "gate" else publish(number, Path(args[2]))


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
