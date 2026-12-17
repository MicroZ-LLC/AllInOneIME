#!/usr/bin/env python3
# Works on one GitHub issue end to end, unattended, on the Mac mini's Actions runner (.github/workflows/agent.yml):
#
#   python3 .github/agent/pipeline.py ISSUE
#   python3 .github/agent/pipeline.py --finish [ISSUE]    merge what passed its checks (every agent:merging issue)
#
# An issue labelled agent:build (a feature) or agent:fix (a bug) by a maintainer is built on a branch X.Y.Z/issue-N
# off the open release branch (the newest release-X.Y.Z with no vX.Y.Z tag), in two clones side by side: this repository
# and the core's (MicroZ-LLC/AllInOneIME-Core, AGENTS.md rule 19), each at its release-X.Y.Z, the core's put in place of
# the pinned one (`swift package edit allinoneime-core --path <its clone>`) so that the agents see one tree and one
# build. The work is done by Claude Code agents that share no session:
#   build: implementer → independent acceptance-test author → checks → verifier
#   fix:   reproducer (a failing test) → fixer → checks → verifier
# The checks (`swift build`, `make lint-local` and `make test` here, the core's `make lint` and Scripts/test.sh in its
# clone) run here, not on the agents' word: no test that passed on the release branch may fail, and lint may not fail
# where it passed. The test author's files and the acceptance
# tests are put back if anyone else touches them, and nothing under .github/ changes, in either clone.
# A failed check or a "fail" from the verifier goes back to the implementer, twice at most. When the verifier passes,
# the work goes into PRs to the release branches, routed by what changed (`route`): this repository alone, one PR here;
# the core, a PR there and one here that pins its head (the "pin PR", a draft until the core's merges, AGENTS.md rule
# 16). They merge like everyone's: only once the required checks pass (each repository's quality gate and the
# independent review, its .github/workflows/quality.yml and review.yml, which a PR made with the GitHub App's token
# starts by itself). The issue gets agent:merging, and this job ends (the gates need this runner). Then `pipeline.py
# --finish`, run every hour by agent-queue.yml, takes one step at a time (`next_step`): merges the core's PR, moves the
# pin here to its merge commit, merges the PR here, closes the issue; a required check that fails gets the
# issue agent:stuck with a comment saying which, and once it is run again and passes, the PR still merges. Otherwise
# the work is left in a draft PR and the issue gets agent:stuck with a comment saying why. Out of usage (the Max plan's
# limit), or no open release branch: agent:queued, and agent-queue.yml starts it again later. AGENT_BASE names another
# branch to build on, for trying the pipeline out: the same name in both repositories (a release-X.Y.Z older than the
# last tag, such as release-0.0.1, runs the gates as a release branch does, and is never taken for the open one).
#
# The agents run on the Max plan through this Mac's Claude Code sign-in, never an API key, and without the GitHub
# token. They don't commit or push: this script commits their work (author from AGENT_GIT_AUTHOR, dated when it
# commits) and pushes it. The token is a GitHub App's installation token for both repositories (GH_TOKEN, from the
# workflow); one lasts an hour, so with the App's key on stdin (AGENT_APP_KEY_STDIN=1: never in the environment, which
# the agents' processes could read) this script makes a new one when it gets old (`github_token`).

from __future__ import annotations

import base64
import datetime as dt
import json
import os
import re
import shutil
import signal
import string
import subprocess
import sys
import time
import traceback
import urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = os.environ["GITHUB_REPOSITORY"]
OWNER, NAME = REPO.split("/")
WORK = Path.home() / ".agent-pipeline" / NAME
# The core's repository and its clone, beside this one's; `swift package edit` puts it in place of the pinned core.
CORE_NAME = "AllInOneIME-Core"
CORE_REPO = f"{OWNER}/{CORE_NAME}"
CORE_WORK = WORK.parent / CORE_NAME
CORE_PACKAGE = "allinoneime-core"
SCRATCH = Path(os.environ.get("RUNNER_TEMP", "/tmp")) / "agent-scratch"
RUN_URL = f"{os.environ.get('GITHUB_SERVER_URL', 'https://github.com')}/{REPO}/actions/runs/{os.environ.get('GITHUB_RUN_ID', '')}"
TRAILER = "Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"

BUILD, FIX = "agent:build", "agent:fix"
WORKING, QUEUED, STUCK, DONE = "agent:working", "agent:queued", "agent:stuck", "agent:done"
MERGING = "agent:merging"
# What a PR has to pass before it merges, whatever the branch protection says (it adds any other check it requires):
# the quality gate's last job (a check run) and the independent review (a commit status), the workflows that run them.
GATE, REVIEW = "Quality gate", "review"
GATE_WORKFLOWS = ("quality.yml", "review.yml")
TRUSTED = {"OWNER", "MEMBER", "COLLABORATOR"}
# The pipeline's own earlier comments: the App's (its slug, from the workflow), or Actions' from before it had one.
OWN = {"github-actions[bot]", f"{os.environ.get('AGENT_APP_SLUG') or 'github-actions'}[bot]"}
ROUNDS = 3  # the first try, then two more after a failed check or verdict
MINUTES = {"implement": 120, "fix": 90, "acceptance": 60, "reproduce": 60, "verify": 60}
# Where the test author and the reproducer write, in each clone: its tests.
TESTS = ("Tests/",)
# The acceptance tests, the test authors' alone (AGENTS.md rule 11: Tests/*/Acceptance/, in each repository): whatever
# an implementer or fixer changes there is put back.
ACCEPTANCE = re.compile(r"Tests/[^/]+/Acceptance/")


class Clone:
    """One of the job's two checkouts: `key` names it in the dicts below ("mac" or "core")."""

    def __init__(self, key: str, repo: str, path: Path):
        self.key, self.repo, self.path = key, repo, path

    @property
    def url(self) -> str:
        return f"https://github.com/{self.repo}.git"


MAC, CORE = Clone("mac", REPO, WORK), Clone("core", CORE_REPO, CORE_WORK)
CLONES = (MAC, CORE)


def owned_by_pipeline(clone: Clone, path: str) -> bool:
    """What no agent changes in that clone: .github/ (both), and here Package.resolved, which SwiftPM rewrites while
    the core is edited (it drops the core's pin) and only the pipeline sets (`pin_core`)."""
    return path.startswith(".github/") or (clone is MAC and path == "Package.resolved")


def is_acceptance(path: str) -> bool:
    return ACCEPTANCE.match(path) is not None


class Queued(Exception):
    """Try again later: no open release branch, or the plan's usage is used up."""


class Stuck(Exception):
    """A person has to look: the reason, then details for the issue comment."""

    def __init__(self, reason: str, details: str = ""):
        super().__init__(reason)
        self.reason, self.details = reason, details


def log(message: str) -> None:
    print(f"[{dt.datetime.now():%H:%M:%S}] {scrub(message)}", flush=True)


def scrub(text: str) -> str:
    """Text that goes to GitHub or the log, without any of the job's tokens in any form."""
    for token in {*TOKENS, os.environ.get("GH_TOKEN", "")} - {""}:
        text = text.replace(token, "***").replace(basic_auth(token), "***")
    return re.sub(r"(?i)(authorization:\s*\w+\s+)\S+", r"\1***", text)


def basic_auth(token: str) -> str:
    return base64.b64encode(f"x-access-token:{token}".encode()).decode()


def run(args: list[str], cwd: Path | None = None, env: dict | None = None, input: str | None = None,
        timeout: float | None = None, check: bool = False, stderr_apart: bool = False) -> subprocess.CompletedProcess:
    """Runs a command in its own process group, so a timeout stops everything it started.
    Its stderr goes into stdout unless `stderr_apart`."""
    process = subprocess.Popen(args, cwd=cwd, env=env, text=True, start_new_session=True,
                               stdin=subprocess.PIPE if input is not None else subprocess.DEVNULL,
                               stdout=subprocess.PIPE,
                               stderr=subprocess.PIPE if stderr_apart else subprocess.STDOUT)
    try:
        out, err = process.communicate(input, timeout=timeout)
    except subprocess.TimeoutExpired:
        os.killpg(process.pid, signal.SIGKILL)
        out, err = process.communicate()
        err = (err or "") + f"\n[timed out after {timeout / 60:.0f} min]"
        process.returncode = 124
    result = subprocess.CompletedProcess(args, process.returncode, out, err or "")
    if check and result.returncode:
        raise RuntimeError(f"{' '.join(args[:3])} failed ({result.returncode}):\n{(out + result.stderr)[-3000:]}")
    return result


# No hooks: the agents can write the clones' .git/hooks, and a hook would run with the token in its environment.
GIT = ["git", "-c", "core.hooksPath=/dev/null"]


def git(*args: str, check: bool = True, env: dict | None = None, input: str | None = None, cwd: Path = WORK) -> str:
    return run([*GIT, *args], cwd=cwd, check=check, env=env, input=input).stdout.strip()


def gh_run(*args: str, input: str | None = None) -> subprocess.CompletedProcess:
    """`gh` with a token that has time left; its stderr apart."""
    github_token()
    return run(["gh", *args], input=input, stderr_apart=True)


def gh(*args: str, input: str | None = None):
    result = gh_run(*args, input=input)
    if result.returncode:
        raise RuntimeError(f"gh {' '.join(args[:3])} failed ({result.returncode}):\n"
                           f"{(result.stdout + result.stderr)[-3000:]}")
    return json.loads(result.stdout) if result.stdout.strip() else None


def tokenless_env() -> dict:
    """The environment for what runs the agents' code or SwiftPM: no GitHub token, no App key's name."""
    return {k: v for k, v in os.environ.items()
            if k not in ("GH_TOKEN", "GITHUB_TOKEN") and not k.startswith("AGENT_APP")}


def commit_env() -> dict:
    """The environment the pipeline commits and merges in: git dates them as it makes them (no date from outside)."""
    env = dict(os.environ)
    env.pop("GIT_AUTHOR_DATE", None)
    env.pop("GIT_COMMITTER_DATE", None)
    return env


# MARK: the token

APP_KEY = ""  # the GitHub App's private key, read from stdin by __main__ (AGENT_APP_KEY_STDIN=1)
TOKENS: list[str] = []  # every token this run has used, for `scrub`
TOKEN_AGE = 45 * 60  # an installation token lasts an hour: a new one after this many seconds
token_made = time.monotonic()  # the workflow made GH_TOKEN just before this started


def github_token() -> str:
    """The installation token gh and git use (GH_TOKEN): the workflow's, replaced by a new one once it is TOKEN_AGE old,
    when this has the App's key (without it, the workflow's alone, as before)."""
    global token_made
    if APP_KEY and time.monotonic() - token_made > TOKEN_AGE:
        os.environ["GH_TOKEN"] = installation_token()
        token_made = time.monotonic()
        log("a new installation token")
    token = os.environ.get("GH_TOKEN", "")
    if token and token not in TOKENS:
        TOKENS.append(token)
    return token


def b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def app_jwt(app_id: str, key: str, now: int | None = None) -> str:
    """The App's JSON Web Token (RS256, ten minutes), signed by openssl with the key passed through a pipe (no file, no
    command line)."""
    now = int(time.time()) if now is None else now
    signing = b64url(json.dumps({"alg": "RS256", "typ": "JWT"}).encode()) + "." + b64url(
        json.dumps({"iat": now - 60, "exp": now + 540, "iss": app_id}).encode())
    read, write = os.pipe()
    try:
        os.write(write, key.encode())  # a key is a few KB: the pipe holds it before openssl reads
        os.close(write)
        write = -1
        signed = subprocess.run(["openssl", "dgst", "-sha256", "-sign", f"/dev/fd/{read}"], input=signing.encode(),
                                capture_output=True, pass_fds=(read,), timeout=60)
    finally:
        os.close(read)
        if write >= 0:
            os.close(write)
    if signed.returncode or not signed.stdout:
        raise RuntimeError(f"openssl couldn't sign the App's token: {signed.stderr.decode(errors='replace')[-500:]}")
    return signing + "." + b64url(signed.stdout)


def api(method: str, path: str, bearer: str, body: dict | None = None) -> dict:
    request = urllib.request.Request(f"https://api.github.com/{path}", method=method,
                                     data=json.dumps(body).encode() if body is not None else None,
                                     headers={"Authorization": f"Bearer {bearer}",
                                              "Accept": "application/vnd.github+json",
                                              "X-GitHub-Api-Version": "2022-11-28"})
    with urllib.request.urlopen(request, timeout=60) as response:
        return json.loads(response.read() or b"{}")


def installation_token() -> str:
    """A new installation token of the App for both repositories (its installation from the workflow, or looked up)."""
    jwt = app_jwt(os.environ["AGENT_APP_ID"], APP_KEY)
    installation = os.environ.get("AGENT_APP_INSTALLATION_ID") or api("GET", f"repos/{REPO}/installation", jwt)["id"]
    return api("POST", f"app/installations/{installation}/access_tokens", jwt,
               {"repositories": [NAME, CORE_NAME]})["token"]


# MARK: GitHub

def labels(number: int, add: list[str] = (), remove: list[str] = ()) -> None:
    if add:
        gh("api", "-X", "POST", f"repos/{REPO}/issues/{number}/labels", "--input", "-",
           input=json.dumps({"labels": list(add)}))
    for name in remove:
        gh_run("api", "-X", "DELETE", f"repos/{REPO}/issues/{number}/labels/{name}")  # absent is fine


def comment(number: int, body: str) -> None:
    gh("api", "-X", "POST", f"repos/{REPO}/issues/{number}/comments", "--input", "-",
       input=json.dumps({"body": scrub(body)}))


def permission(login: str) -> str:
    result = gh_run("api", f"repos/{REPO}/collaborators/{login}/permission", "--jq", ".permission")
    return result.stdout.strip() if result.returncode == 0 else "none"


APPROVAL = """query($owner: String!, $name: String!, $number: Int!) {
  repository(owner: $owner, name: $name) { issue(number: $number) {
    lastEditedAt authorAssociation
    timelineItems(itemTypes: [LABELED_EVENT], last: 50) {
      nodes { ... on LabeledEvent { createdAt actor { login } label { name } } } } } } }"""


def approval(issue: dict) -> str:
    """build or fix, from the latest agent label a maintainer put on the issue."""
    data = gh("api", "graphql", "-f", f"query={APPROVAL}", "-f", f"owner={OWNER}", "-f", f"name={NAME}",
              "-F", f"number={issue['number']}")["data"]["repository"]["issue"]
    current = {label["name"] for label in issue["labels"]} & {BUILD, FIX}
    events = [e for e in data["timelineItems"]["nodes"] if e and e["label"]["name"] in current]
    if not events:
        raise Stuck("The issue has no agent:build or agent:fix label.")
    last = events[-1]
    actor = (last.get("actor") or {}).get("login", "")
    if permission(actor) not in ("admin", "maintain"):
        raise Stuck(f"The label was added by @{actor}, who isn't a maintainer of this repository.")
    edited = data.get("lastEditedAt")
    if data["authorAssociation"] not in TRUSTED and edited and edited > last["createdAt"]:
        raise Stuck("The issue was edited after it was labelled. A maintainer has to read it and label it again.")
    return "fix" if last["label"]["name"] == FIX else "build"


def issue_text(issue: dict) -> str:
    """The issue and the comments the agents may read: maintainers' and this pipeline's own."""
    parts = [f"# #{issue['number']} {issue['title']}\n\n{(issue.get('body') or '').strip() or '(no description)'}"]
    for c in gh("api", f"repos/{REPO}/issues/{issue['number']}/comments?per_page=100") or []:
        own = c["user"]["login"] in OWN
        if c["author_association"] in TRUSTED or own:
            who = "an earlier run of this pipeline" if own else f"@{c['user']['login']} (maintainer)"
            parts.append(f"## Comment by {who}, {c['created_at'][:10]}\n\n{c['body'].strip()}")
    return "\n\n".join(parts)


def ensure_pr(repo: str, branch: str, base: str, title: str, body: str, draft: bool) -> dict | None:
    """The branch's open PR in `repo`, made or updated. None where Actions may not create PRs (an organization setting,
    which a GitHub App's token isn't held to)."""
    body = scrub(body)
    prs = gh("api", f"repos/{repo}/pulls?head={OWNER}:{branch}&state=open")
    if not prs:
        result = gh_run("api", "-X", "POST", f"repos/{repo}/pulls", "--input", "-",
                        input=json.dumps({"title": title, "head": branch, "base": base, "body": body, "draft": draft}))
        if result.returncode and "not permitted to create" in result.stdout + result.stderr:
            log("Actions may not create pull requests here: merging without one")
            return None
        if result.returncode:
            raise RuntimeError(f"creating the PR failed: {(result.stdout + result.stderr)[-2000:]}")
        return json.loads(result.stdout)
    pr = prs[0]
    gh("api", "-X", "PATCH", f"repos/{repo}/pulls/{pr['number']}", "--input", "-",
       input=json.dumps({"title": title, "body": body}))
    if pr["draft"] and not draft:
        mark_ready(pr["node_id"])
    return pr


def mark_ready(node_id: str) -> None:
    gh("api", "graphql", "-f", f"id={node_id}", "-f",
       "query=mutation($id: ID!) { markPullRequestReadyForReview(input: {pullRequestId: $id}) { clientMutationId } }")


# MARK: git

def push(*refspecs: str, force: bool = False, cwd: Path = WORK) -> None:
    """Pushes with the job's token, which is never stored in the clone nor on a command line."""
    env = dict(os.environ, GIT_CONFIG_COUNT="1", GIT_CONFIG_KEY_0="http.https://github.com/.extraheader",
               GIT_CONFIG_VALUE_0=f"AUTHORIZATION: basic {basic_auth(github_token())}")
    git("push", "-q", *(["--force"] if force else []), "origin", *refspecs, env=env, cwd=cwd)


def commit(message: str, start: str, cwd: Path = WORK) -> str | None:
    """Commits whatever the agent left (its own commits since `start` folded in). None if it changed nothing."""
    if git("rev-parse", "HEAD", cwd=cwd) != start:
        git("reset", "-q", "--soft", start, cwd=cwd)
    git("add", "-A", cwd=cwd)
    if not git("diff", "--cached", "--name-only", cwd=cwd):
        return None
    git("commit", "-q", "-F", "-", env=commit_env(), input=f"{message.strip()}\n\n{TRAILER}\n", cwd=cwd)
    return git("rev-parse", "HEAD", cwd=cwd)


def changed_since(at: str, cwd: Path = WORK) -> list[str]:
    """Paths that differ from commit `at`: committed since, staged, unstaged or untracked (not ignored)."""
    tracked = git("diff", "--name-only", at, cwd=cwd).splitlines()
    untracked = git("ls-files", "--others", "--exclude-standard", cwd=cwd).splitlines()
    return sorted(set(tracked) | set(untracked))


def put_back(paths: list[str], at: str, cwd: Path = WORK) -> list[str]:
    """Restores these paths as they were at commit `at` (deleting ones that didn't exist). Returns those that differed."""
    differed = []
    for path in paths:
        if run(["git", "cat-file", "-e", f"{at}:{path}"], cwd=cwd).returncode == 0:
            if run(["git", "diff", "--quiet", at, "--", path], cwd=cwd).returncode:
                git("checkout", at, "--", path, cwd=cwd)
                differed.append(path)
        elif (cwd / path).exists():
            git("rm", "-q", "-f", "--cached", "--ignore-unmatch", "--", path, cwd=cwd)
            (cwd / path).unlink()
            differed.append(path)
    return differed


def where(clone: Clone, path: str) -> str:
    """A path as the agents and the issue read it: the core's with its repository's name."""
    return path if clone is MAC else f"{CORE_NAME}: {path}"


def guard(clone: Clone, protected: list[str], protected_at: str | None, base_sha: str, start: str) -> list[str]:
    """Puts back, in one clone, what an implementer may not change: the test author's files, the acceptance tests
    already there when it started (`start`), and what the pipeline owns (.github/, the pin's Package.resolved)."""
    cwd = clone.path
    notes = [f"{where(clone, p)} (written by the test author)" for p in put_back(protected, protected_at, cwd)] \
        if protected_at else []
    accepted = [p for p in changed_since(start, cwd) if is_acceptance(p) and p not in protected]
    notes += [f"{where(clone, p)} (an acceptance test)" for p in put_back(accepted, start, cwd)]
    owned = [p for p in changed_since(base_sha, cwd) if owned_by_pipeline(clone, p)]
    return notes + [f"{where(clone, p)} (the pipeline's: .github/ and the pin are off limits)"
                    for p in put_back(owned, base_sha, cwd)]


def tests_only(start: str, cwd: Path = WORK) -> list[str]:
    """For the test author and the reproducer: drops their changes outside the tests (TESTS), returns the test files."""
    put_back([p for p in changed_since(start, cwd) if not p.startswith(TESTS)], start, cwd)
    return changed_since(start, cwd)


def heads() -> dict[str, str]:
    return {clone.key: git("rev-parse", "HEAD", cwd=clone.path) for clone in CLONES}


def set_author(cwd: Path) -> None:
    if m := re.fullmatch(r"\s*(.+?)\s*<(.+)>\s*", os.environ.get("AGENT_GIT_AUTHOR", "")):
        git("config", "user.name", m.group(1), cwd=cwd)
        git("config", "user.email", m.group(2), cwd=cwd)


def swiftpm(*args: str) -> subprocess.CompletedProcess:
    """`swift package …` here, without the token (SwiftPM fetches the public repositories anonymously)."""
    return run(["swift", "package", *args], cwd=WORK, env=tokenless_env(), timeout=1800)


def end_edit() -> None:
    """The pinned core again: `swift package unedit`, then the committed Package.resolved (SwiftPM dropped the core's
    pin from it while it was edited)."""
    swiftpm("unedit", "--force", CORE_PACKAGE)  # not edited (a first run, an earlier unedit) is fine
    git("checkout", "-q", "HEAD", "--", "Package.resolved")


def prepare(base: str, branch: str) -> dict[str, str]:
    """Both clones on `branch` at their `base`, clean, the core's edited in place of the pinned one. Their commits."""
    if (WORK / ".git").exists():
        swiftpm("unedit", "--force", CORE_PACKAGE)  # an earlier job's edit; the checkout below sets the files back
    for clone in CLONES:
        if not (clone.path / ".git").exists():
            clone.path.parent.mkdir(parents=True, exist_ok=True)
            run(["git", "clone", "-q", clone.url, str(clone.path)], check=True)
        git("remote", "set-url", "origin", clone.url, cwd=clone.path)
        set_author(clone.path)
        git("merge", "--abort", check=False, cwd=clone.path)
        git("fetch", "-q", "--prune", "--tags", "--force", "origin", cwd=clone.path)
        git("checkout", "-q", "-f", "-B", branch, f"origin/{base}", cwd=clone.path)
        git("clean", "-q", "-ffdx", "-e", "ThirdParty/", "-e", ".build/", cwd=clone.path)
    edit = swiftpm("edit", CORE_PACKAGE, "--path", str(CORE_WORK))
    if edit.returncode:
        raise RuntimeError(f"swift package edit failed:\n{edit.stdout[-3000:]}")
    SCRATCH.mkdir(parents=True, exist_ok=True)
    return heads()


def open_release() -> str | None:
    """The newest release-X.Y.Z branch newer than every vX.Y.Z tag (this repository's; the core's has the same)."""
    def versions(listing: str, prefix: str) -> list[tuple]:
        found = []
        for line in listing.splitlines():
            ref = line.split("\t")[-1].removesuffix("^{}")
            if m := re.fullmatch(prefix + r"(\d+)\.(\d+)\.(\d+)", ref):
                found.append(tuple(int(n) for n in m.groups()))
        return found
    url = f"https://github.com/{REPO}.git"
    branches = versions(run(["git", "ls-remote", "--heads", url], check=True).stdout, "refs/heads/release-")
    released = versions(run(["git", "ls-remote", "--tags", url], check=True).stdout, "refs/tags/v")
    newer = [v for v in branches if not released or v > max(released)]
    return "release-" + ".".join(map(str, max(newer))) if newer else None


# MARK: checks

class Checks:
    def __init__(self, built: bool, passed: bool, failures: set[str], log: str, linted: bool = False,
                 lint_log: str = ""):
        self.built, self.passed, self.failures, self.log = built, passed, failures, log
        self.linted, self.lint_log = linted, lint_log

    def summary(self) -> str:
        # The tests of several packages (the core's in its clone; here, the core's that run the input method, then the
        # macOS shell's): each prints its own total.
        m = re.findall(r"Test run with (\d+) tests? in \d+ suites? (?:passed|failed)", self.log)
        return f"{sum(map(int, m))} tests" if m else "the tests"


FAILURE = [re.compile(r"^✘ Test (?!run with )(.+?)(?: with \d+ test cases?)? failed after", re.M),
           re.compile(r"^Test Case '-\[(\S+ \S+)\]' failed", re.M)]


def checks(base: str) -> Checks:
    """Builds, lints (its baselines compared with the base branch's, as CI does) and tests what the agents left, in both
    clones, in an environment without the job's GitHub token: their code runs here. With the core edited, this
    repository's lint is its local part (`make lint-local`: the pinned gate refuses an edited core, and checks the pin
    once its PR is open); the core's is all of its `make lint`, and its tests are its Scripts/test.sh (its `make test`
    without the iOS and release builds, which its own gate runs on its PR)."""
    env = tokenless_env()
    build = run(["make", "deps"], cwd=WORK, env=env, timeout=1800)
    if build.returncode == 0:
        build = run(["swift", "build"], cwd=WORK, env=env, timeout=1800)
    if build.returncode:
        return Checks(False, False, set(), build.stdout[-8000:])
    lint = run(["make", "-k", "lint-local", f"LINT_BASE=origin/{base}"], cwd=WORK, env=env, timeout=1800)
    core_lint = run(["make", "-k", "lint", f"LINT_BASE=origin/{base}"], cwd=CORE_WORK, env=env, timeout=1800)
    test = run(["make", "test"], cwd=WORK, env=env, timeout=3600)
    core_test = run(["Scripts/test.sh"], cwd=CORE_WORK, env=env, timeout=3600)
    log = f"{core_test.stdout}\n{test.stdout}"
    failures = {name for pattern in FAILURE for name in pattern.findall(log)}
    return Checks(True, test.returncode == 0 and core_test.returncode == 0, failures, log,
                  lint.returncode == 0 and core_lint.returncode == 0,
                  f"{CORE_NAME}'s make lint:\n{core_lint.stdout}\nmake lint-local:\n{lint.stdout}")


def regressions(baseline: Checks, now: Checks, base: str) -> str | None:
    """What fails now that didn't on the release branch: `make lint`, and the tests (one that fails only once is run
    again)."""
    if not now.built:
        return f"`swift build` fails:\n\n```\n{now.log[-6000:]}\n```"
    lint = None
    if baseline.linted and not now.linted:
        noise = re.compile(r"^\[\d+/\d+\]|^(?:Building|Build complete|Compiling|Fetch|Comput|Creating|Working copy"
                           r"|Planning)")
        lines = "\n".join(line for line in now.lint_log.splitlines() if not noise.match(line))
        lint = f"`make lint` fails (here, its local part, or the core's):\n\n```\n{lines[-4000:]}\n```"
    tests = test_regressions(baseline, now, base)
    return "\n\n".join(problem for problem in (lint, tests) if problem) or None


def retest(names: set[str], env: dict) -> Checks | None:
    """Runs only the tests that failed again (`swift test --filter`, both clones, the builds already there); None
    when the filter found nothing to run (a test whose display name isn't its function's), so the caller runs it all."""
    # An XCTest failure is "Class method"; `--filter` takes "Class/method".
    escaped = [re.escape(re.sub(r"^([\w.]+) (\w+)$", r"\1/\2", name)) for name in sorted(names)]
    filter_ = "|".join(escaped)
    quiet = dict(env, AWS_CONFIG_FILE="/nonexistent/aws-config", AWS_SHARED_CREDENTIALS_FILE="/nonexistent/aws-credentials",
                 ALLINONEIME_REQUIRE_RIME_DATA="1")
    logs, failures, ran = [], set(), 0
    for package in ([], ["--package-path", str(CORE_WORK)]):
        result = run(["swift", "test", *package, "--filter", filter_], cwd=WORK, env=quiet, timeout=1800)
        logs.append(result.stdout)
        found = {name for pattern in FAILURE for name in pattern.findall(result.stdout)}
        failures |= found
        ran += sum(int(n) for n in re.findall(r"Test run with (\d+) tests?", result.stdout))
        # A run that failed without naming a test (a crash, a timeout, a build error) says nothing: run it all.
        if result.returncode and not found:
            return None
    # Fewer tests ran than were asked for: some can't be found by this filter (a display name): run it all.
    return Checks(True, not failures, failures, "\n".join(logs)) if ran >= len(names) else None


def test_regressions(baseline: Checks, now: Checks, base: str) -> str | None:
    if now.passed or (now.failures and not now.failures - baseline.failures):
        return None
    # Only the tests that failed are run again (the whole suite only when they can't be found alone).
    suspects = now.failures - baseline.failures
    again = retest(suspects, tokenless_env()) if suspects else None
    if again is None:
        again = checks(base)
    new = (again.failures - baseline.failures) & ((now.failures - baseline.failures) or again.failures)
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
ENV = ("HOME", "USER", "LOGNAME", "PATH", "SHELL", "TMPDIR", "LANG", "LC_ALL", "TERM", "DEVELOPER_DIR")


def agent(role: str, schema: str, read_only: bool = False, **values) -> dict:
    prompt = string.Template((HERE / f"{role}.md").read_text()).safe_substitute(values, scratch=SCRATCH)
    denied = ["Bash(git push:*)", "Bash(gh:*)"] + (["Edit", "Write", "NotebookEdit"] if read_only else [])
    args = ["claude", "-p", "--permission-mode", "bypassPermissions",
            "--append-system-prompt", (HERE / "rules.md").read_text(),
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


# MARK: the run

def keep_tests(message: str, start: dict[str, str]) -> tuple[dict[str, list[str]], dict[str, str | None]]:
    """The test author's or reproducer's work in each clone: only its tests kept, committed. Its files and commits."""
    files, commits = {}, {}
    for clone in CLONES:
        files[clone.key] = tests_only(start[clone.key], clone.path)
        commits[clone.key] = commit(message, start[clone.key], clone.path)
    return files, commits


def listing(protected: dict[str, list[str]]) -> str:
    return "\n".join(f"- {where(clone, p)}" for clone in CLONES for p in protected.get(clone.key, [])) or "(none)"


def main(number: int) -> int:
    issue = gh("api", f"repos/{REPO}/issues/{number}")
    if issue["state"] != "open" or "pull_request" in issue:
        log("not an open issue")
        return 0
    base = branch = None
    try:
        kind = approval(issue)
        base = os.environ.get("AGENT_BASE") or open_release()
        if base is None:
            raise Queued("There's no open release branch (a release-X.Y.Z without its vX.Y.Z tag) to build on.")
        if not re.fullmatch(r"\w[\w.-]*(?:/[\w.-]+)*", base):
            raise Stuck(f"There's no branch `{base}` to build on.")
        for clone in CLONES:  # the same name in both: the core's branches and versions are this repository's
            if run(["git", "ls-remote", "--exit-code", "--heads", clone.url, base]).returncode:
                raise Stuck(f"There's no branch `{base}` to build on in {clone.repo}.")
        version = base.removeprefix("release-")
        # 0.6.5/issue-N beside release-0.6.5; another base can't have branches under its own name.
        branch = f"{version}/issue-{number}" if base.startswith("release-") else f"{base}-issue-{number}"
        labels(number, add=[WORKING], remove=[QUEUED, STUCK, DONE, MERGING])
        log(f"#{number} ({kind}) on {branch} off {base}")
        base_sha = prepare(base, branch)
        values = dict(number=number, title=issue["title"], issue=issue_text(issue), base=base, branch=branch,
                      base_sha=base_sha["mac"], core_base_sha=base_sha["core"], core_dir=CORE_WORK, version=version,
                      protected="(none yet)", reproduction="")
        baseline = checks(base)
        if not baseline.built or (not baseline.passed and not baseline.failures):
            raise Stuck(f"`{base}` itself doesn't build or test here.", f"```\n{baseline.log[-4000:]}\n```")
        log(f"baseline: {baseline.summary()}, {len(baseline.failures)} failing")

        protected, protected_at, test_notes = {}, {}, ""
        if kind == "fix":
            start = heads()
            tests = agent("reproduce", "tests", **values)
            protected, protected_at = keep_tests(tests["commit_message"], start)
            test_notes = tests["summary"]
            if not tests.get("reproduced", True):
                test_notes += "\n\nNo test could reproduce it: " + tests.get("notes", "")
            values.update(protected=listing(protected), reproduction=test_notes)

        feedback, tests_written = "", kind == "fix"
        for round in range(1, ROUNDS + 1):
            start = heads()
            work = agent("implement" if kind == "build" else "fix", "work",
                         feedback=f"\n## What the last round got wrong\n\n{feedback}\n" if feedback else "", **values)
            if work["status"] == "blocked":
                raise Stuck("The agent needs an answer before it can go on.", work.get("question") or work["summary"])
            notes = []
            for clone in CLONES:
                notes += guard(clone, protected.get(clone.key, []), protected_at.get(clone.key), base_sha[clone.key],
                               start[clone.key])
                commit(work["commit_message"], start[clone.key], clone.path)

            if not tests_written:
                start = heads()
                tests = agent("acceptance", "tests", implementation=work["summary"], **values)
                protected, protected_at = keep_tests(tests["commit_message"], start)
                test_notes, tests_written = tests["summary"], True
                values["protected"] = listing(protected)

            problem = regressions(baseline, checks(base), base)
            if problem is None:
                verdict = agent("verify", "verdict", read_only=True, implementation=work["summary"],
                                acceptance=test_notes or "(none)", put_back="\n".join(notes) or "(nothing)", **values)
                for clone in CLONES:
                    git("reset", "-q", "--hard", "HEAD", cwd=clone.path)
                    git("clean", "-q", "-fd", cwd=clone.path)
                if verdict["verdict"] == "pass":
                    break
                problem = verdict["summary"] + "\n\n" + "\n".join(f"- {p}" for p in verdict["problems"])
            if notes:
                problem += "\n\nPut back, because you may not change them:\n" + "\n".join(f"- {n}" for n in notes)
            log(f"round {round} failed: {problem[:1000]}")
            if round == ROUNDS:
                raise Stuck(f"Still not right after {ROUNDS} rounds.", problem)
            feedback = problem

        merge(number, issue["title"], base, branch, base_sha, baseline, work, test_notes, verdict)
        return 0
    except Queued as reason:
        log(f"queued: {reason}")
        labels(number, add=[QUEUED], remove=[WORKING])
        if QUEUED not in {label["name"] for label in issue["labels"]}:
            comment(number, f"Queued: {reason} It starts again on its own. ([run]({RUN_URL}))")
        return 0
    except Stuck as stuck:
        log(f"stuck: {stuck.reason}\n{stuck.details}")
        give_up(number, issue["title"], base, branch, stuck.reason, stuck.details)
        return 1
    except Exception:
        details = f"```\n{traceback.format_exc()[-3000:]}\n```"
        log(details)
        give_up(number, issue["title"], base, branch, "The pipeline itself failed.", details)
        return 1


def give_up(number: int, title: str, base: str | None, branch: str | None, reason: str, details: str) -> None:
    """Leaves the work so far in a draft PR in each repository it changed, says why on the issue, labels it
    agent:stuck."""
    links = []
    try:
        for clone in CLONES:
            if branch and git("rev-parse", "--abbrev-ref", "HEAD", check=False, cwd=clone.path) == branch and \
                    git("rev-list", "--count", f"origin/{base}..HEAD", check=False, cwd=clone.path) not in ("", "0"):
                push(f"HEAD:refs/heads/{branch}", force=True, cwd=clone.path)
                pr = ensure_pr(clone.repo, branch, base, title, f"Work on {REPO}#{number} by the agent pipeline, "
                               f"stopped: {reason}\n\n{details}\n\n[Run]({RUN_URL})", draft=True)
                links.append(f"{clone.repo}#{pr['number']}" if pr else
                             f"[`{branch}` in {clone.repo}](https://github.com/{clone.repo}/compare/{base}...{branch})")
    except Exception as error:
        log(f"couldn't push the work so far: {error}")
    link = f" The work so far is in {' and '.join(links)}." if links else ""
    comment(number, f"**Stopped:** {reason}{link}\n\n{details}\n\nAnswer here and add the label again to start over "
                    f"(maintainers' comments are read). ([run]({RUN_URL}))")
    labels(number, add=[STUCK], remove=[WORKING])


def route(core_changed: bool, mac_changed: bool) -> str:
    """Which PRs the work goes into: "mac" (one here), "core" (one in the core's repository, and the pin PR here that
    the gate needs to run the app's tests on it), "both" (the core's, then the one here that pins it: AGENTS.md rule
    16), or "none" (nothing changed)."""
    return {(True, True): "both", (True, False): "core", (False, True): "mac"}.get((core_changed, mac_changed), "none")


def set_core_revision(manifest: str, sha: str) -> str:
    """Package.swift with its `let coreRevision = "<commit>"` set to `sha`, a full commit."""
    if not re.fullmatch(r"[0-9a-f]{40}", sha):
        raise ValueError(f"not a full commit: {sha!r}")
    new, count = re.subn(r'^(let coreRevision = ")[0-9a-f]{40}(")', rf"\g<1>{sha}\g<2>", manifest, flags=re.M)
    if count != 1:
        raise RuntimeError(f"Package.swift has {count} `let coreRevision = \"<commit>\"` lines, not one")
    return new


def resolved_pin(text: str) -> str | None:
    """The core's commit a Package.resolved pins."""
    pins = json.loads(text).get("pins", [])
    return next(((pin.get("state") or {}).get("revision") for pin in pins if pin.get("identity") == CORE_PACKAGE), None)


def pin_core(cwd: Path, sha: str) -> None:
    """Pins the core at commit `sha` in the checkout at `cwd` (not edited): Package.swift, then `swift package resolve`
    for Package.resolved, then the pair checked (Scripts/check-core-pin.sh --offline). Left uncommitted."""
    manifest = cwd / "Package.swift"
    manifest.write_text(set_core_revision(manifest.read_text(), sha))
    resolved = run(["swift", "package", "resolve"], cwd=cwd, env=tokenless_env(), timeout=1800)
    if resolved.returncode:
        raise RuntimeError(f"swift package resolve failed:\n{resolved.stdout[-3000:]}")
    run(["Scripts/check-core-pin.sh", "--offline"], cwd=cwd, check=True)


def open_pr(clone: Clone, branch: str, base: str, title: str, body: str, draft: bool = False) -> dict:
    pr = ensure_pr(clone.repo, branch, base, title, body, draft)
    if pr is None:
        raise Stuck(f"Actions may not create pull requests in {clone.repo}, and a change merges only through one, once "
                    f"its required checks pass. Give the workflow the GitHub App's token (AGENT_APP_ID, "
                    f"AGENT_APP_PRIVATE_KEY), then add the label again.")
    return pr


def merge(number: int, title: str, base: str, branch: str, base_sha: dict[str, str], baseline: Checks, work: dict,
          test_notes: str, verdict: dict) -> None:
    """Puts the verified work in ready PRs, routed by what changed (`route`): the core's first, then the one here, which
    pins the core's PR's head (a draft until that merges). It never merges here: the change goes in through the same
    gates as everyone's, by `finish`, once they pass. A PR made with the App's token starts its checks by itself
    (`finish` starts them if not)."""
    moved = False
    for clone in CLONES:
        git("fetch", "-q", "origin", base, cwd=clone.path)
        if git("rev-parse", f"origin/{base}", cwd=clone.path) != base_sha[clone.key]:
            log(f"{clone.repo}'s {base} moved: merging it in")
            if run([*GIT, "merge", "--no-ff", "-q", "-m", f"Merge branch '{base}' into {branch}", f"origin/{base}"],
                   cwd=clone.path, env=commit_env()).returncode:
                git("merge", "--abort", check=False, cwd=clone.path)
                raise Stuck(f"`{base}` of {clone.repo} changed while this ran, and merging it in conflicts.")
            moved = True
    if moved:
        problem = regressions(baseline, checks(base), base)
        if problem:
            raise Stuck(f"After merging the newer `{base}` in, the checks fail.", problem)

    end_edit()
    changed = {c.key: bool(git("diff", "--name-only", f"origin/{base}", "HEAD", cwd=c.path)) for c in CLONES}
    kind = route(changed["core"], changed["mac"])
    log(f"routed: {kind}")
    if kind == "none":
        raise Stuck("The verifier passed it, but nothing changed in either repository.")
    report = (f"**Change** (implementer): {work['summary']}\n\n"
              f"**Tests** (a separate agent): {test_notes or '(none)'}\n\n**Verifier:** pass. {verdict['summary']}\n\n"
              f"Checked on the Mac mini, with the core's clone edited in: `swift build`, `make lint-local` and "
              f"`make test` in {REPO}, `make lint` and `Scripts/test.sh` in {CORE_REPO}. It merges once its required "
              f"checks pass.")
    footer = "\n\n🤖 Generated with [Claude Code](https://claude.com/claude-code)"
    core_pr = None
    if kind != "mac":
        push(f"HEAD:refs/heads/{branch}", force=True, cwd=CORE_WORK)
        def core_body(sibling: str) -> str:
            return f"For {REPO}#{number}, built by the agent pipeline ([run]({RUN_URL})).{sibling}\n\n{report}{footer}"
        core_pr = open_pr(CORE, branch, base, title, core_body(""))
        head = git("rev-parse", "HEAD", cwd=CORE_WORK)
        pin_core(WORK, head)
        commit(f"Core: the pin moves to {CORE_REPO}#{core_pr['number']}'s head ({head[:7]}), until it merges",
               git("rev-parse", "HEAD"))
    push(f"HEAD:refs/heads/{branch}", force=True)
    pairing = "" if core_pr is None else (
        f"\n\n**The core's change** is {CORE_REPO}#{core_pr['number']}. This PR pins its head, so its checks run the "
        f"app on it; `make lint`'s core-pin fails here until it merges (AGENTS.md rule 16). The pipeline merges it "
        f"first (with a merge commit), then moves the pin here to its merge commit and marks this PR ready.")
    mac_pr = open_pr(MAC, branch, base, title, f"Closes #{number}. Built by the agent pipeline ([run]({RUN_URL}))."
                     f"{pairing}\n\n{report}{footer}", draft=core_pr is not None)
    if core_pr is not None:
        open_pr(CORE, branch, base, title, core_body(
            f" The PR that pins it in the app: {REPO}#{mac_pr['number']}, which merges after this one."))
    # No GitHub auto-merge: it would merge on whatever the branch protection requires, which may not be both gates;
    # `finish` merges only once both passed (gate_state).
    order = f"#{mac_pr['number']}" if core_pr is None else \
        f"{CORE_REPO}#{core_pr['number']} (the core's change), then #{mac_pr['number']} (its pin here)"
    comment(number, f"Ready in {order}. It merges into `{base}` after its required checks pass (the quality gate and "
                    f"the independent review; `--finish` looks every hour), and this issue closes then.\n\n"
                    f"**Change:** {work['summary']}\n\n**Tests** (a separate agent): {test_notes or '(none)'}\n\n"
                    f"**Verifier:** pass. {verdict['summary']}")
    labels(number, add=[MERGING], remove=[WORKING])
    log(f"{order} waiting for the required checks")


def start_checks(repo: str, pr: int, branch: str, base: str, sha: str) -> dict[str, str]:
    """Starts each of the gate's workflows (both repositories have the same two, with the same inputs) that hasn't run
    on the PR's head: a fallback, since a PR made or a branch pushed with the App's token starts them by itself (one
    made with Actions' own token started none). Returns each workflow's latest run's status on it ("started" if just
    now, "unsuccessful" if it ended without success)."""
    status = {}
    for workflow in GATE_WORKFLOWS:
        runs = gh("api", f"repos/{repo}/actions/workflows/{workflow}/runs?head_sha={sha}&per_page=1") or {}
        if runs.get("workflow_runs"):
            run = runs["workflow_runs"][0]
            # A run that ended without success (cancelled, or failed before it reported) is "unsuccessful": an older
            # passing status from it on this head mustn't count.
            done_ok = run["status"] != "completed" or run.get("conclusion") == "success"
            status[workflow] = run["status"] if done_ok else "unsuccessful"
            continue
        inputs = {"base": base} if workflow == "quality.yml" else {"pr": str(pr)}
        gh("api", "-X", "POST", f"repos/{repo}/actions/workflows/{workflow}/dispatches", "--input", "-",
           input=json.dumps({"ref": branch, "inputs": inputs}))
        status[workflow] = "started"
        log(f"started {workflow} on {repo}'s {branch}")
    return status


# MARK: merging what passed

PULL = """query($owner: String!, $name: String!, $number: Int!) {
  repository(owner: $owner, name: $name) { pullRequest(number: $number) {
    id number title body state merged isDraft mergeStateStatus headRefName headRefOid baseRefName mergeCommit { oid }
    commits(last: 1) { nodes { commit { statusCheckRollup { contexts(first: 100) { nodes {
      __typename
      ... on CheckRun { name status conclusion startedAt isRequired(pullRequestNumber: $number) }
      ... on StatusContext { context state isRequired(pullRequestNumber: $number) } } } } } } } } } }"""
WORKFLOW_OF = {GATE: "quality.yml", REVIEW: "review.yml"}


def agent_pr(number: int) -> dict | None:
    """The pipeline's PR here for the issue (from its branch X.Y.Z/issue-N, or BASE-issue-N), with its checks."""
    # Every page: a PR waiting for its checks may have dropped out of the most recently updated hundred.
    pages = gh("api", "--paginate", "--slurp", f"repos/{REPO}/pulls?state=all&sort=updated&direction=desc&per_page=100")
    for pr in (pr for page in pages or [] for pr in page):
        own = (pr["head"].get("repo") or {}).get("full_name") == REPO
        if own and re.search(rf"(?:/|-)issue-{number}$", pr["head"]["ref"]):
            return pull(REPO, pr["number"])
    return None


def pull(repo: str, number: int) -> dict:
    """A PR with its checks, and `repo` beside them."""
    owner, name = repo.split("/")
    found = gh("api", "graphql", "-f", f"query={PULL}", "-f", f"owner={owner}", "-f", f"name={name}",
               "-F", f"number={number}")["data"]["repository"]["pullRequest"]
    return dict(found, repo=repo)


def paired_core(body: str) -> int | None:
    """The core's PR that a PR here pins, as `merge` names it in its body ("**The core's change** is <repo>#N"); None
    for a change of this repository alone."""
    m = re.search(rf"\*\*The core's change\*\* is {re.escape(CORE_REPO)}#(\d+)", body or "")
    return int(m.group(1)) if m else None


def gate_state(pr: dict, runs: dict[str, str]) -> tuple[list[str], list[str]]:
    """The required checks on the PR's head that failed, and those still to pass: the gate's two, and every other the
    branch protection requires. A check run again counts as its latest run."""
    commit = (pr["commits"]["nodes"] or [{}])[0].get("commit") or {}
    latest: dict[str, tuple[str, str]] = {}
    for check in ((commit.get("statusCheckRollup") or {}).get("contexts") or {}).get("nodes") or []:
        if check["__typename"] == "CheckRun":
            name, when = check["name"], check.get("startedAt") or "~"  # not started yet: the newest
            state = "pending" if check["status"] != "COMPLETED" else \
                "pass" if check["conclusion"] in ("SUCCESS", "NEUTRAL", "SKIPPED") else "fail"
        else:
            name, when = check["context"], ""
            state = {"SUCCESS": "pass", "PENDING": "pending", "EXPECTED": "pending"}.get(check["state"], "fail")
        if (check["isRequired"] or name in WORKFLOW_OF) and when >= latest.get(name, ("", ""))[0]:
            latest[name] = (when, state)
    failed = [name for name, (_, state) in latest.items() if state == "fail"]
    waiting = [name for name, (_, state) in latest.items() if state == "pending"]
    for name, workflow in WORKFLOW_OF.items():
        # Its workflow's latest run ended without success: failed, whatever an older status says.
        if runs.get(workflow) == "unsuccessful":
            waiting = [n for n in waiting if n != name]
            if name not in failed:
                failed.append(name)
            continue
        # A run of its workflow still queued or running (a rerun) answers anew: wait for it, whatever the old status says.
        if runs.get(workflow) not in (None, "completed"):
            failed = [n for n in failed if n != name]
            if name not in waiting:
                waiting.append(name)
            continue
        if name not in latest:  # not reported: fine while its workflow runs, a failure once it ended without it
            (failed if runs.get(workflow) == "completed" else waiting).append(name)
    return failed, waiting


def next_step(core: dict | None, mac: dict | None, pinned: str | None, gate) -> tuple:
    """What `finish` does next for an issue, from its PRs as they are now (`agent_pr`'s; `core` None when the core
    didn't change): the 2a order of SPEC/AGENTS.md rule 16, the core's PR merged first (with a merge commit), then the
    pin here moved to its merge commit, then the PR here. Each step is decided from what is there, so running it again
    after any step is safe. `pinned`: the core's commit the PR here pins (read only once the core's PR merged);
    `gate(pr)` gives a PR's required checks (failed, waiting), and is asked only of the PR that can merge next.
      ("done",) | ("gone", why) | ("failed", pr, names) | ("wait", pr, names) | ("update", pr) | ("merge", pr)
      | ("repin", commit) | ("ready", pr)"""
    if mac is not None and mac["merged"]:
        return ("done",)
    if mac is None or mac["state"] != "OPEN":
        return ("gone", "its PR is gone" if mac is None else f"#{mac['number']} was closed")
    if core is not None:
        if not core["merged"]:
            if core["state"] != "OPEN":
                return ("gone", f"{core['repo']}#{core['number']} (the core's change) was closed")
            return checked(core, gate)
        merged_at = (core.get("mergeCommit") or {}).get("oid")
        if not merged_at:
            return ("wait", core, ["its merge commit"])
        if pinned != merged_at:
            return ("repin", merged_at)
        if mac["isDraft"]:
            return ("ready", mac)
    return checked(mac, gate)


def checked(pr: dict, gate) -> tuple:
    failed, waiting = gate(pr)
    if failed:
        return ("failed", pr, failed)
    if waiting:
        return ("wait", pr, waiting)
    if pr["mergeStateStatus"] == "BEHIND":  # the branch protection wants the base merged in: then checked again
        return ("update", pr)
    return ("merge", pr)


def pr_gate(pr: dict) -> tuple[list[str], list[str]]:
    runs = start_checks(pr["repo"], pr["number"], pr["headRefName"], pr["baseRefName"], pr["headRefOid"])
    failed, waiting = gate_state(pr, runs)
    if not failed and not waiting and "started" in runs.values():
        waiting = ["its checks, just started"]
    return failed, waiting


def mac_pin(pr: dict) -> str | None:
    """The core's commit that the head of the PR here pins (its Package.resolved)."""
    content = gh("api", f"repos/{REPO}/contents/Package.resolved?ref={pr['headRefOid']}")
    return resolved_pin(base64.b64decode(content["content"]).decode())


def ref(pr: dict) -> str:
    return f"#{pr['number']}" if pr["repo"] == REPO else f"{pr['repo']}#{pr['number']}"


def repin(pr: dict, sha: str, core: dict) -> None:
    """Moves the pin of the PR here to the core's PR's merge commit (a commit pushed to its branch, which starts its
    checks again), then marks it ready (the review runs on ready PRs). Not when its branch moved since it was read."""
    folder = SCRATCH / f"repin-{pr['number']}"
    shutil.rmtree(folder, ignore_errors=True)
    SCRATCH.mkdir(parents=True, exist_ok=True)
    try:
        run(["git", "clone", "-q", "--depth", "1", "--branch", pr["headRefName"], MAC.url, str(folder)], check=True)
        if git("rev-parse", "HEAD", cwd=folder) != pr["headRefOid"]:
            log(f"{ref(pr)} moved since it was read: the pin moves next time")
            return
        set_author(folder)
        pin_core(folder, sha)
        commit(f"Core: the pin moves to {core['repo']}#{core['number']}'s merge commit ({sha[:7]})", pr["headRefOid"],
               folder)
        push(f"HEAD:refs/heads/{pr['headRefName']}", cwd=folder)
    finally:
        shutil.rmtree(folder, ignore_errors=True)
    log(f"{ref(pr)} pins {sha[:7]} now")
    if pr["isDraft"]:
        mark_ready(pr["id"])


def merge_pr(number: int, names: set[str], pr: dict) -> bool:
    """Merges a PR whose checks passed (a merge commit, in both repositories). False, said once on the issue, if GitHub
    refused."""
    owner, _ = pr["repo"].split("/")
    title = f"Merge pull request #{pr['number']} from {owner}/{pr['headRefName']}"
    result = gh_run("api", "-X", "PUT", f"repos/{pr['repo']}/pulls/{pr['number']}/merge", "--input", "-",
                    input=json.dumps({"merge_method": "merge", "sha": pr["headRefOid"], "commit_message": pr["title"],
                                      "commit_title": title}))
    if result.returncode:
        if STUCK not in names:
            comment(number, f"**Not merged yet:** GitHub refused to merge {ref(pr)}:\n\n```\n"
                            f"{(result.stdout + result.stderr).strip()[-1500:]}\n```\n\n([run]({RUN_URL}))")
            labels(number, add=[STUCK])
        return False
    log(f"#{number}: {ref(pr)} merged into {pr['baseRefName']}")
    return True


def finish(number: int) -> None:
    """Takes an agent:merging issue's PRs as far as they can go now (`next_step`, one step after another while each
    succeeds): merges the core's PR once its required checks pass, moves the pin here to it, merges the PR here once its
    checks pass, then closes the issue; says so on the issue once when a check fails (the PR still merges if it's run
    again and passes) or a PR was closed."""
    issue = gh("api", f"repos/{REPO}/issues/{number}")
    names = {label["name"] for label in issue["labels"]}
    if issue["state"] != "open" or MERGING not in names:
        return
    for _ in range(3):  # at most: the core's PR merged, the pin moved
        mac = agent_pr(number)
        paired = paired_core(mac["body"]) if mac else None
        core = pull(CORE_REPO, paired) if paired else None
        pinned = mac_pin(mac) if core and core["merged"] and mac and mac["state"] == "OPEN" else None
        step = next_step(core, mac, pinned, pr_gate)
        what = step[0]
        if what == "merge":
            if merge_pr(number, names, step[1]):
                continue
        elif what == "done":
            done(number, mac, core)
        elif what == "gone":
            comment(number, f"**Not merged:** {step[1]}. Add the label again to start over. ([run]({RUN_URL}))")
            labels(number, add=[STUCK], remove=[MERGING])
        elif what == "failed":
            if STUCK not in names:
                comment(number, f"**Not merged yet:** {ref(step[1])}'s required checks failed: {', '.join(step[2])}. "
                                f"Fix it on the PR's branch, or run a check that failed for another reason again: the "
                                f"PR merges once they pass. ([run]({RUN_URL}))")
                labels(number, add=[STUCK])
        elif what == "wait":
            log(f"#{number}: {ref(step[1])} is waiting for {', '.join(step[2])}")
        elif what == "update":
            gh("api", "-X", "PUT", f"repos/{step[1]['repo']}/pulls/{step[1]['number']}/update-branch", "-f",
               f"expected_head_sha={step[1]['headRefOid']}")
            log(f"#{number}: brought {ref(step[1])} up to date with {step[1]['baseRefName']}")
        elif what == "repin":
            repin(mac, step[1], core)
        elif what == "ready":
            mark_ready(step[1]["id"])
            log(f"#{number}: {ref(step[1])} is ready for review")
        return


def done(number: int, mac: dict, core: dict | None) -> None:
    for pr in (mac, core):
        if pr is not None:
            gh_run("api", "-X", "DELETE", f"repos/{pr['repo']}/git/refs/heads/{pr['headRefName']}")  # gone is fine
    base = mac["baseRefName"]
    also = f" (the core's change: {ref(core)})" if core else ""
    comment(number, f"Merged into `{base}` in #{mac['number']}{also}; it ships with {base.removeprefix('release-')}.")
    labels(number, add=[DONE], remove=[MERGING, STUCK, WORKING, BUILD, FIX])
    gh("api", "-X", "PATCH", f"repos/{REPO}/issues/{number}", "-f", "state=closed", "-f", "state_reason=completed")
    log(f"#{number}: done")


def finish_all(numbers: list[str]) -> int:
    """`finish` for the issues given, or every open agent:merging one. Exit status 1 if any failed."""
    if not numbers:
        found = gh("api", f"repos/{REPO}/issues?labels={MERGING}&state=open&per_page=100") or []
        numbers = [str(issue["number"]) for issue in found if "pull_request" not in issue]
    status = 0
    for number in numbers:
        try:
            finish(int(number))
        except Exception:
            log(f"#{number}: {traceback.format_exc()[-3000:]}")
            status = 1
    return status


if __name__ == "__main__":
    if os.environ.get("AGENT_APP_KEY_STDIN") == "1":  # the App's key, to renew the token (`github_token`)
        APP_KEY = sys.stdin.read().strip()
    if sys.argv[1] == "--finish":
        sys.exit(finish_all(sys.argv[2:]))
    sys.exit(main(int(sys.argv[1])))
