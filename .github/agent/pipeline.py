#!/usr/bin/env python3
# Works on one GitHub issue end to end, unattended, in three jobs of .github/workflows/agent.yml:
#
#   python3 .github/agent/pipeline.py read ISSUE FILE            the Mac mini, before any agent: the issue, as approved
#   python3 .github/agent/pipeline.py build ISSUE OUT [FILE]     the Mac mini: the agents; their work as git bundles in OUT
#   python3 .github/agent/pipeline.py report ISSUE OUT           GitHub's machine: says on the issue what the build said
#   python3 .github/agent/pipeline.py publish ISSUE OUT          GitHub's machine: checks the bundles, pushes, opens the PRs
#   python3 .github/agent/pipeline.py --finish [ISSUE]           GitHub's machine, hourly (agent-queue.yml): merges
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
# where it passed. The test author's files and the acceptance tests are put back if anyone else touches them, and
# nothing the pipeline owns changes (`owned_by_pipeline`: .github/, Scripts/, the Makefile and Package.swift, in either
# clone, and here Package.resolved: the pin is the pipeline's).
# A failed check or a "fail" from the verifier goes back to the implementer, twice at most. Out of usage (the Max plan's
# limit), or no open release branch: agent:queued, and agent.yml's schedule starts it again later. Otherwise stuck:
# agent:stuck with a comment saying why, and the work so far in draft PRs.
#
# What each job holds (SPEC 2d-bis). The agents run as the user of the Mac mini's agents' runner (a label of its own:
# no gate, review or other job runs there), so they can read whatever that user holds. So `build` holds no token while
# they run: `read` (an earlier step, with the job's read-only token) reads the issue and checks who approved it before
# any agent starts, and `build` writes nothing to GitHub: what it would say on the issue (comments, its labels) goes
# into OUT as notes.json, which `report` (GitHub's machine) says, only as comments and the build's own labels. Its
# work leaves the Mac mini as data: per repository it changed, a git bundle of the one branch on top of a base commit,
# and result.json. `publish` runs this script from the workflow's own checkout, never anything from the bundles, with
# the GitHub App's token (contents and pull requests; the key is an environment's secret, read only by publish and
# finish on the default branch). It checks the approval again, then each bundle (`verify_bundle`; git there reads no
# configuration but the clone's, fscks what it fetches, writes no file out: UBUNTU_GIT, `pin_commit`), then pushes
# (`claim`: a new branch, or the head of the App's own open PR for that base, never anything else) and opens the PRs,
# routed by what changed (`route`): this repository alone, one PR here; the core, a Core PR (a draft) and a PR here (a
# draft) that pins its head (a computed edit, `pinned`), then the Core PR is marked ready. Ready (not a draft) only
# when the workflow says the build job succeeded (AGENT_BUILD_RESULT) and result.json says so. The issue gets
# agent:merging. Then `--finish` (`next_step`, one step at a time, each decided from what is there) checks the
# approval again and that the PRs are the App's, for this issue's branch and its release (`not_ours`), merges the
# Core PR once its gate is green and the PR here ran the app's tests on it (`mac-test`), moves the pin here to the Core
# PR's merge commit, marks it ready, and merges it on green and a CLEAN merge state; the issue closes. Only the gate
# workflows' own checks count, each from its own workflow (`gate_checks`), and only those the ruleset requires
# (required-checks.json, which Scripts/protect-branches.sh declares).
#
# The agents run on the Max plan through this Mac's Claude Code sign-in, never an API key. They don't commit or push:
# this script commits their work (author from AGENT_GIT_AUTHOR, dated when it commits).

from __future__ import annotations

import base64
import datetime as dt
import hashlib
import json
import os
import re
import shutil
import signal
import string
import subprocess
import sys
import traceback
import unicodedata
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
# What the build may say on the issue (notes.json, said by `report`): its comments, and only these labels.
NOTE_ADDS, NOTE_REMOVES = {WORKING, QUEUED, STUCK}, {WORKING, QUEUED, STUCK, DONE, MERGING}
# What a PR has to pass before it merges: the checks its repository's ruleset requires, from the one list that
# Scripts/protect-branches.sh declares them from (required-checks.json, by repository name). A required commit status
# that a gate job sets counts as that job went (STATUS_JOB): the independent review's "review".
REQUIRED = {name: [check["context"] for check in checks] for name, checks in
            json.loads((HERE / "required-checks.json").read_text()).items() if isinstance(checks, list)}
REVIEW = "review"
STATUS_JOB = {REVIEW: "Independent review"}
MAC_TEST = "Quality gate: mac-test"
# Whose checks count (`gate_checks`): check runs of GitHub Actions (its App's id), each from its own workflow of the
# PR's own repository (`workflow_of`: "Quality gate" and its "Quality gate: ..." jobs from quality.yml, "Independent
# review" from review.yml), and commit statuses that the GitHub Actions bot set. Any App, or anyone who can push, can
# make a check of any name; only these say what the gate said.
ACTIONS_APP, ACTIONS_BOT = 15368, "github-actions"
JOB_WORKFLOW = {"Quality gate": "quality.yml", "Independent review": "review.yml"}
# Names the pipeline makes and reads back: a full commit id, a release branch, an issue's branch.
SHA = re.compile(r"[0-9a-f]{40}")
RELEASE = re.compile(r"release-(\d+\.\d+\.\d+)")
# Git on GitHub's machine (publish, --finish): no configuration but the clone's own, no LFS filter (SPEC 2d-bis).
UBUNTU_GIT = dict(GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL="/dev/null", GIT_LFS_SKIP_SMUDGE="1")
# The App that publishes and merges (its slug, from the workflow): a PR it opened is the pipeline's.
APP = (os.environ.get("AGENT_APP_SLUG") or "").removesuffix("[bot]")
ROUNDS = 3  # the first try, then two more after a failed check or verdict
MINUTES = {"implement": 120, "fix": 90, "acceptance": 60, "reproduce": 60, "verify": 60}
# Where the test author and the reproducer write, in each clone: its tests.
TESTS = ("Tests/",)
# The acceptance tests, the test authors' alone (AGENTS.md rule 11: Tests/*/Acceptance/, in each repository): whatever
# an implementer or fixer changes there is put back. Matched as `folded` paths.
ACCEPTANCE = re.compile(r"tests/[^/]+/acceptance/")
# What only a person (or, for the pin, the pipeline) changes, in either clone (`folded` paths): what runs the gate and
# the pipeline, and the package's manifest with its dependency on the core.
OWNED_DIRS, OWNED_FILES = (".github/", "scripts/"), ("makefile", "package.swift")


class Clone:
    """One of the two repositories and its checkout: `key` names it ("mac" or "core")."""

    def __init__(self, key: str, repo: str, path: Path):
        self.key, self.repo, self.path = key, repo, path

    @property
    def url(self) -> str:
        return f"https://github.com/{self.repo}.git"


MAC, CORE = Clone("mac", REPO, WORK), Clone("core", CORE_REPO, CORE_WORK)
CLONES = (MAC, CORE)


def folded(path: str) -> str:
    """A path as a case-insensitive file system (the Mac's) and Unicode normalisation see it: two spellings of one
    folder compare equal."""
    return unicodedata.normalize("NFKC", path).casefold()


def owned_by_pipeline(clone: Clone, path: str) -> bool:
    """What no agent changes in that clone: .github/, Scripts/, the Makefile and Package.swift (both), and here
    Package.resolved, which SwiftPM rewrites while the core is edited (it drops the core's pin) and only the pipeline
    sets (`pinned`)."""
    path = folded(path)
    return path.startswith(OWNED_DIRS) or path in OWNED_FILES or (clone is MAC and path == "package.resolved")


def is_acceptance(path: str) -> bool:
    return ACCEPTANCE.match(folded(path)) is not None


def branch_for(base: str, number: int) -> str:
    """0.6.5/issue-N beside release-0.6.5: the only branch the pipeline pushes for an issue."""
    m = RELEASE.fullmatch(base or "")
    if not m:
        raise ValueError(f"not a release branch: {base!r}")
    return f"{m.group(1)}/issue-{int(number)}"


def base_of(branch: str, number: int) -> str | None:
    """The release branch that an issue's branch (`branch_for`) was made for; None for any other name."""
    m = re.fullmatch(rf"(\d+\.\d+\.\d+)/issue-{int(number)}", branch or "")
    return f"release-{m.group(1)}" if m else None


class Queued(Exception):
    """Try again later: no open release branch, or the plan's usage is used up."""


class Stuck(Exception):
    """A person has to look: the reason, then details for the issue comment."""

    def __init__(self, reason: str, details: str = ""):
        super().__init__(reason)
        self.reason, self.details = reason, details


def log(message: str) -> None:
    print(f"[{dt.datetime.now():%H:%M:%S}] {scrub(message)}", flush=True)


TOKENS = ("GH_TOKEN", "GITHUB_TOKEN", "AGENT_APP_TOKEN")


def scrub(text: str) -> str:
    """Text that goes to GitHub or the log, without the job's tokens in any form."""
    for token in {os.environ.get(name, "") for name in TOKENS} - {""}:
        text = text.replace(token, "***").replace(basic_auth(token), "***")
    return re.sub(r"(?i)(authorization:\s*\w+\s+)\S+", r"\1***", text)


def basic_auth(token: str) -> str:
    return base64.b64encode(f"x-access-token:{token}".encode()).decode()


# The runner's files that change later steps of the job (their outputs, environment, PATH): no command but this script
# writes them.
STEP_FILES = ("GITHUB_OUTPUT", "GITHUB_ENV", "GITHUB_PATH", "GITHUB_STATE", "GITHUB_STEP_SUMMARY")


def tokenless_env() -> dict:
    """The environment of every command but `gh`: no token of any kind, nor the job's step files."""
    return {k: v for k, v in os.environ.items()
            if k not in TOKENS and k not in STEP_FILES and not k.startswith("ACTIONS_")}


def run(args: list[str], cwd: Path | None = None, env: dict | None = None, input: str | None = None,
        timeout: float | None = None, check: bool = False, stderr_apart: bool = False) -> subprocess.CompletedProcess:
    """Runs a command in its own process group, so a timeout stops everything it started; without a token unless `env`
    gives one. Its stderr goes into stdout unless `stderr_apart`."""
    process = subprocess.Popen(args, cwd=cwd, env=tokenless_env() if env is None else env, text=True,
                               start_new_session=True,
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


GIT = ["git", "-c", "core.hooksPath=/dev/null"]


def git(*args: str, check: bool = True, env: dict | None = None, input: str | None = None, cwd: Path = WORK) -> str:
    return run([*GIT, *args], cwd=cwd, check=check, env=env, input=input).stdout.strip()


def gh_run(*args: str, input: str | None = None, app: bool = False) -> subprocess.CompletedProcess:
    """`gh` with the job's `github.token` (the issue), or the App's token (`app`: the repositories); stderr apart."""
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

# While `build` runs: what it would say on the issue, kept for notes.json (`report` says it). The Mac mini holds no token
# that can write to GitHub.
DEFERRED: list | None = None


def labels(number: int, add: list[str] = (), remove: list[str] = ()) -> None:
    if DEFERRED is not None:
        DEFERRED.append({"labels": {"add": list(add), "remove": list(remove)}})
        return
    if add:
        gh("api", "-X", "POST", f"repos/{REPO}/issues/{number}/labels", "--input", "-",
           input=json.dumps({"labels": list(add)}))
    for name in remove:
        gh_run("api", "-X", "DELETE", f"repos/{REPO}/issues/{number}/labels/{name}")  # absent is fine


def comment(number: int, body: str) -> None:
    if DEFERRED is not None:
        DEFERRED.append({"comment": scrub(body)})
        return
    gh("api", "-X", "POST", f"repos/{REPO}/issues/{number}/comments", "--input", "-",
       input=json.dumps({"body": scrub(body)}))


def permission(login: str) -> str:
    """The user's role here: `.role_name` (admin, maintain, write, ...; the legacy `.permission` says write for
    maintain)."""
    if not re.fullmatch(r"[A-Za-z0-9-]+(?:\[bot\])?", login):
        return "none"
    result = gh_run("api", f"repos/{REPO}/collaborators/{login}/permission", "--jq", ".role_name")
    return result.stdout.strip() if result.returncode == 0 else "none"


def is_app(who: dict | None) -> bool:
    """The pipeline's App (a GraphQL actor or a REST user: its login with or without "[bot]")."""
    login = (who or {}).get("login") or ""
    return bool(APP) and login.removesuffix("[bot]") == APP


def maintainers():
    """A check, `maintainer(user)`, that `user` (a GraphQL actor, or None) has admin or maintain here; asked once each.
    The GitHub Actions bot is never one: the build job's own token (issues only) acts as it, and that job runs the
    agents."""
    known: dict[str, bool] = {}

    def maintainer(who: dict | None) -> bool:
        login = (who or {}).get("login") or ""
        if login and login not in known:
            known[login] = login.removesuffix("[bot]") != ACTIONS_BOT and permission(login) in ("admin", "maintain")
        return known.get(login, False)
    return maintainer


def graphql(query: str, number: int, cursor: str | None) -> dict:
    """The issue, from `query` (with $owner, $name, $number and $cursor)."""
    return gh("api", "graphql", "-f", f"query={query}", "-f", f"owner={OWNER}", "-f", f"name={NAME}",
              "-F", f"number={number}", *(["-f", f"cursor={cursor}"] if cursor else []))["data"]["repository"]["issue"]


APPROVAL = """query($owner: String!, $name: String!, $number: Int!, $cursor: String) {
  repository(owner: $owner, name: $name) { issue(number: $number) {
    userContentEdits(last: 100) { pageInfo { hasPreviousPage } nodes { editedAt editor { login } } }
    timelineItems(itemTypes: [LABELED_EVENT, RENAMED_TITLE_EVENT, REOPENED_EVENT], last: 100, before: $cursor) {
      pageInfo { hasPreviousPage startCursor } nodes {
      __typename
      ... on LabeledEvent { createdAt actor { login } label { name } }
      ... on RenamedTitleEvent { createdAt actor { login } }
      ... on ReopenedEvent { createdAt actor { login } } } } } } }"""


def approval(issue: dict) -> str:
    """build or fix, from the latest agent:build or agent:fix label on the issue, which a maintainer (admin or maintain)
    added. After that label (at the same second counts as after: it can't be told apart), the issue still says what the
    maintainer approved:
      - every edit of its body or title, and every reopen, after the label is a maintainer's, whoever wrote the issue;
      - every agent:queued label added after it is a maintainer's or the GitHub Actions bot's.
    The GitHub Actions bot is never a maintainer here (`maintainers`). The pipeline's own label moves are that bot's
    (the gate and a Queued build add agent:queued; the build adds agent:working, agent:stuck, ...): agent:queued from it
    only starts again what a maintainer approved and nobody changed since, so it grants nothing; and no other label
    counts. The timeline is read back, a page at a time, until that label (each run adds labels). The comments the
    agents read are checked apart (`issue_text`). Run by `read` (before the agents), `publish` and `--finish`."""
    return approved(issue)[0]


def timeline(number: int, current: set[str]) -> tuple[list[dict], dict]:
    """The issue's timeline (APPROVAL), read back a page at a time until a label in `current`, and its edits."""
    events, cursor = [], None
    while True:
        data = graphql(APPROVAL, number, cursor)
        page = data["timelineItems"]
        events[:0] = [e for e in page["nodes"] if e]
        if any(e["__typename"] == "LabeledEvent" and e["label"]["name"] in current for e in events) or \
                not page["pageInfo"]["hasPreviousPage"]:
            return events, data["userContentEdits"] or {}
        cursor = page["pageInfo"]["startCursor"]


def approved(issue: dict) -> tuple[str, list[dict]]:
    """`approval`, and the timeline it read (from the label on)."""
    maintainer, current = maintainers(), {label["name"] for label in issue["labels"]} & {BUILD, FIX}
    events, edits = timeline(issue["number"], current)
    labelled = [e for e in events if e["__typename"] == "LabeledEvent" and e["label"]["name"] in current]
    if not labelled:
        raise Stuck("The issue has no agent:build or agent:fix label.")
    last = labelled[-1]
    if not maintainer(last.get("actor")):
        raise Stuck(f"The label was added by @{(last.get('actor') or {}).get('login', '')}, who isn't a maintainer "
                    f"of this repository.")
    since = last["createdAt"]
    what = {"LabeledEvent": "queued it", "RenamedTitleEvent": "changed its title", "ReopenedEvent": "reopened it"}
    later = [(e["createdAt"], e.get("actor"), what[e["__typename"]]) for e in events
             if e is not last and e["createdAt"] >= since and (e["__typename"] != "LabeledEvent" or e["label"]["name"] == QUEUED)]
    edited = [e for e in edits.get("nodes") or [] if e and e["editedAt"] >= since]
    if edited and len(edited) == len(edits.get("nodes") or []) and (edits.get("pageInfo") or {}).get("hasPreviousPage"):
        raise Stuck("The issue was edited more than 100 times since it was labelled. A maintainer has to read it and "
                    "label it again.")
    later += [(e["editedAt"], e.get("editor"), "edited it") for e in edited]
    for _, who, did in sorted(later, key=lambda item: item[0]):
        login = (who or {}).get("login") or "someone"
        if did == "queued it" and login.removesuffix("[bot]") == ACTIONS_BOT or maintainer(who):
            continue
        raise Stuck(f"@{login} {did} after it was labelled, and isn't a maintainer. A maintainer has to read it and "
                    f"label it again.")
    return ("fix" if last["label"]["name"] == FIX else "build"), events[events.index(last):]


def authorised(issue: dict) -> None:
    """For `--finish`: the approval still holds (`approval`), and agent:merging was added after it by the pipeline
    (`publish`, as the GitHub Actions bot) or a maintainer. Raises Stuck."""
    _, events = approved(issue)
    merging = [e for e in events if e["__typename"] == "LabeledEvent" and e["label"]["name"] == MERGING]
    who = (merging[-1].get("actor") if merging else None) or {}
    if not merging or not ((who.get("login") or "").removesuffix("[bot]") == ACTIONS_BOT or maintainers()(who)):
        raise Stuck(f"agent:merging was added by @{who.get('login', 'nobody')}, not by the pipeline after the "
                    f"maintainer's label.")


COMMENTS = """query($owner: String!, $name: String!, $number: Int!, $cursor: String) {
  repository(owner: $owner, name: $name) { issue(number: $number) {
    comments(first: 100, after: $cursor) { pageInfo { hasNextPage endCursor } nodes {
      author { login } createdAt lastEditedAt editor { login } body
      userContentEdits(first: 100) { nodes { editor { login } } } } } } } }"""


def issue_text(issue: dict) -> str:
    """What the agents read of the issue: its title and body (`approval` checked them: a maintainer labelled it and
    nobody else changed them since), then each comment written by a maintainer and edited by nobody but maintainers
    (`maintainers`: never the GitHub Actions bot). The pipeline's own comments are left out: they come from that bot,
    as could a forged one, so they can't be told apart; a maintainer restates in a comment what a run should know."""
    parts = [f"# #{issue['number']} {issue['title']}\n\n{(issue.get('body') or '').strip() or '(no description)'}"]
    maintainer, cursor = maintainers(), None
    while True:
        page = graphql(COMMENTS, issue["number"], cursor)["comments"]
        for c in page["nodes"]:
            editors = [e.get("editor") for e in (c.get("userContentEdits") or {}).get("nodes") or [] if e]
            if c.get("lastEditedAt"):
                editors.append(c.get("editor"))
            if maintainer(c.get("author")) and all(maintainer(who) for who in editors):
                parts.append(f"## Comment by @{c['author']['login']} (maintainer), {c['createdAt'][:10]}\n\n"
                             f"{c['body'].strip()}")
        if not page["pageInfo"]["hasNextPage"]:
            return "\n\n".join(parts)
        cursor = page["pageInfo"]["endCursor"]


def claim(repo: str, folder: Path, branch: str, base: str) -> tuple[str, dict | None]:
    """Before anything is pushed: where `branch` of `repo` may go (in `folder`, a clone of it). A new branch (the push
    creates it, and fails if it is there by then), or the head of the App's own open PR from it into `base` (the push
    replaces that head only); with that PR. Refused when any other open PR is on the branch (a person's, or the App's
    into another base), or the branch is there without the App's PR at its head: it isn't the pipeline's to change."""
    prs = gh("api", f"repos/{repo}/pulls?head={OWNER}:{branch}&state=open", app=True) or []
    ours = [pr for pr in prs if is_app(pr.get("user")) and (pr.get("base") or {}).get("ref") == base and
            ((pr.get("head") or {}).get("repo") or {}).get("full_name") == repo]
    if others := [pr for pr in prs if pr not in ours]:
        raise Refused(f"{repo}#{others[0]['number']} is open on `{branch}`, and isn't the pipeline's for `{base}`: "
                      f"nothing was pushed. Close it (or rename its branch) and add the label again.")
    listed = run([*GIT, "ls-remote", "--heads", "origin", f"refs/heads/{branch}"], cwd=folder, check=True).stdout.split()
    if not listed:
        return f"refs/heads/{branch}:", None
    if ours and (ours[0].get("head") or {}).get("sha") == listed[0]:
        return f"refs/heads/{branch}:{listed[0]}", ours[0]
    raise Refused(f"`{branch}` is already in {repo}, and isn't the head of an open PR the pipeline opened: nothing was "
                  f"pushed. Delete the branch (after keeping what it holds) and add the label again.")


def ensure_pr(repo: str, branch: str, base: str, title: str, body: str, draft: bool, pr: dict | None) -> dict:
    """The branch's PR in `repo` (`pr`, the App's own that `claim` found, updated; else a new one, with the App's token),
    a draft or not as asked."""
    body = scrub(body)
    if pr is None:
        return gh("api", "-X", "POST", f"repos/{repo}/pulls", "--input", "-", app=True,
                  input=json.dumps({"title": title, "head": branch, "base": base, "body": body, "draft": draft}))
    gh("api", "-X", "PATCH", f"repos/{repo}/pulls/{pr['number']}", "--input", "-", app=True,
       input=json.dumps({"title": title, "body": body}))
    if pr["draft"] != draft:
        set_draft(pr["node_id"], draft)
    return dict(pr, draft=draft)


def set_draft(node_id: str, draft: bool) -> None:
    mutation = "convertPullRequestToDraft" if draft else "markPullRequestReadyForReview"
    gh("api", "graphql", "-f", f"id={node_id}", "-f",
       f"query=mutation($id: ID!) {{ {mutation}(input: {{pullRequestId: $id}}) {{ clientMutationId }} }}", app=True)


# MARK: git

def push(refspec: str, cwd: Path, lease: str | None = None) -> bool:
    """Pushes one `<commit>:<ref>` with the App's token, which is never stored in the clone nor on a command line. Only
    on GitHub's machine, in a fresh clone (`scratch_clone`). Never a plain force: only while the ref is as `lease`
    ("<ref>:<commit>") says, and with no lease only to create the ref (it isn't there). False (logged) when refused."""
    env = dict(tokenless_env(), GIT_CONFIG_COUNT="1", GIT_CONFIG_KEY_0="http.https://github.com/.extraheader",
               GIT_CONFIG_VALUE_0=f"AUTHORIZATION: basic {basic_auth(os.environ['AGENT_APP_TOKEN'])}")
    lease = lease or f"{refspec.split(':', 1)[1]}:"
    result = run([*GIT, "push", "-q", f"--force-with-lease={lease}", "origin", refspec], env=env, cwd=cwd)
    if result.returncode:
        log(f"not pushed: {refspec} (lease {lease})\n{result.stdout[-1000:]}")
        return False
    return True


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
    """The paths a git command lists with `-z`, as they are (no quoting, whatever bytes they hold)."""
    return [p for p in run([*GIT, *args], cwd=cwd, check=True, stderr_apart=True).stdout.split("\0") if p]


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
    return notes + [f"{where(clone, p)} (the pipeline's: .github/, Scripts/, the Makefile, Package.swift and the pin "
                    f"are off limits)"
                    for p in put_back(owned, base_sha, cwd)]


def tests_only(start: str, cwd: Path = WORK) -> list[str]:
    """For the test author and the reproducer: drops their changes outside the tests (TESTS), returns the test files."""
    put_back([p for p in changed_since(start, cwd) if not p.startswith(TESTS)], start, cwd)
    return changed_since(start, cwd)


def heads() -> dict[str, str]:
    return {clone.key: git("rev-parse", "HEAD", cwd=clone.path) for clone in CLONES}


def set_author(cwd: Path) -> None:
    """AGENT_GIT_AUTHOR ("Name <email>"), else the App's bot (GitHub's machine)."""
    author = os.environ.get("AGENT_GIT_AUTHOR") or (f"{APP}[bot] <{APP}[bot]@users.noreply.github.com>" if APP else "")
    if m := re.fullmatch(r"\s*(.+?)\s*<(.+)>\s*", author):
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
            run([*GIT, "clone", "-q", clone.url, str(clone.path)], check=True)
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


def newer_releases(heads: list[str], tags: list[str]) -> list[str]:
    """The release-X.Y.Z branches (of these refs/heads/...) newer than every vX.Y.Z tag (of these refs/tags/...),
    newest first."""
    def versions(refs: list[str], prefix: str) -> list[tuple]:
        return [tuple(int(n) for n in m.groups()) for ref in refs
                if (m := re.fullmatch(prefix + r"(\d+)\.(\d+)\.(\d+)", ref.removesuffix("^{}")))]
    released = versions(tags, "refs/tags/v")
    newer = [v for v in versions(heads, "refs/heads/release-") if not released or v > max(released)]
    return ["release-" + ".".join(map(str, v)) for v in sorted(set(newer), reverse=True)]


def open_release() -> str | None:
    """The newest release-X.Y.Z branch newer than every vX.Y.Z tag (this repository's; the core's has the same)."""
    url = f"https://github.com/{REPO}.git"
    def refs(kind: str) -> list[str]:
        return [line.split("\t")[-1] for line in run([*GIT, "ls-remote", kind, url], check=True).stdout.splitlines()]
    newer = newer_releases(refs("--heads"), refs("--tags"))
    return newer[0] if newer else None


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

def keep_tests(message: str, start: dict[str, str]) -> tuple[dict[str, list[str]], dict[str, str | None]]:
    """The test author's or reproducer's work in each clone: only its tests kept, committed. Its files and commits."""
    files, commits = {}, {}
    for clone in CLONES:
        files[clone.key] = tests_only(start[clone.key], clone.path)
        commits[clone.key] = commit(message, start[clone.key], clone.path)
    return files, commits


def listing(protected: dict[str, list[str]]) -> str:
    return "\n".join(f"- {where(clone, p)}" for clone in CLONES for p in protected.get(clone.key, [])) or "(none)"


def read_issue(number: int) -> dict:
    """What `build` starts from, read before any agent runs (`read`, with the job's read-only token): the issue, and
    either who refused it (`approval`), or its kind and the text the agents read (`issue_text`)."""
    issue = gh("api", f"repos/{REPO}/issues/{number}")
    if issue["state"] != "open" or "pull_request" in issue:
        return {"issue": issue, "closed": True}
    try:
        kind = approval(issue)
    except Stuck as refused:
        return {"issue": issue, "refused": refused.reason}
    return {"issue": issue, "kind": kind, "text": issue_text(issue)}


def build(number: int, out: Path, read: dict | None = None) -> int:
    """The agents' phase, from `read` (`read_issue`'s, else read now). Its work goes to `out` (`write_out`) for
    `publish`, and what it says on the issue to out/notes.json for `report`; nothing here writes to GitHub."""
    global DEFERRED
    if [k for k in os.environ if k.startswith("AGENT_APP")]:
        sys.exit("build: an App variable is set here: no App credential may reach the Mac mini (SPEC 2d-bis)")
    shutil.rmtree(out, ignore_errors=True)
    out.mkdir(parents=True)
    DEFERRED = []
    try:
        return build_issue(number, out, read or read_issue(number))
    except Exception:  # before or around build_issue's own handling: said, never left as it was
        give_up(number, out, None, None, None, "The pipeline itself failed.",
                f"```\n{traceback.format_exc()[-3000:]}\n```")
        return 1
    finally:
        notes, DEFERRED = DEFERRED, None
        (out / "notes.json").write_text(json.dumps({"issue": number, "do": notes}, indent=1))


def build_issue(number: int, out: Path, read: dict) -> int:
    PROMPTS.update({p.stem: p.read_text() for p in HERE.glob("*.md")})
    issue = read["issue"]
    if read.get("closed"):
        log("not an open issue")
        labels(number, remove=[QUEUED])
        return 0
    base = branch = base_sha = None
    try:
        if "refused" in read:
            raise Stuck(read["refused"])
        kind = read["kind"]
        base = open_release()
        if base is None:
            raise Queued("There's no open release branch (a release-X.Y.Z without its vX.Y.Z tag) to build on.")
        for clone in CLONES:  # the same name in both: the core's branches and versions are this repository's
            if run([*GIT, "ls-remote", "--exit-code", "--heads", clone.url, base]).returncode:
                raise Stuck(f"There's no branch `{base}` to build on in {clone.repo}.")
        version, branch = base.removeprefix("release-"), branch_for(base, number)
        labels(number, add=[WORKING], remove=[QUEUED, STUCK, DONE, MERGING])
        log(f"#{number} ({kind}) on {branch} off {base}")
        base_sha = prepare(base, branch)
        values = dict(number=number, title=issue["title"], issue=read["text"], base=base, branch=branch,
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

        catch_up(base, branch, base_sha, baseline)
        end_edit()
        report = (f"**Change** (implementer): {work['summary']}\n\n**Tests** (a separate agent): "
                  f"{test_notes or '(none)'}\n\n**Verifier:** pass. {verdict['summary']}")
        if not write_out(out, number, base, branch, base_sha, "ready", report):
            raise Stuck("The verifier passed it, but nothing changed in either repository.")
        return 0
    except Queued as reason:
        log(f"queued: {reason}")
        labels(number, add=[QUEUED], remove=[WORKING])
        if QUEUED not in {label["name"] for label in issue["labels"]}:
            comment(number, f"Queued: {reason} It starts again on its own. ([run]({RUN_URL}))")
        return 0
    except Stuck as stuck:
        give_up(number, out, base, branch, base_sha, stuck.reason, stuck.details)
        return 1
    except Exception:
        give_up(number, out, base, branch, base_sha, "The pipeline itself failed.",
                f"```\n{traceback.format_exc()[-3000:]}\n```")
        return 1


def catch_up(base: str, branch: str, base_sha: dict[str, str], baseline: Checks) -> None:
    """Merges each base that moved while this ran into its branch, checks again, and records it as the base."""
    moved = False
    for clone in CLONES:
        git("fetch", "-q", "origin", base, cwd=clone.path)
        now = git("rev-parse", f"origin/{base}", cwd=clone.path)
        if now != base_sha[clone.key]:
            log(f"{clone.repo}'s {base} moved: merging it in")
            if run([*GIT, "merge", "--no-ff", "-q", "-m", f"Merge branch '{base}' into {branch}", f"origin/{base}"],
                   cwd=clone.path, env=commit_env()).returncode:
                git("merge", "--abort", check=False, cwd=clone.path)
                raise Stuck(f"`{base}` of {clone.repo} changed while this ran, and merging it in conflicts.")
            base_sha[clone.key], moved = now, True
    if moved and (problem := regressions(baseline, checks(base), base)):
        raise Stuck(f"After merging the newer `{base}` in, the checks fail.", problem)


def write_out(out: Path, number: int, base: str, branch: str, base_sha: dict[str, str], status: str,
              report: str) -> list[str]:
    """For `publish`: per clone whose branch has commits on its base, `<key>.bundle` (that one branch, on top of the
    base commit), and result.json. The clones that had any."""
    bundles = []
    for clone in CLONES:
        if (clone.path / ".git").exists() and git("rev-parse", "--abbrev-ref", "HEAD", cwd=clone.path) == branch and \
                git("rev-list", "--count", f"{base_sha[clone.key]}..HEAD", cwd=clone.path) != "0":
            git("bundle", "create", "-q", str(out / f"{clone.key}.bundle"), f"refs/heads/{branch}",
                f"^{base_sha[clone.key]}", cwd=clone.path)
            bundles.append(clone.key)
    if bundles:
        (out / "result.json").write_text(json.dumps(dict(issue=number, status=status, base=base, branch=branch,
                                                         base_sha=base_sha, report=report), indent=1))
        if os.environ.get("GITHUB_OUTPUT"):
            with open(os.environ["GITHUB_OUTPUT"], "a") as output:
                output.write("publish=true\n")
    return bundles


def give_up(number: int, out: Path, base: str | None, branch: str | None, base_sha: dict | None, reason: str,
            details: str) -> None:
    """Says why on the issue, labels it agent:stuck, and leaves the work so far for `publish` (draft PRs)."""
    log(f"stuck: {reason}\n{details}")
    kept = []
    try:
        if branch and base_sha:
            kept = write_out(out, number, base, branch, base_sha, "stuck", f"Stopped: {reason}")
    except Exception as error:
        log(f"couldn't keep the work so far: {error}")
    later = " The work so far goes into draft PRs next (the run's publish job)." if kept else ""
    comment(number, f"**Stopped:** {reason}{later}\n\n{details}\n\nAnswer here and add the label again to start over "
                    f"(maintainers' comments are read). ([run]({RUN_URL}))")
    labels(number, add=[STUCK], remove=[WORKING, QUEUED])  # out of the queue: it starts again only by a new label


# MARK: publish (GitHub's machine)

class Refused(Stuck):
    """A bundle that `publish` won't push."""


def bundle_header(bundle: Path) -> tuple[list[str], list[tuple[str, str]]]:
    """A bundle's prerequisites (commits) and refs (commit, name), from its header (git's bundle formats v2 and v3)."""
    with open(bundle, "rb") as f:
        head = f.read(1 << 16).split(b"\n\n", 1)[0].decode(errors="replace").splitlines()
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


def verify_bundle(cwd: Path, bundle: Path, branch: str, base: str, base_sha: str, mac: bool) -> str:
    """Checks a build's bundle in a fresh clone (`cwd`, origin/`base` fetched) and fetches it: it verifies; it holds
    exactly the one ref refs/heads/`branch`, on top of `base_sha` (a full commit id, on `base`); its change from there
    touches nothing the pipeline owns (`owned_by_pipeline`, paths read whole, renames as deletion and addition) and
    deletes no acceptance test. Returns its commit; raises Refused saying which check failed."""
    what = f"The build's bundle for {branch} ({'this repository' if mac else CORE_REPO})"
    if not SHA.fullmatch(str(base_sha)):
        raise Refused(f"{what}: its base commit {base_sha!r} isn't a full commit id.")
    if run([*GIT, "bundle", "verify", "-q", str(bundle)], cwd=cwd).returncode:
        raise Refused(f"{what} doesn't verify (`git bundle verify`).")
    requires, refs = bundle_header(bundle)
    if [name for _, name in refs] != [f"refs/heads/{branch}"]:
        raise Refused(f"{what} holds {', '.join(name for _, name in refs) or 'no ref'}, not refs/heads/{branch} alone.")
    if run([*GIT, "merge-base", "--is-ancestor", base_sha, f"origin/{base}"], cwd=cwd).returncode:
        raise Refused(f"{what}: its base commit {base_sha} isn't on `{base}`.")
    # What it needs is the base commit, or older ones of it (the branch's start, when the base moved and was merged in).
    if not requires or not all(SHA.fullmatch(r) for r in requires) or \
            any(run([*GIT, "merge-base", "--is-ancestor", r, base_sha], cwd=cwd).returncode for r in requires):
        raise Refused(f"{what} sits on {', '.join(requires) or 'nothing'}, not on the base commit {base_sha}.")
    git("-c", "transfer.fsckObjects=true", "-c", "fetch.fsckObjects=true", "fetch", "-q", str(bundle),
        f"+refs/heads/{branch}:refs/heads/{branch}", cwd=cwd)
    head = git("rev-parse", f"refs/heads/{branch}", cwd=cwd)
    if run([*GIT, "merge-base", "--is-ancestor", base_sha, head], cwd=cwd).returncode:
        raise Refused(f"{what} doesn't contain the base commit {base_sha}.")
    listed = paths("diff", "-z", "--name-status", "--no-renames", base_sha, head, cwd=cwd)
    changes = list(zip(listed[0::2], listed[1::2]))  # (status, path)
    if off := [path for _, path in changes if owned_by_pipeline(MAC if mac else CORE, path)]:
        raise Refused(f"{what} changes what the pipeline owns: {', '.join(off)}. A person changes .github/, Scripts/, "
                      f"the Makefile and Package.swift (and with it the dependency on the core); the pin "
                      f"(Package.resolved here) is the pipeline's.")
    if gone := [path for status, path in changes if status == "D" and is_acceptance(path)]:
        raise Refused(f"{what} deletes acceptance tests: {', '.join(gone)}.")
    return head


def scratch_clone(clone: Clone, branch: str) -> Path:
    """A fresh clone of `branch` (trees and commits; files as read; no checkout: nothing of it is ever written out),
    anonymously: the repositories are public."""
    folder = SCRATCH / f"{clone.key}-{branch.replace('/', '-')}"
    shutil.rmtree(folder, ignore_errors=True)
    folder.parent.mkdir(parents=True, exist_ok=True)
    run([*GIT, "clone", "-q", "--filter=blob:none", "--no-checkout", "--branch", branch, clone.url, str(folder)],
        check=True)
    set_author(folder)
    return folder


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


def pinned(manifest: str, resolved: str, sha: str) -> tuple[str, str]:
    """Package.swift and Package.resolved pinning the core at `sha`, as `swift package resolve` would write them when
    the core's own dependencies stay as they are: coreRevision, the core pin's revision, and originHash, which is the
    SHA-256 of Package.swift's bytes (so it was at every commit that moved the pin; CI's core-resolved fails on a wrong
    one). Text edits, so the rest stays byte for byte."""
    manifest = set_core_revision(manifest, sha)
    resolved, pins = re.subn(r'("identity" : "allinoneime-core",(?:(?!"identity")[^}])*?"revision" : ")[0-9a-f]{40}"',
                             rf'\g<1>{sha}"', resolved)
    resolved, hashes = re.subn(r'("originHash" : ")[0-9a-f]{64}"',
                               rf'\g<1>{hashlib.sha256(manifest.encode()).hexdigest()}"', resolved)
    if pins != 1 or hashes != 1 or resolved_pin(resolved) != sha:
        raise RuntimeError("Package.resolved has no one revision pin of allinoneime-core, or no originHash")
    return manifest, resolved


def pin_commit(mac_dir: Path, core_dir: Path, at: str, sha: str, message: str) -> str:
    """The commit on `at` (in `mac_dir`, a clone of this repository) that pins the core at `sha` (`pinned`), made with
    git's plumbing: no file of the clone is written out. Stuck when the core's own Package.swift differs between the
    pin at `at` and `sha` (in `core_dir`, a clone of the core that has both): its dependencies may move, which only
    `swift package resolve` can say."""
    def show(path: str) -> str:
        return run([*GIT, "show", f"{at}:{path}"], cwd=mac_dir, check=True, stderr_apart=True).stdout
    manifest, resolved = show("Package.swift"), show("Package.resolved")
    old = resolved_pin(resolved)
    same = run([*GIT, "diff", "--quiet", old, sha, "--", "Package.swift"], cwd=core_dir).returncode
    if same > 1:
        raise RuntimeError(f"couldn't compare the core's Package.swift at {old} and {sha}")
    if same:
        raise Stuck(f"The core's own Package.swift differs between the pin now ({old[:7]}) and {sha[:7]}: its "
                    f"dependencies may move, so the pin can't be moved by a computed edit. Move it by hand (`swift "
                    f"package resolve`) on the PR's branch.")
    blobs = {path: git("hash-object", "-w", "--stdin", input=text, cwd=mac_dir)
             for path, text in zip(("Package.swift", "Package.resolved"), pinned(manifest, resolved, sha))}
    entries = []
    for entry in run([*GIT, "ls-tree", "-z", at], cwd=mac_dir, check=True).stdout.split("\0"):
        mode_type_id, _, path = entry.partition("\t")
        if path in blobs:
            mode_type_id = f"{mode_type_id.split()[0]} blob {blobs.pop(path)}"
        if entry:
            entries.append(f"{mode_type_id}\t{path}")
    if blobs:
        raise RuntimeError(f"{at} has no {', '.join(blobs)} at its top")
    tree = git("mktree", "-z", "--missing", input="\0".join(entries) + "\0", cwd=mac_dir)
    return git("commit-tree", tree, "-p", at, "-m", f"{message}\n\n{TRAILER}", env=commit_env(), cwd=mac_dir)


def publish(number: int, out: Path) -> int:
    """Checks the build's bundles and opens the PRs (see the top of this file); runs nothing from the bundles."""
    out = out.resolve()  # git reads the bundles from the scratch clones' folders
    try:
        issue = gh("api", f"repos/{REPO}/issues/{number}")
        if issue["state"] != "open":
            raise Stuck("The issue was closed while it was built.")
        approval(issue)  # still what a maintainer approved: nothing is published for a changed issue
        result = read_result(out, number)
        base = result["base"]
        branch, dirs, heads = branch_for(base, number), {}, {}
        for clone in CLONES:
            if (out / f"{clone.key}.bundle").exists():
                dirs[clone.key] = scratch_clone(clone, base)
                heads[clone.key] = verify_bundle(dirs[clone.key], out / f"{clone.key}.bundle", branch, base,
                                                 result["base_sha"][clone.key], clone is MAC)
        if not heads:
            raise Refused("The build's work has no bundle.")
        # Ready only when the workflow says the build job itself succeeded, and the build said so.
        if result["status"] != "ready" or os.environ.get("AGENT_BUILD_RESULT", "success") != "success":
            publish_drafts(number, issue["title"], base, branch, result, dirs, heads)
        else:
            open_prs(number, issue["title"], base, branch, result, dirs, heads)
        return 0
    except Stuck as stuck:
        log(f"stuck: {stuck.reason}\n{stuck.details}")
        comment(number, f"**Not published:** {stuck.reason}\n\n{stuck.details}\n\n([run]({RUN_URL}))")
    except Exception:
        log(traceback.format_exc())
        comment(number, f"**Not published:** the pipeline itself failed.\n\n```\n{traceback.format_exc()[-3000:]}\n```"
                        f"\n\n([run]({RUN_URL}))")
    labels(number, add=[STUCK], remove=[WORKING])
    return 1


def read_result(out: Path, number: int) -> dict:
    """The build's result.json, for this issue and the open release branch. Raises Stuck."""
    try:
        result = json.loads((out / "result.json").read_text())
    except (OSError, ValueError) as error:
        raise Stuck(f"The build's work has no readable result.json ({error.__class__.__name__}).")
    base = open_release()
    if not isinstance(result, dict) or result.get("issue") != number or result.get("base") != base or base is None:
        found = result if isinstance(result, dict) else {}
        raise Stuck(f"The build's result is for #{found.get('issue')} on `{found.get('base')}`, not this issue on "
                    f"`{base}`.")
    if not isinstance(result.get("base_sha"), dict) or not all(SHA.fullmatch(str(sha)) for sha in
                                                               result["base_sha"].values()):
        raise Stuck("The build's result names no full base commit.")
    return result


def publish_drafts(number: int, title: str, base: str, branch: str, result: dict, dirs: dict, heads: dict) -> None:
    """Work that isn't ready (a stuck build, or a build job that failed): its branches and draft PRs, as they are."""
    claims = {c.key: claim(c.repo, dirs[c.key], branch, base) for c in CLONES if c.key in heads}
    links = []
    for clone in (c for c in CLONES if c.key in heads):
        lease, pr = claims[clone.key]
        if not push(f"{heads[clone.key]}:refs/heads/{branch}", cwd=dirs[clone.key], lease=lease):
            raise Refused(f"`{branch}` of {clone.repo} changed while this ran: nothing more was pushed.")
        pr = ensure_pr(clone.repo, branch, base, title, f"Work on {REPO}#{number} by the agent pipeline. "
                       f"{result['report']}\n\n[Run]({RUN_URL})", draft=True, pr=pr)
        links.append(f"{clone.repo}#{pr['number']}")
    comment(number, f"The work so far is in {' and '.join(links)} (drafts).")


def open_prs(number: int, title: str, base: str, branch: str, result: dict, dirs: dict, heads: dict) -> None:
    """Core PR (a draft), then the PR here (pinning its head; a draft while it is open), then the Core PR ready. Each
    branch is claimed (`claim`) before anything is pushed."""
    footer = "\n\n🤖 Generated with [Claude Code](https://claude.com/claude-code)"
    report = (f"{result['report']}\n\nChecked on the Mac mini, with the core's clone edited in: `swift build`, "
              f"`make lint-local` and `make test` in {REPO}, `make lint` and `Scripts/test.sh` in {CORE_REPO}. It "
              f"merges once its required checks pass.")

    def core_body(sibling: str) -> str:
        return f"For {REPO}#{number}, built by the agent pipeline ([run]({RUN_URL})).{sibling}\n\n{report}{footer}"

    mac_dir = dirs.get("mac") or scratch_clone(MAC, base)
    claims = {"mac": claim(REPO, mac_dir, branch, base)}
    if "core" in heads:
        claims["core"] = claim(CORE_REPO, dirs["core"], branch, base)
    core_pr = None
    if "core" in heads:
        if not push(f"{heads['core']}:refs/heads/{branch}", cwd=dirs["core"], lease=claims["core"][0]):
            raise Refused(f"`{branch}` of {CORE_REPO} changed while this ran: nothing was pushed.")
        core_pr = ensure_pr(CORE_REPO, branch, base, title, core_body(""), draft=True, pr=claims["core"][1])
    head = heads.get("mac") or result["base_sha"]["mac"]
    if core_pr is not None:
        if "mac" not in heads and run([*GIT, "merge-base", "--is-ancestor", result["base_sha"]["mac"],
                                       f"origin/{base}"], cwd=mac_dir).returncode:
            raise Refused(f"The build's base commit here, {result['base_sha']['mac']}, isn't on `{base}`.")
        head = pin_commit(mac_dir, dirs["core"], head, heads["core"],
                          f"Core: the pin moves to {CORE_REPO}#{core_pr['number']}'s head ({heads['core'][:7]}), "
                          f"until it merges")
    if not push(f"{head}:refs/heads/{branch}", cwd=mac_dir, lease=claims["mac"][0]):
        raise Refused(f"`{branch}` of {REPO} changed while this ran" +
                      (f"; {CORE_REPO}#{core_pr['number']} stays a draft." if core_pr else "."))
    pairing = "" if core_pr is None else (
        f"\n\n**The core's change** is {CORE_REPO}#{core_pr['number']}. This PR pins its head, so its mac-test runs "
        f"the app on it; its lint (core-pin) fails until that merges (AGENTS.md rule 16). The pipeline merges the "
        f"core's PR once its gate is green and this PR's mac-test passed, then moves the pin here to its merge commit "
        f"and marks this PR ready.")
    mac_pr = ensure_pr(REPO, branch, base, title, f"Closes #{number}. Built by the agent pipeline ([run]({RUN_URL}))."
                       f"{pairing}\n\n{report}{footer}", draft=core_pr is not None, pr=claims["mac"][1])
    if core_pr is not None:
        ensure_pr(CORE_REPO, branch, base, title, core_body(
            f" The PR that pins it in the app: {REPO}#{mac_pr['number']}, which merges after this one."), draft=False,
            pr=core_pr)
    order = f"#{mac_pr['number']}" if core_pr is None else \
        f"{CORE_REPO}#{core_pr['number']} (the core's change), then #{mac_pr['number']} (its pin here)"
    comment(number, f"Ready in {order}. It merges into `{base}` after its required checks pass (the quality gate and "
                    f"the independent review; `--finish` looks every hour), and this issue closes then.\n\n"
                    f"{result['report']}")
    labels(number, add=[MERGING], remove=[WORKING])
    log(f"{order} waiting for the required checks")


def report(number: int, out: Path) -> int:
    """Says on the issue what the build said (out/notes.json: its comments, and only its own labels, NOTE_ADDS and
    NOTE_REMOVES), on GitHub's machine: the build job can't write to GitHub. A build job that didn't succeed and didn't
    say how it ended (it was stopped, timed out, or its machine went away) is said from its result (AGENT_BUILD_RESULT):
    cancelled (dropped while it waited, or stopped), queued again, to start again; else stuck."""
    try:
        notes = json.loads((out.resolve() / "notes.json").read_text())
    except (OSError, ValueError):
        notes = None
    steps = notes["do"][:20] if isinstance(notes, dict) and notes.get("issue") == number and \
        isinstance(notes.get("do"), list) else []
    for step in steps:
        say_note(number, step)
    outcome = os.environ.get("AGENT_BUILD_RESULT", "")
    ended = any(isinstance(step, dict) and isinstance(step.get("labels"), dict) and
                {QUEUED, STUCK} & set(n for n in step["labels"].get("add") or [] if isinstance(n, str))
                for step in steps)
    if outcome == "success" or ended:
        return 0
    if outcome == "cancelled":
        log(f"#{number}: the build was cancelled before it ended: queued again")
        labels(number, add=[QUEUED], remove=[WORKING])
        return 0
    comment(number, f"**Stopped:** the build job ended ({outcome or 'unknown'}) without saying why. Add the label "
                    f"again to start over. ([run]({RUN_URL}))")
    labels(number, add=[STUCK], remove=[WORKING, QUEUED])
    return 1


def say_note(number: int, step) -> None:
    """One of the build's notes: a comment, or a move of the build's own labels; anything else is left out."""
    if not isinstance(step, dict):
        return
    if isinstance(step.get("comment"), str):
        comment(number, step["comment"][:20000])
    elif isinstance(step.get("labels"), dict):
        def names(key: str, allowed: set[str]) -> list[str]:
            given = step["labels"].get(key)
            return [n for n in given if isinstance(n, str) and n in allowed] if isinstance(given, list) else []
        add, remove = names("add", NOTE_ADDS), names("remove", NOTE_REMOVES)
        if add or remove:
            labels(number, add=add, remove=remove)


# MARK: merging what passed (GitHub's machine)

PULL = """query($owner: String!, $name: String!, $number: Int!) {
  repository(owner: $owner, name: $name) { pullRequest(number: $number) {
    id number title body state merged isDraft mergeStateStatus headRefName headRefOid baseRefName mergeCommit { oid }
    author { login } headRepository { nameWithOwner } lastEditedAt editor { login }
    commits(last: 1) { nodes { commit { statusCheckRollup { contexts(first: 100) { nodes {
      __typename
      ... on CheckRun { name status conclusion startedAt
                        checkSuite { app { databaseId } workflowRun { workflow { resourcePath } } } }
      ... on StatusContext { context state creator { login } }
    } } } } } } } } }"""


def open_bases() -> list[str]:
    """The release branches an issue's PR may go into: every release-X.Y.Z newer than every tag (a branch opened for
    the next release doesn't hide one not yet released), newest first, as the App reads them; else the open one."""
    # Every page: GitHub gives 30 refs a page by name, so one page hides the newest tags and a released branch looks open.
    heads = gh("api", f"repos/{REPO}/git/matching-refs/heads/release-", "--paginate", app=True)
    tags = gh("api", f"repos/{REPO}/git/matching-refs/tags/v", "--paginate", app=True)
    if isinstance(heads, list) and isinstance(tags, list):
        if found := newer_releases([r.get("ref", "") for r in heads], [r.get("ref", "") for r in tags]):
            return found
    base = open_release()
    return [base] if base else []


def agent_pr(number: int) -> dict | None:
    """The pipeline's PR here for the issue: the newest the App opened from the issue's branch for a release not yet
    released (`open_bases`; one merged into a released branch would ship with nothing)."""
    for base in open_bases():
        for found in gh("api", f"repos/{REPO}/pulls?head={OWNER}:{branch_for(base, number)}&state=all", app=True) or []:
            pr = pull(REPO, found["number"])
            if is_app(pr.get("author")):
                return pr
    return None


def pull(repo: str, number: int) -> dict:
    """A PR with its checks, and `repo` beside them."""
    owner, name = repo.split("/")
    found = gh("api", "graphql", "-f", f"query={PULL}", "-f", f"owner={owner}", "-f", f"name={name}",
               "-F", f"number={number}", app=True)["data"]["repository"]["pullRequest"]
    return dict(found, repo=repo)


def not_ours(pr: dict, number: int) -> str | None:
    """Why `--finish` won't act on this PR here: it has to be the App's, from this repository's branch for the issue,
    into the release that branch was made for (`base_of`), its description written by the App alone. None when it is."""
    if not is_app(pr.get("author")):
        return f"{ref(pr)} wasn't opened by the pipeline's App"
    if (pr.get("headRepository") or {}).get("nameWithOwner") != pr["repo"]:
        return f"{ref(pr)} comes from another repository (a fork)"
    if base_of(pr["headRefName"], number) != pr["baseRefName"]:
        return f"{ref(pr)} goes into `{pr['baseRefName']}`, not the release its branch `{pr['headRefName']}` is for"
    if pr.get("lastEditedAt") and not is_app(pr.get("editor")):
        return f"{ref(pr)}'s description was edited by @{(pr.get('editor') or {}).get('login', 'someone')}"
    return None


def paired_core(body: str) -> int | None:
    """The core's PR that a PR here pins, as `open_prs` names it in its body ("**The core's change** is <repo>#N");
    None for a change of this repository alone."""
    m = re.search(rf"\*\*The core's change\*\* is {re.escape(CORE_REPO)}#(\d+)", body or "")
    return int(m.group(1)) if m else None


def pair_refused(core: dict, mac: dict) -> str | None:
    """Why the Core PR named in the PR here's body isn't its pair: it has to be the core's repository's own branch, of
    the same name, into the same release, opened by the App. None when it is."""
    if (core.get("headRepository") or {}).get("nameWithOwner") != CORE_REPO:
        return f"{CORE_REPO}#{core['number']} comes from another repository (a fork)"
    if core["headRefName"] != mac["headRefName"]:
        return f"{CORE_REPO}#{core['number']}'s branch is {core['headRefName']}, not {mac['headRefName']}"
    if core["baseRefName"] != mac["baseRefName"]:
        return f"{CORE_REPO}#{core['number']} goes into `{core['baseRefName']}`, not `{mac['baseRefName']}`"
    if not is_app(core.get("author")):
        return f"{CORE_REPO}#{core['number']} wasn't opened by the pipeline's App"
    return None


def workflow_of(job: str) -> str | None:
    """The gate workflow a job's check run comes from (JOB_WORKFLOW; "Quality gate: ..." jobs are quality.yml's)."""
    return JOB_WORKFLOW.get(job) or ("quality.yml" if job.startswith("Quality gate: ") else None)


def gate_checks(pr: dict) -> list[dict]:
    """The checks on the PR's head that count (ACTIONS_APP, `workflow_of`): each gate job's check run from its own
    workflow of the PR's repository, and the statuses the GitHub Actions bot set. Any other is left out, whatever its
    name."""
    commit = (pr["commits"]["nodes"] or [{}])[0].get("commit") or {}
    found = []
    for check in ((commit.get("statusCheckRollup") or {}).get("contexts") or {}).get("nodes") or []:
        if check["__typename"] == "CheckRun":
            suite, workflow = check.get("checkSuite") or {}, workflow_of(check["name"])
            ours = workflow is not None and (suite.get("app") or {}).get("databaseId") == ACTIONS_APP and \
                (((suite.get("workflowRun") or {}).get("workflow") or {}).get("resourcePath") ==
                 f"/{pr['repo']}/actions/workflows/{workflow}")
        else:
            ours = ((check.get("creator") or {}).get("login") or "").removesuffix("[bot]") == ACTIONS_BOT
        if ours:
            found.append(check)
    return found


def latest_runs(pr: dict) -> dict[str, tuple[str, str]]:
    """Each check run's latest (by start) on the PR's head, of those that count: name → (status, conclusion)."""
    latest: dict[str, tuple[str, str, str]] = {}
    for check in gate_checks(pr):
        if check["__typename"] == "CheckRun":
            when = check.get("startedAt") or "~"  # not started yet: the newest
            if when >= latest.get(check["name"], ("",))[0]:
                latest[check["name"]] = (when, check["status"], check.get("conclusion") or "")
    return {name: (status, conclusion) for name, (_, status, conclusion) in latest.items()}


def mac_test(pr: dict) -> str:
    """The PR here's mac-test on its head (the app's tests on the pinned core): "pass", "fail" or "wait"."""
    status, conclusion = latest_runs(pr).get(MAC_TEST, ("", ""))
    return "wait" if status != "COMPLETED" else "pass" if conclusion == "SUCCESS" else "fail"


def gate_state(pr: dict) -> tuple[list[str], list[str]]:
    """The required checks (REQUIRED, its repository's) on the PR's head that failed, and those still to pass, of those
    that count. A check run counts as its latest run: running, it waits; ended with success (or neutral, skipped), it
    passed; else it failed. A status a gate job sets (STATUS_JOB) counts as that job went last: running (again), it
    waits, whatever an older status says; ended without success, it failed; ended with success, its status (none:
    failed); not run, it waits."""
    runs = latest_runs(pr)
    statuses = {c["context"]: c["state"] for c in gate_checks(pr) if c["__typename"] == "StatusContext"}
    failed, waiting = [], []
    for name in REQUIRED[pr["repo"].split("/")[1]]:
        status, conclusion = runs.get(STATUS_JOB.get(name, name), ("", ""))
        if status != "COMPLETED":
            state = "pending"
        elif name not in STATUS_JOB:
            state = "pass" if conclusion in ("SUCCESS", "NEUTRAL", "SKIPPED") else "fail"
        else:
            state = "fail" if conclusion != "SUCCESS" else \
                {"SUCCESS": "pass", "PENDING": "pending", "EXPECTED": "pending"}.get(statuses.get(name), "fail")
        (failed if state == "fail" else waiting if state == "pending" else []).append(name)
    return failed, waiting


def next_step(core: dict | None, mac: dict | None, pinned: str | None, gate) -> tuple:
    """What `finish` does next for an issue, from its PRs as they are now (`core` None when the core didn't change;
    a refused pair never gets here): the Core PR merges first (with a merge commit) once its gate is green and the PR
    here ran the app's tests on its head (mac-test; its lint fails by design until then), then the pin here moves to
    its merge commit (`pinned`: the core's commit the PR here pins now), then the PR here merges. Each step is decided
    from what is there, so running it again after any step is safe. `gate(pr)` gives a PR's required checks (failed,
    waiting), and is asked only of the PR that can merge next.
      ("done",) | ("gone", why) | ("failed", pr, names) | ("wait", pr, names) | ("update", pr) | ("merge", pr)
      | ("repin", commit, ready) | ("ready", pr) | ("draft", pr)"""
    if mac is not None and mac["merged"]:
        return ("done",)
    if mac is None or mac["state"] != "OPEN":
        return ("gone", "its PR is gone" if mac is None else f"#{mac['number']} was closed")
    if core is not None:
        if not core["merged"]:
            if core["state"] != "OPEN":
                return ("gone", f"{core['repo']}#{core['number']} (the core's change) was closed")
            if pinned != core["headRefOid"]:  # the core's PR moved since the pin: the app's tests run on it again
                return ("repin", core["headRefOid"], False)
            step = checked(core, gate)
            tested = mac_test(mac)
            if step[0] != "merge" or tested == "pass":
                return step
            return ("failed", mac, [f"{MAC_TEST} (the app on the core's change)"]) if tested == "fail" else \
                ("wait", mac, [MAC_TEST])
        merged_at = (core.get("mergeCommit") or {}).get("oid")
        if not merged_at:
            return ("wait", core, ["its merge commit"])
        if pinned != merged_at:
            return ("repin", merged_at, True)
        if mac["isDraft"]:
            return ("ready", mac)
    return checked(mac, gate)


def checked(pr: dict, gate) -> tuple:
    """A PR that merges next: a draft never does (stuck work is published as one); else on its required checks, then
    only on GitHub's merge state CLEAN (BEHIND: its base is merged in first, then it is checked again; DIRTY: it
    conflicts; any other: GitHub hasn't worked it out, or something else blocks it)."""
    if pr["isDraft"]:
        return ("draft", pr)
    failed, waiting = gate(pr)
    if failed:
        return ("failed", pr, failed)
    if waiting:
        return ("wait", pr, waiting)
    state = pr["mergeStateStatus"]
    if state == "BEHIND":
        return ("update", pr)
    if state == "DIRTY":
        return ("failed", pr, ["a merge with its base (it conflicts)"])
    return ("merge", pr) if state == "CLEAN" else ("wait", pr, [f"GitHub's merge state ({state})"])


def mac_pin(pr: dict) -> str | None:
    """The core's commit that the head of the PR here pins (its Package.resolved)."""
    content = gh("api", f"repos/{REPO}/contents/Package.resolved?ref={pr['headRefOid']}", app=True)
    return resolved_pin(base64.b64decode(content["content"]).decode())


def ref(pr: dict) -> str:
    return f"#{pr['number']}" if pr["repo"] == REPO else f"{pr['repo']}#{pr['number']}"


def repin(pr: dict, sha: str, core: dict, ready: bool) -> None:
    """Moves the pin of the PR here to `sha` by a computed edit in fresh clones (`pin_commit`): the Core PR's head (its
    own repository's branch, `pair_refused`), or when `ready` its merge commit, which has to be on the Core repository's
    release branch that the PR here goes into. When `ready`, marks the PR ready once that pin is pushed, so that its
    checks, review included, run on it. Not when its branch moved since it was read (the push's lease is the head
    read): the next run looks again."""
    if not SHA.fullmatch(sha) or (not ready and sha != core["headRefOid"]):
        raise Stuck(f"The pin can't move to {sha}: it isn't {ref(core)}'s head.")
    mac_dir = scratch_clone(MAC, pr["headRefName"])
    if git("rev-parse", "HEAD", cwd=mac_dir) != pr["headRefOid"]:
        log(f"{ref(pr)} moved since it was read: the pin moves next time")
        return
    core_dir = scratch_clone(CORE, pr["baseRefName"])
    if ready and run([*GIT, "merge-base", "--is-ancestor", sha, f"origin/{pr['baseRefName']}"], cwd=core_dir).returncode:
        raise Stuck(f"{ref(core)}'s merge commit {sha[:7]} isn't on {CORE_REPO}'s `{pr['baseRefName']}`: the pin stays.")
    git("fetch", "-q", "origin", core["headRefName"], cwd=core_dir, check=False)  # gone once merged: on the base then
    what = "merge commit" if ready else "head"
    head = pin_commit(mac_dir, core_dir, pr["headRefOid"], sha, f"Core: the pin moves to {ref(core)}'s {what} "
                      f"({sha[:7]})")
    if not push(f"{head}:refs/heads/{pr['headRefName']}", cwd=mac_dir,
                lease=f"refs/heads/{pr['headRefName']}:{pr['headRefOid']}"):
        return
    log(f"{ref(pr)} pins {sha[:7]} now")
    if ready and pr["isDraft"]:
        set_draft(pr["id"], False)


def merge_pr(number: int, names: set[str], pr: dict) -> bool:
    """Merges a PR whose checks passed (a merge commit, in both repositories). False, said once on the issue, if GitHub
    refused."""
    title = f"Merge pull request #{pr['number']} from {pr['repo'].split('/')[0]}/{pr['headRefName']}"
    result = gh_run("api", "-X", "PUT", f"repos/{pr['repo']}/pulls/{pr['number']}/merge", "--input", "-", app=True,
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
    merge succeeds), while the issue is still as a maintainer approved it and agent:merging is the pipeline's
    (`authorised`), and only PRs the App opened for it (`not_ours`, `pair_refused`); says so on the issue once when a
    check fails (the PR still merges if it's run again and passes), a PR was closed, or isn't the pipeline's."""
    issue = gh("api", f"repos/{REPO}/issues/{number}")
    names = {label["name"] for label in issue["labels"]}
    if issue["state"] != "open" or MERGING not in names:
        return
    try:
        authorised(issue)
        finish_steps(number, names)
    except Stuck as stuck:  # this issue's PRs need a person (e.g. `pin_commit`); the next issue goes on
        log(f"#{number}: stuck: {stuck.reason}\n{stuck.details}")
        if STUCK not in names:
            comment(number, f"**Not merged yet:** {stuck.reason}\n\n{stuck.details}\n\n([run]({RUN_URL}))")
            labels(number, add=[STUCK])


def find_pair(number: int) -> tuple[dict | None, dict | None, tuple | None]:
    """The issue's PR here and the Core PR it names, or the step that refuses them ("gone", why)."""
    mac = agent_pr(number)
    if mac is None or mac["state"] != "OPEN":
        return mac, None, None
    if why := not_ours(mac, number):
        return mac, None, ("gone", f"{why}: it isn't the pipeline's to merge")
    paired = paired_core(mac["body"])
    core = pull(CORE_REPO, paired) if paired else None
    if core is not None and (why := pair_refused(core, mac)):
        return mac, core, ("gone", f"the core's PR named in #{mac['number']} isn't the pipeline's: {why}")
    return mac, core, None


def finish_steps(number: int, names: set[str]) -> None:
    for _ in range(3):  # at most: the Core PR merged, the pin moved
        mac, core, step = find_pair(number)
        step = step or next_step(core, mac, mac_pin(mac) if core else None, gate_state)
        what = step[0]
        if what == "merge":
            if merge_pr(number, names, step[1]):
                continue
        elif what == "done":
            done(number, mac)
        elif what == "gone":
            comment(number, f"**Not merged:** {step[1]}. Add the label again to start over. ([run]({RUN_URL}))")
            labels(number, add=[STUCK], remove=[MERGING])
        elif what == "draft" and STUCK not in names:
            comment(number, f"**Not merged:** {ref(step[1])} is a draft (work the build didn't finish): it doesn't merge "
                            f"while it is one. ([run]({RUN_URL}))")
            labels(number, add=[STUCK])
        elif what == "failed" and STUCK not in names:
            moved_back = "" if core is None or step[1] is core else (
                " If `make lint`'s core-pin says the pin moved back, another core change's pin landed here first: "
                "move this PR's pin to the Core repository's release head by hand.")
            comment(number, f"**Not merged yet:** {ref(step[1])}'s required checks failed: {', '.join(step[2])}. "
                            f"Fix it on the PR's branch, or run a check that failed for another reason again: the PR "
                            f"merges once they pass.{moved_back} ([run]({RUN_URL}))")
            labels(number, add=[STUCK])
        elif what == "wait":
            log(f"#{number}: {ref(step[1])} is waiting for {', '.join(step[2])}")
        elif what == "update":
            gh("api", "-X", "PUT", f"repos/{step[1]['repo']}/pulls/{step[1]['number']}/update-branch", "-f",
               f"expected_head_sha={step[1]['headRefOid']}", app=True)
            log(f"#{number}: brought {ref(step[1])} up to date with {step[1]['baseRefName']}")
        elif what == "repin":
            repin(mac, step[1], core, step[2])
        elif what == "ready":
            set_draft(step[1]["id"], False)
            log(f"#{number}: {ref(step[1])} is ready for review")
        return


def done(number: int, mac: dict) -> None:
    """A merged PR's issue: said, labelled and closed. Its branches go by the repositories' own "delete head branches"
    setting, not by name here (a branch someone pushed to since isn't the pipeline's to delete)."""
    core = paired_core(mac["body"])
    base = mac["baseRefName"]
    also = f" (the core's change: {CORE_REPO}#{core})" if core else ""
    comment(number, f"Merged into `{base}` in #{mac['number']}{also}; it ships with {base.removeprefix('release-')}.")
    labels(number, add=[DONE], remove=[MERGING, STUCK, WORKING, BUILD, FIX])
    gh("api", "-X", "PATCH", f"repos/{REPO}/issues/{number}", "-f", "state=closed", "-f", "state_reason=completed")
    log(f"#{number}: done")


def merging_issues() -> list[str]:
    """Every open agent:merging issue, a page of 100 at a time (10 pages at most)."""
    numbers = []
    for page in range(1, 11):
        found = gh("api", f"repos/{REPO}/issues?labels={MERGING}&state=open&per_page=100&page={page}") or []
        numbers += [str(issue["number"]) for issue in found if "pull_request" not in issue]
        if len(found) < 100:
            break
    return numbers


def finish_all(numbers: list[str]) -> int:
    """`finish` for the issues given, or every open agent:merging one. Exit status 1 if any failed."""
    status = 0
    for number in numbers or merging_issues():
        try:
            finish(int(number))
        except Exception:
            log(f"#{number}: {traceback.format_exc()[-3000:]}")
            status = 1
    return status


USAGE = "build ISSUE OUT [FILE] | read ISSUE FILE | report ISSUE OUT | publish ISSUE OUT | --finish [ISSUE ...]"


def main(args: list[str]) -> int:
    if args[:1] in (["publish"], ["report"], ["--finish"]):  # GitHub's machine
        os.environ.update(UBUNTU_GIT)
    if args[:1] == ["--finish"]:
        return finish_all(args[1:])
    if len(args) < 3 or not re.fullmatch(r"[0-9]+", args[1]):
        sys.exit(f"usage: {sys.argv[0]} {USAGE}")
    command, number, path = args[0], int(args[1]), Path(args[2])
    if command == "read" and len(args) == 3:
        path.write_text(json.dumps(read_issue(number)))
        return 0
    if command == "build" and len(args) in (3, 4):
        return build(number, path, json.loads(Path(args[3]).read_text()) if len(args) == 4 else None)
    if command in ("report", "publish") and len(args) == 3:
        return (report if command == "report" else publish)(number, path)
    sys.exit(f"usage: {sys.argv[0]} {USAGE}")


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
