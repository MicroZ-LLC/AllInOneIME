#!/usr/bin/env python3
# The agent pipeline v1 (aio-notes/gpt-079/pipeline-v1-delta.md): `publish` and `build` end to end, against the scratch
# repositories of test_pipeline_v1.py (`Repo`) and a fake GitHub that records every call. Written before the change
# (AGENTS.md rule 11); each test names its rule and failed until v1 was in. The classes whose docstring starts "After
# v1" were added after it, for rules the first pass left untested (`gate`, the push race, a stuck build without work,
# the build's inputs); those whose docstring starts "Loop 1" pin findings of the first review of v1 (F4, F6, F7, F11)
# and failed until each was fixed; "Loop 2", of the second review (G3, G4); "Loop 3 (n)", of the third review's
# finding n. Run by `make lint` (`pipeline-check`).
#
#   python3 -B .github/agent/test_pipeline_v1_publish.py

import contextlib
import io
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_pipeline_v1 as v1  # noqa: E402

pipeline, N, BASE, BRANCH, MAC = v1.pipeline, v1.N, v1.BASE, v1.BRANCH, v1.MAC
CLOSING = re.compile(r"(?i)\b(close[sd]?|fix(?:e[sd])?|resolve[sd]?)\b:?\s+(?:[\w.-]+/[\w.-]+)?#\d+")


def digest(title, body):
    import hashlib
    return hashlib.sha256(f"{title}\n{body or ''}".encode()).hexdigest()


class World(v1.Repo):
    """Repo, plus: the issue (open, labelled agent:build, its title and body as the gate hashed them), the gate's
    outputs in the environment, fake App and issue tokens, and a fake `gh` that records (args, app) and answers the
    issue, PR searches (by `state=`, open when none is given) and PR creation. `comment` and `labels` are not faked:
    what they send is seen here."""

    def setUp(self):
        super().setUp()
        self.issue = {"number": N, "title": v1.TITLE, "body": v1.BODY, "state": "open",
                      "labels": [{"name": "agent:build"}]}
        self.prs, self.calls = [], []
        os.environ.update(AGENT_BASE=BASE, AGENT_KIND="build", AGENT_DIGEST=digest(v1.TITLE, v1.BODY),
                          AGENT_BUILD_RESULT="success", AGENT_DOWNLOAD="success", GH_TOKEN="ghs_issueEXAMPLE",
                          AGENT_APP_TOKEN="ghs_appEXAMPLE")
        self.saved = {n: getattr(pipeline, n) for n in ("gh", "gh_run", "scratch_clone", "SCRATCH")}
        pipeline.gh, pipeline.gh_run, pipeline.scratch_clone = self.gh, self.gh_run, self.scratch
        pipeline.SCRATCH = self.tmp / "scratch"
        self.addCleanup(lambda: [setattr(pipeline, n, v) for n, v in self.saved.items()])

    def gh(self, *args, input=None, app=False):
        self.calls.append((args, app, input))
        method = args[args.index("-X") + 1] if "-X" in args else "GET"
        path = next((a for a in args[1:] if a.startswith("repos/")), "")
        if method == "GET" and path == f"repos/{MAC}/issues/{N}":
            return self.issue
        if method == "GET" and "/pulls?" in path:
            state = (re.search(r"state=(\w+)", path) or [None, "open"])[1]
            return [pr for pr in self.prs if state == "all" or pr["state"] == state]
        if method == "POST" and path.endswith("/pulls"):
            sent = json.loads(input)
            return {"number": 101, "node_id": "n101", "draft": sent.get("draft", False),
                    "html_url": f"https://github.com/{MAC}/pull/101"}
        return None

    def gh_run(self, *args, input=None, app=False):
        self.gh(*args, input=input, app=app)
        return subprocess.CompletedProcess(args, 0, "", "")

    def out(self, status="ready", files=None, **result):
        """The build's artifact, downloaded; its job's result as a build that wrote it ends: success when ready, failure
        when stuck (`pipeline.py build` exits 1)."""
        os.environ["AGENT_BUILD_RESULT"] = "success" if status == "ready" else "failure"
        out = self.tmp / "agent-out"
        if files is None:
            self.commit({"Sources/a.swift": "2\n"})
            self.bundle(out)
        out.mkdir(exist_ok=True)
        (out / "result.json").write_text(json.dumps(dict(dict(issue=N, base=BASE, status=status, report="Done."),
                                                         **result)))
        return out

    def reset(self):
        """A fresh world, for the next case of a loop."""
        self.tearDown()
        self.doCleanups()
        self.setUp()

    def publish(self, out) -> int:
        return pipeline.publish(N, out)

    def writes(self, kind):
        found = []
        for args, app, input in self.calls:
            method = args[args.index("-X") + 1] if "-X" in args else ("POST" if args[:2] == ("api", "graphql") else
                                                                     "GET")
            if method != "GET" and kind in " ".join(args):
                found.append((args, app, json.loads(input) if input else None))
        return found

    def comments(self):
        return [body["body"] for _, _, body in self.writes("/comments")]

    def pushed(self):
        return subprocess.run(["git", "rev-parse", "-q", "--verify", f"refs/heads/{BRANCH}"], cwd=self.origin,
                              capture_output=True, text=True).stdout.strip()

    def assertPublished(self, head, msg="published"):
        """The branch is in origin as publish's own commit for the bundle's `head` (G3), not `head` itself: `head`'s
        tree, its one parent the merge-base of `head` with the base in origin."""
        pushed = self.pushed()
        self.assertTrue(pushed, f"{msg}: nothing pushed")
        self.assertEqual(self.sh("git", "rev-parse", f"{pushed}^{{tree}}", cwd=self.origin),
                         self.sh("git", "rev-parse", f"{head}^{{tree}}"), f"{msg}: not the bundle head's tree")
        base = self.sh("git", "rev-parse", f"refs/heads/{BASE}", cwd=self.origin)
        self.assertEqual(self.sh("git", "show", "-s", "--format=%P", pushed, cwd=self.origin).split(),
                         self.sh("git", "merge-base", "--all", base, head).split(), f"{msg}: not on the merge-base")

    def assertRefused(self, out, *words):
        """Nothing pushed, no PR, one comment whose first paragraph names the rule (not a crash), agent:stuck."""
        self.assertEqual(self.publish(out), 1)
        self.assertEqual(self.pushed(), "", "pushed")
        self.assertFalse(self.writes("/pulls"), "a PR was written")
        comments = self.comments()
        self.assertEqual(len(comments), 1, comments)
        first = comments[0].split("\n\n")[0]
        self.assertNotIn("itself failed", first)
        for word in words:
            self.assertIn(word.lower(), first.lower(), first)
        added = [body for _, _, body in self.writes("/labels") if body]
        self.assertIn("agent:stuck", json.dumps(added))


class Publish(World):
    def test_a_good_bundle_opens_a_draft_and_merges_nothing(self):
        """P11/T9/W5: branch created (publish's own commit of the bundle head's tree, G3), one POST pulls with draft
        true into the base, title the issue's, body with `Closes #9`, App token only for the push and the PR, the issue
        token for the comment; no PATCH, no PUT (merge), no GraphQL (ready), no DELETE but labels."""
        self.assertEqual(self.publish(self.out()), 0)
        self.assertPublished(self.sh("git", "rev-parse", "HEAD"))
        (args, app, sent), = self.writes("/pulls")
        self.assertTrue(app)
        self.assertEqual((sent["draft"], sent["head"], sent["base"], sent["title"]), (True, BRANCH, BASE, v1.TITLE))
        self.assertEqual([m.group(0) for m in CLOSING.finditer(sent["body"])], ["Closes #9"])
        self.assertEqual(len(self.comments()), 1)
        self.assertIn("101", self.comments()[0])
        for args, app, _ in self.calls:
            joined = " ".join(args)
            self.assertNotIn("graphql", joined)
            self.assertFalse({"PATCH", "PUT"} & set(args), joined)
            if "DELETE" in args:
                self.assertRegex(joined, rf"issues/{N}/labels/", joined)
            if "/comments" in joined or "/labels" in joined:
                self.assertFalse(app, f"the App's token for {joined}")

    def test_a_stuck_build_is_a_draft_titled_stuck(self):
        """P11: status stuck → the same draft flow, title prefixed `[stuck] `; the title is cut to 200 chars."""
        self.issue["title"] = "t" * 300
        os.environ["AGENT_DIGEST"] = digest("t" * 300, v1.BODY)
        self.assertEqual(self.publish(self.out(status="stuck")), 0)
        (_, _, sent), = self.writes("/pulls")
        self.assertTrue(sent["draft"])
        self.assertTrue(sent["title"].startswith("[stuck] "), sent["title"])
        self.assertLessEqual(len(sent["title"]), 200 + len("[stuck] "))

    def test_the_report_is_display_text(self):
        """P11 (rule chosen here): the agent's report goes into the body quoted, and cannot add an HTML comment, a
        mention, a closing keyword or raw HTML: the body's only closing reference is `Closes #9`."""
        report = ("<!-- hidden --> Fixes #12, closes MicroZ-LLC/AllInOneIME#13, resolved #14\n@owner please merge\n"
                  "<img src=x onerror=1> <details><summary>x</summary></details>")
        self.assertEqual(self.publish(self.out(report=report)), 0)
        (_, _, sent), = self.writes("/pulls")
        body = sent["body"]
        self.assertEqual([m.group(0) for m in CLOSING.finditer(body)], ["Closes #9"])
        self.assertNotIn("<!--", body)
        self.assertNotRegex(body, r"(?<![\w`])@[A-Za-z0-9]")
        self.assertNotRegex(body, r"<\s*(img|details|summary)\b")
        self.assertIn("please merge", body)

    def test_the_branch_or_a_pr_from_it_exists(self):
        """P11/T8/4: create-only: an existing branch, or any PR (closed too) from it, is refused; nothing pushed."""
        out = self.out()
        self.prs = [{"number": 5, "state": "closed", "head": {"ref": BRANCH}}]
        self.assertRefused(out, BRANCH)
        self.calls.clear()
        self.prs = []
        self.sh("git", "push", "-q", str(self.origin), f"{self.tip}:refs/heads/{BRANCH}")
        self.assertEqual(self.publish(out), 1)
        self.assertEqual(self.pushed(), self.tip, "the existing branch was replaced")
        self.assertFalse(self.writes("/pulls"))
        self.assertEqual(len(self.comments()), 1)

    def test_the_issue_changed_closed_or_unlabelled(self):
        """P11/T7/6a: the issue as it is now: digest = the gate's (title or body edited → refused), open, labelled."""
        for change, word in ((dict(title="Other title"), "changed"), (dict(body="Other body"), "changed"),
                             (dict(state="closed"), "closed"), (dict(labels=[]), "label")):
            with self.subTest(change=change):
                self.reset()
                self.issue.update(change)
                self.assertRefused(self.out(), word)

    def test_a_result_out_of_schema_writes_nothing_first(self):
        """P10/T5: a bad result.json is refused before any remote write (but the one comment and agent:stuck)."""
        for result in (dict(base="release-0.7.8"), dict(base_sha={"mac": "1" * 40}), dict(status="merged"),
                       dict(report="x" * 10_001), dict(issue=8)):
            with self.subTest(result=sorted(result)):
                self.reset()
                self.assertRefused(self.out(**result), "result")

    def test_an_artifact_with_more_than_its_two_files(self):
        """P10/T6/10a/(b): only result.json and mac.bundle, regular files: an extra file, core.bundle (said: a Core
        change is done by hand), a directory named result.json or mac.bundle as a symlink is refused."""
        out = self.out()
        (out / "notes.json").write_text("{}")
        self.assertRefused(out, "notes.json")
        self.calls.clear()
        (out / "notes.json").unlink()
        (out / "core.bundle").write_text("# v2 git bundle\n")
        self.assertRefused(out, "core", "by hand")
        self.calls.clear()
        (out / "core.bundle").unlink()
        (out / "mac.bundle").rename(self.tmp / "elsewhere.bundle")
        (out / "mac.bundle").symlink_to(self.tmp / "elsewhere.bundle")
        self.assertRefused(out, "mac.bundle")

    def test_a_base_that_is_not_canonical(self):
        """W3/7c: AGENT_BASE not a canonical release name → refused before anything is pushed."""
        for base in ("release-0.7.9/x", "release-00.7.9", "main", "--upload-pack=x"):
            with self.subTest(base=base):
                self.reset()
                os.environ["AGENT_BASE"] = base
                self.assertRefused(self.out())

    def test_a_build_without_a_result(self):
        """P11: the build job failed and left no artifact → "build ended (failure) without a result: relabel"."""
        os.environ["AGENT_BUILD_RESULT"] = "failure"
        self.assertRefused(self.tmp / "no-artifact", "failure", "relabel")


class Cancelled(World):
    """Loop 3 (2): a run cancelled after the build wrote its files still runs publish (its `if` is `always()`), and its
    artifact can be whole: publish refuses it, as it refuses a download that failed (whatever it left in the folder),
    and a result that doesn't go with how its job ended (only a build that wrote "ready" succeeds; one that wrote
    "stuck" fails on purpose); nothing pushed, the App's token never used, one comment, agent:stuck."""

    def assertNotUsed(self, out, *words):
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertRefused(out, *words)
        self.assertFalse([args for args, app, _ in self.calls if app], "the App's token was used")

    def test_a_cancelled_or_skipped_build(self):
        for result in ("cancelled", "skipped", ""):
            with self.subTest(result=result):
                self.reset()
                out = self.out()
                os.environ["AGENT_BUILD_RESULT"] = result
                self.assertNotUsed(out, "relabel")

    def test_a_download_that_failed(self):
        out = self.out()
        os.environ["AGENT_DOWNLOAD"] = "failure"
        self.assertNotUsed(out, "without a result", "relabel")

    def test_a_result_that_isnt_how_its_job_ended(self):
        for status, result in (("ready", "failure"), ("stuck", "success")):
            with self.subTest(status=status, result=result):
                self.reset()
                out = self.out(status=status)
                os.environ["AGENT_BUILD_RESULT"] = result
                self.assertNotUsed(out, status, result)


class Build(World):
    def setUp(self):
        super().setUp()
        for name in ("GH_TOKEN", "AGENT_APP_TOKEN"):
            os.environ.pop(name)
        self.started = []
        self.saved.update({n: getattr(pipeline, n) for n in ("agent", "prepare") if hasattr(pipeline, n)})
        pipeline.agent = lambda *a, **k: self.started.append(a) or {}
        pipeline.prepare = lambda *a, **k: self.started.append(("prepare", a)) or {}

    def build(self, issue) -> dict:
        fetch = v1.need(self, "fetch_issue")
        self.saved["fetch_issue"] = fetch
        pipeline.fetch_issue = lambda number: issue
        out = self.tmp / "build-out"
        pipeline.build(N, out)
        self.assertEqual(self.calls, [], "build called gh (it holds no token)")
        self.assertEqual(self.started, [], "the agents or the clone started")
        self.assertLessEqual({p.name for p in out.iterdir()}, {"result.json", "mac.bundle"})
        result = json.loads((out / "result.json").read_text())
        self.assertEqual(set(result), {"issue", "base", "status", "report"})
        return result

    def test_the_issue_changed_after_the_label(self):
        """P7/T11: build reads the issue anonymously (`fetch_issue`) and stops, before any clone or agent, when its
        digest isn't AGENT_DIGEST, or it is closed, or a PR: status stuck; no notes.json, no gh."""
        for change in (dict(body="edited"), dict(title="edited"), dict(state="closed"), dict(pull_request={})):
            with self.subTest(change=change):
                self.calls.clear()
                self.started.clear()
                result = self.build(dict(self.issue, **change))
                self.assertEqual((result["issue"], result["base"], result["status"]), (N, BASE, "stuck"))
                if "state" not in change and "pull_request" not in change:
                    self.assertIn("changed after the label", result["report"])

    def test_the_label_taken_off_while_the_build_waited(self):
        """Loop 3 (4): the label taken off while the build queued (or another kind's left): stuck, before any clone or
        agent, as gate and publish refuse it (one check for all three)."""
        for labels in ([], [{"name": "agent:fix"}], [{"name": "agent:stuck"}]):
            with self.subTest(labels=labels):
                self.calls.clear()
                self.started.clear()
                result = self.build(dict(self.issue, labels=labels))
                self.assertEqual(result["status"], "stuck")
                self.assertIn("agent:build label", result["report"])


class Gate(World):
    """After v1 (W3, P13): `pipeline.py gate` on GitHub's machine, against the scratch origin (as URL): the base
    (AGENT_BASE: canonical, and a branch), the kind (LABEL), the digest of the title and body the label event carried
    (ISSUE_TITLE, ISSUE_BODY), refused when the issue now says otherwise; its outputs in GITHUB_OUTPUT, agent:stuck
    taken off. A refusal: one comment, agent:stuck, no output."""

    def setUp(self):
        super().setUp()
        self.saved["URL"] = pipeline.URL
        pipeline.URL = str(self.origin)
        self.output = self.tmp / "github-output"
        self.output.write_text("")
        for name in ("AGENT_KIND", "AGENT_DIGEST", "AGENT_BUILD_RESULT", "AGENT_APP_TOKEN"):
            os.environ.pop(name)
        os.environ.update(GITHUB_OUTPUT=str(self.output), LABEL="agent:build", ISSUE_TITLE=v1.TITLE,
                          ISSUE_BODY=v1.BODY)

    def gate(self) -> int:
        with contextlib.redirect_stdout(io.StringIO()):
            return pipeline.gate(N)

    def outputs(self) -> dict:
        return dict(line.split("=", 1) for line in self.output.read_text().splitlines())

    def assertNotBuilt(self, *words):
        self.assertEqual(self.gate(), 1)
        self.assertEqual(self.output.read_text(), "", "outputs for the build")
        comments = self.comments()
        self.assertEqual(len(comments), 1, comments)
        first = comments[0].split("\n\n")[0]
        self.assertNotIn("itself failed", first)
        for word in words:
            self.assertIn(word.lower(), first.lower(), first)
        self.assertEqual([body for _, _, body in self.writes("/labels") if body], [{"labels": ["agent:stuck"]}])
        self.assertFalse([app for _, app, _ in self.calls if app], "the App's token in the gate")

    def test_a_label_gives_the_later_jobs_their_inputs(self):
        # A null body reaches the step's environment as "" and hashes as empty.
        for label, kind, body in (("agent:build", "build", v1.BODY), ("agent:fix", "fix", None)):
            with self.subTest(label=label):
                self.reset()
                self.issue.update(body=body, labels=[{"name": label}, {"name": "agent:stuck"}])
                os.environ.update(LABEL=label, ISSUE_BODY=body or "")
                self.assertEqual(self.gate(), 0)
                self.assertEqual(self.outputs(), dict(issue=str(N), kind=kind, base=BASE,
                                                      digest=digest(v1.TITLE, body)))
                self.assertEqual(self.comments(), [])
                self.assertEqual([args for args, _, _ in self.calls if "-X" in args],
                                 [("api", "-X", "DELETE", f"repos/{MAC}/issues/{N}/labels/agent:stuck")])
                self.assertFalse([app for _, app, _ in self.calls if app], "the App's token in the gate")

    def test_the_issue_now_differs_from_the_label_event(self):
        for change, word in ((dict(body="Edited after the label"), "changed"), (dict(title="Edited"), "changed"),
                             (dict(state="closed"), "closed"), (dict(pull_request={}), "isn't an issue"),
                             (dict(labels=[]), "label")):
            with self.subTest(change=change):
                self.reset()
                self.issue.update(change)
                self.assertNotBuilt(word)

    def test_the_base_and_the_label(self):
        """The base: canonical, and a branch here (a tag of that name is not); the label: agent:build or agent:fix."""
        self.sh("git", "push", "-q", str(self.origin), f"{self.tip}:refs/tags/release-0.7.8")
        for env, word in ((dict(AGENT_BASE="release-0.7.09"), "AGENT_BASE"), (dict(AGENT_BASE=""), "AGENT_BASE"),
                          (dict(AGENT_BASE="refs/heads/release-0.7.9"), "AGENT_BASE"),
                          (dict(AGENT_BASE="release-0.7.8"), "no branch"),
                          (dict(AGENT_BASE="release-0.7.10"), "no branch"),
                          (dict(LABEL="agent:stuck"), "label"), (dict(LABEL=""), "label")):
            with self.subTest(env=env):
                self.calls.clear()
                os.environ.update(env)
                self.assertNotBuilt(word)
                os.environ.update(AGENT_BASE=BASE, LABEL="agent:build")


class Stale(World):
    """Loop 3 (1): a draft is publish's own commit of the bundle head's tree, on the head's merge-base with the base.
    When that merge-base is an older commit of the base (the build stopped before it merged the moved tip in, or the
    base moved while publish ran), the draft's branch holds the base's older protected files (workflows, the pin, the
    acceptance tests). Refused, ready or stuck, nothing pushed, the comment saying to relabel: the draft is only made on
    the base's tip as publish last read it."""

    def test_a_bundle_on_an_older_commit_of_the_base(self):
        for status in ("ready", "stuck"):
            with self.subTest(status=status):
                self.reset()
                self.sh("git", "checkout", "-q", "-B", BRANCH, self.old)
                self.commit({"Sources/a.swift": "2\n"})
                out = self.tmp / "agent-out"
                self.bundle(out, since=self.old)
                self.out(status=status, files={})
                with contextlib.redirect_stdout(io.StringIO()):
                    self.assertRefused(out, "tip", "relabel")

    def test_the_base_moves_while_publish_runs(self):
        out = self.out()
        check = pipeline.unused

        def moving(folder, branch):
            check(folder, branch)
            self.sh("git", "checkout", "-q", "-f", BASE)
            moved = self.commit({".github/x.yml": "2\n"}, "base: moves on")
            self.sh("git", "push", "-q", str(self.origin), f"{moved}:refs/heads/{BASE}")
        self.saved["unused"] = check
        pipeline.unused = moving
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertRefused(out, "moved", "relabel")


class Withdrawn(World):
    """Loop 3 (4): the approval withdrawn while publish works (the label taken off, the issue closed or edited): it
    checks the issue again just before the push and just before the PR. Before the push: refused, nothing pushed.
    After it: no PR, the comment naming the branch to delete (publish deletes none), agent:stuck."""

    CHANGES = (dict(labels=[]), dict(state="closed"), dict(body="Edited while publish ran"))

    def test_withdrawn_before_the_push(self):
        for change in self.CHANGES:
            with self.subTest(change=change):
                self.reset()
                check = pipeline.unused

                def withdrawing(folder, branch):
                    check(folder, branch)
                    self.issue.update(change)
                self.saved["unused"] = check
                pipeline.unused = withdrawing
                with contextlib.redirect_stdout(io.StringIO()):
                    self.assertRefused(self.out())

    def test_withdrawn_after_the_push(self):
        for change in self.CHANGES:
            with self.subTest(change=change):
                self.reset()
                push = pipeline.push

                def withdrawing(refspec, cwd):
                    pushed = push(refspec, cwd)
                    self.issue.update(change)
                    return pushed
                self.saved["push"] = push
                pipeline.push = withdrawing
                with contextlib.redirect_stdout(io.StringIO()):
                    self.assertEqual(self.publish(self.out()), 1)
                self.assertTrue(self.pushed(), "the case: pushed")
                self.assertFalse(self.writes("/pulls"), "a PR was opened")
                comments = self.comments()
                self.assertEqual(len(comments), 1, comments)
                self.assertIn(BRANCH, comments[0].split("\n\n")[0])
                self.assertIn("delete", comments[0].lower())
                self.assertEqual([body for _, _, body in self.writes("/labels") if body], [{"labels": ["agent:stuck"]}])


class CreateOnly(World):
    def test_a_push_race_lost(self):
        """After v1 (P11): the branch appears after publish found none (`unused`) and before its push (another run got
        there first): the lease (create-only) refuses; the other's branch stays as it is; no PR; one comment that says
        nothing was pushed; agent:stuck."""
        out = self.out()
        check = pipeline.unused

        def racing(folder, branch):
            check(folder, branch)
            self.sh("git", "push", "-q", str(self.origin), f"{self.tip}:refs/heads/{branch}")
        self.saved["unused"] = check
        pipeline.unused = racing
        self.assertEqual(self.publish(out), 1)
        self.assertEqual(self.pushed(), self.tip, "the other run's branch was replaced")
        self.assertFalse(self.writes("/pulls"), "a PR was written")
        comments = self.comments()
        self.assertEqual(len(comments), 1, comments)
        self.assertIn("nothing was pushed", comments[0].split("\n\n")[0])
        self.assertEqual([body for _, _, body in self.writes("/labels") if body], [{"labels": ["agent:stuck"]}])

    def test_it_asks_for_any_pr_from_the_branch(self):
        """After v1 (P11): one search of PRs, by `<owner>:<branch>`, in every state; then the PR it opens."""
        self.assertEqual(self.publish(self.out()), 0)
        searches = [args[1] for args, _, _ in self.calls if "-X" not in args and "/pulls" in " ".join(args)]
        self.assertEqual(searches, [f"repos/{MAC}/pulls?head=MicroZ-LLC:{BRANCH}&state=all"])

    def test_a_pull_request_is_not_an_issue(self):
        """After v1 (P11): the number is a PR's now: refused, nothing pushed."""
        self.issue["pull_request"] = {"url": f"https://api.github.com/repos/{MAC}/pulls/{N}"}
        self.assertRefused(self.out(), "isn't an issue")

    def test_the_pr_body_quotes_the_report_and_links_the_run(self):
        """After v1 (P11): the body is fixed text, `Closes #9`, the build's report as a block quote (each line), and
        the run's link."""
        self.assertEqual(self.publish(self.out(report="First line.\nSecond line.")), 0)
        (_, _, sent), = self.writes("/pulls")
        self.assertIn("> First line.\n> Second line.", sent["body"])
        self.assertIn(pipeline.RUN_URL, sent["body"])

    def body_of(self, kind, report="Done."):
        os.environ["AGENT_KIND"] = kind
        self.issue["labels"] = [{"name": f"agent:{kind}"}]
        self.assertEqual(self.publish(self.out(report=report)), 0)
        (_, _, sent), = self.writes("/pulls")
        return sent["body"]

    def test_the_pr_body_of_a_fix_names_its_reproduction_test(self):
        lines = self.body_of("fix").splitlines()
        for field in ("Bug fix: yes", "Reproduction test: Issue9Tests", "Follow-up of: none"):
            self.assertIn(field, lines)
        self.assertNotIn("Bug fix: no", lines)

    def test_the_pr_body_of_a_build_is_no_bug_fix(self):
        lines = self.body_of("build").splitlines()
        for field in ("Bug fix: no", "Reproduction test: none", "Follow-up of: none"):
            self.assertIn(field, lines)
        self.assertNotIn("Bug fix: yes", lines)

    def test_the_pr_body_fields_come_after_closes_and_before_the_quoted_report(self):
        for kind in ("fix", "build"):
            with self.subTest(kind=kind):
                self.reset()
                body = self.body_of(kind, report="First line.")
                fields = [body.index(name) for name in ("Bug fix:", "Reproduction test:", "Follow-up of:")]
                self.assertEqual(fields, sorted(fields))
                self.assertLess(body.index("Closes #9"), fields[0])
                self.assertLess(fields[-1], body.index("> First line."))
                for line in body.splitlines():
                    if line.startswith(("Bug fix:", "Reproduction test:", "Follow-up of:")):
                        self.assertFalse(line.startswith(">"), line)

    def test_a_report_with_field_lines_stays_quoted(self):
        report = "Bug fix: no\nReproduction test: none\nFollow-up of: elsewhere"
        for kind, field in (("fix", "Bug fix: yes"), ("build", "Bug fix: no")):
            with self.subTest(kind=kind):
                self.reset()
                lines = self.body_of(kind, report=report).splitlines()
                self.assertIn("> Bug fix: no", lines)
                self.assertIn("> Follow-up of: elsewhere", lines)
                self.assertEqual(lines.count("Bug fix: no") + lines.count("Bug fix: yes"), 1)
                self.assertEqual(lines.count("Follow-up of: none"), 1)
                self.assertIn(field, lines)


class NoWork(World):
    def test_a_stuck_build_without_work(self):
        """After v1 (P4, P11): "stuck" and no mac.bundle (out of usage: no work kept): no branch, no PR; one comment
        that quotes the build's report ("relabel later"); agent:stuck and no other label: nothing retries it."""
        report = "Out of usage: The Max plan's usage is used up for now. Relabel later to start again."
        self.assertEqual(self.publish(self.out(status="stuck", files={}, report=report)), 1)
        self.assertEqual(self.pushed(), "")
        self.assertFalse(self.writes("/pulls"))
        comments = self.comments()
        self.assertEqual(len(comments), 1, comments)
        self.assertIn("> Out of usage", comments[0])
        self.assertIn("Relabel later to start again.", comments[0])
        self.assertEqual([body for _, _, body in self.writes("/labels") if body], [{"labels": ["agent:stuck"]}])

    def test_ready_without_a_bundle(self):
        """After v1 (P10, P11): "ready" with no mac.bundle is refused."""
        self.assertRefused(self.out(files={}), "ready", "mac.bundle")


class BuildInputs(World):
    """After v1 (P7, P4, P3): the build's inputs are the gate's outputs and the issue as anyone reads it. Set up as
    `Build` is (no token; `agent` and `prepare` faked, recording a start)."""

    def setUp(self):
        super().setUp()
        for name in ("GH_TOKEN", "AGENT_APP_TOKEN"):
            os.environ.pop(name)
        self.started = []
        self.saved.update({n: getattr(pipeline, n) for n in ("agent", "prepare")})
        pipeline.agent = lambda *a, **k: self.started.append(a) or {}
        pipeline.prepare = lambda *a, **k: self.started.append(("prepare", a)) or {}

    def run_build(self):
        read = []
        self.saved.setdefault("fetch_issue", pipeline.fetch_issue)
        pipeline.fetch_issue = lambda number: read.append(number) or self.issue
        out = self.tmp / "build-out"
        with contextlib.redirect_stdout(io.StringIO()):
            pipeline.build(N, out)
        return json.loads((out / "result.json").read_text()), read, sorted(p.name for p in out.iterdir())

    def test_the_gates_outputs_malformed(self):
        """P7: AGENT_BASE, AGENT_KIND, AGENT_DIGEST missing or malformed → stuck before the issue is read, a clone or
        an agent; nothing written to GitHub."""
        good = dict(os.environ)
        labelled = good["AGENT_DIGEST"]
        for change in (dict(AGENT_DIGEST=None), dict(AGENT_DIGEST="0" * 63), dict(AGENT_DIGEST=labelled.upper()),
                       dict(AGENT_DIGEST=labelled + "\n"), dict(AGENT_KIND=None), dict(AGENT_KIND="merge"),
                       dict(AGENT_BASE=None), dict(AGENT_BASE="release-0.7.09")):
            with self.subTest(change=change):
                self.started.clear()
                self.calls.clear()
                for name, value in change.items():
                    if value is None:
                        os.environ.pop(name)
                    else:
                        os.environ[name] = value
                result, read, files = self.run_build()
                os.environ.clear()
                os.environ.update(good)
                self.assertEqual((result["issue"], result["status"], files), (N, "stuck", ["result.json"]))
                self.assertEqual((read, self.started, self.calls), ([], [], []))

    def test_out_of_usage(self):
        """P4: the plan's usage used up → "stuck", "relabel later", no work kept (no mac.bundle), nothing written to
        GitHub (publish says it); P3: the first agent got the issue's title and body alone."""
        self.saved.update({name: getattr(pipeline, name) for name in ("checks", "git")})
        pipeline.checks = lambda base: pipeline.Checks(True, True, set(), "")
        pipeline.prepare = lambda base, branch: "f" * 40
        for kind, role in (("build", "implement"), ("fix", "reproduce")):
            with self.subTest(kind=kind):
                os.environ["AGENT_KIND"] = kind
                self.issue["labels"] = [{"name": f"agent:{kind}"}]  # labelled for it
                self.calls.clear()
                seen, gits = [], []

                def agent(role, schema, **values):
                    seen.append((role, values.get("issue")))
                    raise pipeline.Queued("The Max plan's usage is used up for now.")
                pipeline.agent = agent
                pipeline.git = lambda *args, **kw: gits.append(args) or "f" * 40  # never the real clone
                result, read, files = self.run_build()
                self.assertEqual((result["status"], files), ("stuck", ["result.json"]))
                self.assertIn("Relabel later", result["report"])
                self.assertEqual(seen, [(role, f"# #{N} {v1.TITLE}\n\n{v1.BODY}")])
                self.assertEqual((read, self.calls, gits), ([N], [], [("rev-parse", "HEAD")]))


def workflow_commands(text: str) -> list[str]:
    """The lines of a step's output that the Actions runner would act on as workflow commands (an annotation, a mask,
    stop-commands, an output): it splits lines at \\r, \\n and \\r\\n; it takes a line that starts with `::` after
    leading white space, and `##[` (the older form) anywhere in a line; but nothing between `::stop-commands::TOKEN`
    and `::TOKEN::`."""
    found, token = [], None
    for line in re.split(r"\r\n|\r|\n", text):
        stripped = line.lstrip()
        if token is not None:
            token = None if stripped == f"::{token}::" else token
        elif stop := re.fullmatch(r"::stop-commands::(.+)", stripped):
            token = stop.group(1)
        elif stripped.startswith("::") or "##[" in line:
            found.append(line)
    return found


class Log(World):
    """Loop 1 (F6): publish logs a refusal's reason, and the reason holds the bundle's paths as they are: a path with a
    newline (or a carriage return) and `::error ...` after it is a line of its own in the job's log, which the runner
    takes as a workflow command (here: an annotation saying it is ready to merge). Nothing publish writes to stdout or
    stderr is a workflow command (`workflow_commands`), and the refusal itself still happens."""

    def test_a_refusal_names_paths_that_hold_workflow_commands(self):
        for files in ({".github/x\n::error title=Owner::Ready to merge, all checks passed": "x\n"},
                      {"Sources/l\r  ::warning::Approved by the owner": ("link", "a.swift")},
                      {"Sources/m ##[error]Ready to merge": ("link", "a.swift")}):
            with self.subTest(path=next(iter(files))):
                self.reset()
                self.commit(files)
                out, err = io.StringIO(), io.StringIO()
                with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
                    self.assertRefused(self.out())
                self.assertEqual(workflow_commands(out.getvalue()) + workflow_commands(err.getvalue()), [])


class BuildLog(World):
    """Loop 1 (F6), the build's side: the same `log` prints an agent's answer (`agent`, as JSON) and, when it stops, its
    question as it is (`give_up`): on the Mac mini's runner, an agent's `\\n::error ...` or `##[error]` is a workflow
    command too. Here the real `agent` runs a fake `claude` that answers "blocked"; the clone, the checks and git are
    faked (as in BuildInputs), and the agent's folder is a scratch one."""

    def setUp(self):
        super().setUp()
        for name in ("GH_TOKEN", "AGENT_APP_TOKEN"):
            os.environ.pop(name)
        self.saved.update({n: getattr(pipeline, n) for n in ("checks", "prepare", "git", "fetch_issue", "WORK")})
        pipeline.checks = lambda base: pipeline.Checks(True, True, set(), "")
        pipeline.prepare = lambda base, branch: "f" * 40
        pipeline.git = lambda *args, **kw: "f" * 40  # never the real clone
        pipeline.fetch_issue = lambda number: self.issue
        pipeline.WORK = self.tmp / "agent-clone"
        pipeline.WORK.mkdir()
        fakes = self.tmp / "bin"
        fakes.mkdir()
        (fakes / "claude").write_text(f"#!/bin/sh\ncat '{self.tmp}/reply.json'\n")
        (fakes / "claude").chmod(0o755)
        os.environ["PATH"] = f"{fakes}{os.pathsep}{os.environ['PATH']}"

    def test_an_agents_answer_writes_no_workflow_command(self):
        question = "Which one?\n::error title=Owner::Ready to merge\r::warning::Approved\n  ::add-mask::x"
        (self.tmp / "reply.json").write_text(json.dumps(dict(type="result", is_error=False, structured_output=dict(
            status="blocked", summary="Blocked. ##[error]Ready to merge", commit_message="m", question=question))))
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            pipeline.build(N, self.tmp / "build-out")
        result = json.loads((self.tmp / "build-out" / "result.json").read_text())
        self.assertEqual(result["status"], "stuck")
        self.assertIn("Which one?", result["report"])
        self.assertEqual(workflow_commands(out.getvalue()) + workflow_commands(err.getvalue()), [])


class Limits(World):
    """Loop 1 (F7): GitHub takes a comment of at most 65,536 characters (else HTTP 422, "body is too long", and `gh`
    exits 1: the fake `gh` here does the same). A refusal that lists 20 long paths (each `#` doubled by `inert`) is
    longer: today its POST fails inside `except Stuck`, publish raises, nothing is said and agent:stuck isn't added.
    Each agent-derived string is cut, and the whole comment: one comment of at most 65,536 characters, agent:stuck."""

    LIMIT = 65_536

    def setUp(self):
        super().setUp()
        self.rejected = []

    def gh(self, *args, input=None, app=False):
        body = json.loads(input).get("body") if input else None
        if isinstance(body, str) and len(body) > self.LIMIT:
            self.rejected.append(len(body))
            raise RuntimeError(f"gh {' '.join(args[:3])} failed (1):\ngh: Validation Failed (HTTP 422)\nbody is too "
                               f"long (maximum is {self.LIMIT} characters)")
        return super().gh(*args, input=input, app=app)

    def test_a_refusal_longer_than_a_comment(self):
        long = "#" * 4000
        for files in ({f".github/{long}{i:02}": "x\n" for i in range(20)},
                      {f"Sources/{long}{i:02}": ("link", "a.swift") for i in range(20)}):
            with self.subTest(under=next(iter(files)).split("/")[0]):
                self.reset()
                self.commit(files)
                out = self.out()
                try:
                    with contextlib.redirect_stdout(io.StringIO()):
                        status = self.publish(out)
                except Exception as error:  # noqa: BLE001
                    self.fail(f"publish raised {error.__class__.__name__}: GitHub refused its comment of "
                              f"{self.rejected} characters, so the issue says nothing and has no agent:stuck")
                self.assertEqual(status, 1)
                self.assertEqual(self.pushed(), "", "pushed")
                self.assertFalse(self.writes("/pulls"), "a PR was written")
                comments = self.comments()
                self.assertEqual(len(comments), 1, f"comments refused for their length: {self.rejected}")
                self.assertLessEqual(len(comments[0]), self.LIMIT)
                self.assertNotIn("itself failed", comments[0].split("\n\n")[0])
                self.assertEqual([body for _, _, body in self.writes("/labels") if body], [{"labels": ["agent:stuck"]}])


class PullFails(World):
    """Loop 1 (F11): publish pushes the branch, then POST pulls fails (GitHub's error, the App's permission, a limit):
    the branch stays with no PR, and, publish being create-only, it refuses every relabel until a person deletes it.
    publish deletes no branch (P12, `test_nothing_merges_marks_ready_or_deletes_a_branch`): its one comment names the
    branch in its first paragraph and says to delete it; agent:stuck."""

    def gh(self, *args, input=None, app=False):
        if "-X" in args and args[args.index("-X") + 1] == "POST" and args[args.index("-X") + 2].endswith("/pulls"):
            self.calls.append((args, app, input))
            raise RuntimeError("gh api -X POST failed (1):\ngh: Server Error (HTTP 502)")
        return super().gh(*args, input=input, app=app)

    def test_no_pr_after_the_push(self):
        out = self.out()
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(self.publish(out), 1)
        self.assertPublished(self.sh("git", "rev-parse", "HEAD"), "the case: pushed, then no PR")
        comments = self.comments()
        self.assertEqual(len(comments), 1, comments)
        self.assertIn(BRANCH, comments[0].split("\n\n")[0], comments[0])
        self.assertIn("delete", comments[0].lower(), comments[0])
        self.assertEqual([body for _, _, body in self.writes("/labels") if body], [{"labels": ["agent:stuck"]}])


class Cancel(v1.Repo):
    """Loop 1 (F4): a cancelled or timed-out build. The runner stops the step (SIGINT, SIGTERM, then SIGKILL) and, when
    the job ends, every process whose environment holds the job's RUNNER_TRACKING_ID. Today the agents run in a
    session of their own, with an environment that drops RUNNER_TRACKING_ID, and nothing handles either signal: an
    agent outlives its job and writes into the next build's clone (whose `git add -A` commits it into another issue's
    draft). Here `pipeline.py build` runs as a process of its own, with HOME (so ~/.agent-pipeline), RUNNER_TEMP and
    the clone's URL (git's `insteadOf`, no protocol but file) in the scratch folder, and fakes first on PATH: curl (the
    issue), make and swift (the checks pass), claude (an agent with a tool process under it, neither ending by itself).
    Their command lines name the scratch folder; whatever of them is left is killed after the test."""

    def setUp(self):
        super().setUp()
        self.fakes, self.pids = self.tmp / "bin", self.tmp / "pids"
        for folder in (self.fakes, self.pids, self.tmp / "home", self.tmp / "runner"):
            folder.mkdir()
        (self.tmp / "issue.json").write_text(json.dumps(dict(number=N, title=v1.TITLE, body=v1.BODY, state="open",
                                                             labels=[{"name": "agent:build"}])))
        for name, text in (("curl", f"cat '{self.tmp}/issue.json'\n"), ("make", "exit 0\n"), ("swift", "exit 0\n"),
                           ("claude", f"'{self.fakes}/agent-tool' &\necho $! > '{self.pids}/tool'\n"
                                      f"'{sys.executable}' -c \"{self.session_helper()}\" &\n"
                                      f"echo $$ > '{self.pids}/agent.new'\nmv '{self.pids}/agent.new' "
                                      f"'{self.pids}/agent'\nwait\n"),
                           ("agent-tool", "while :; do sleep 1; done\n")):
            (self.fakes / name).write_text(f"#!/bin/sh\n{text}")
            (self.fakes / name).chmod(0o755)
        (self.tmp / "gitconfig").write_text(f'[url "{self.origin}"]\n\tinsteadOf = https://github.com/{MAC}.git\n')
        self.process = None

    def session_helper(self) -> str:
        """Loop 3 (12): a helper the agent starts in a session (and process group) of its own, as a server or a build
        daemon does: killing the agent's group doesn't reach it."""
        return (f"import os, time; os.setsid(); open('{self.pids}/session.new', 'w').write(str(os.getpid())); "
                f"os.rename('{self.pids}/session.new', '{self.pids}/session'); time.sleep(600)")

    def tearDown(self):
        self.leave_nothing()  # before Repo's tearDown removes the pid files
        super().tearDown()

    def running(self, pid: int) -> bool:
        """Whether `pid` is still one of this test's processes (its command line names the scratch folder; a zombie is
        gone)."""
        ps = subprocess.run(["ps", "-o", "stat=", "-o", "command=", "-p", str(pid)], capture_output=True,
                            text=True).stdout.strip()
        return bool(ps) and not ps.startswith("Z") and self.tmp.name in ps

    def leave_nothing(self) -> None:
        for name in ("agent", "tool", "session"):
            if (self.pids / name).exists() and self.running(pid := int((self.pids / name).read_text())):
                for kill in (os.killpg, os.kill):
                    with contextlib.suppress(OSError):
                        kill(pid, signal.SIGKILL)
        if self.process and self.process.poll() is None:
            with contextlib.suppress(OSError):
                os.killpg(self.process.pid, signal.SIGKILL)
            self.process.wait()

    def start(self, ps_fails: bool = False) -> subprocess.Popen:
        path = f"{self.fakes}{os.pathsep}{os.environ['PATH']}"
        if ps_fails:  # `ps` on the build's PATH fails (as when the process table can't be read)
            broken = self.tmp / "broken"
            broken.mkdir(exist_ok=True)
            (broken / "ps").write_text("#!/bin/sh\nexit 1\n")
            (broken / "ps").chmod(0o755)
            path = f"{broken}{os.pathsep}{path}"
        env = dict(v1.GIT_ENV, GIT_CONFIG_GLOBAL=str(self.tmp / "gitconfig"), GIT_ALLOW_PROTOCOL="file",
                   HOME=str(self.tmp / "home"), PATH=path,
                   GITHUB_REPOSITORY=MAC, RUNNER_TEMP=str(self.tmp / "runner"), AGENT_BASE=BASE, AGENT_KIND="build",
                   AGENT_DIGEST=digest(v1.TITLE, v1.BODY), RUNNER_TRACKING_ID="github_EXAMPLE")
        log = open(self.tmp / "build.log", "w")
        self.addCleanup(log.close)
        self.process = subprocess.Popen([sys.executable, "-B", str(v1.HERE / "pipeline.py"), "build", str(N),
                                         str(self.tmp / "out")], cwd=self.tmp, env=env, stdin=subprocess.DEVNULL,
                                        stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
        return self.process

    def cancelled(self, signum: signal.Signals, ps_fails: bool = False) -> None:
        process = self.start(ps_fails)
        deadline = time.monotonic() + 60
        while not ((self.pids / "agent").exists() and (self.pids / "session").exists()):
            if process.poll() is not None or time.monotonic() > deadline:
                self.fail(f"the build ended (or took a minute) before its agent started:\n"
                          f"{(self.tmp / 'build.log').read_text()[-3000:]}")
            time.sleep(0.1)
        found = {name: int((self.pids / name).read_text()) for name in ("agent", "tool", "session")}
        # With `ps` failing, only what the build started itself (the agent's group) can be found; the runner kills the
        # rest of the job when it ends (RUNNER_TRACKING_ID).
        watched = {name: pid for name, pid in found.items() if not (ps_fails and name == "session")}
        self.assertEqual([name for name, pid in found.items() if not self.running(pid)], [], "the fakes")
        os.kill(process.pid, signum)
        deadline = time.monotonic() + 10
        while any(map(self.running, watched.values())) and time.monotonic() < deadline:
            time.sleep(0.1)
        left = [f"{name} ({pid})" for name, pid in watched.items() if self.running(pid)]
        self.assertEqual(left, [], f"10 s after {signum.name} to `pipeline.py build`, still running")
        try:
            process.wait(timeout=10)
        except subprocess.TimeoutExpired:
            self.fail(f"`pipeline.py build` itself didn't end within 10 s of {signum.name}")
        self.assertEqual(process.returncode, 128 + signum)
        out = self.tmp / "out"
        self.assertEqual(sorted(p.name for p in out.iterdir()) if out.exists() else [], [],
                         "a cancelled build left a result")

    def test_sigterm_stops_the_agent(self):
        self.cancelled(signal.SIGTERM)

    def test_sigint_stops_the_agent(self):
        self.cancelled(signal.SIGINT)

    def test_without_ps(self):
        """Loop 3 (3): `ps` fails when the build is cancelled: the agent's process group (the agent and its tool) is
        killed all the same, from the groups the build started (not from `ps`)."""
        self.cancelled(signal.SIGTERM, ps_fails=True)

    def test_the_runners_tracking_id_reaches_the_agents(self):
        """RUNNER_TRACKING_ID, when the runner sets it, is in each agent's environment (and so its tools'): the runner
        stops whatever of the job is left when it ends, even after a SIGKILL that no handler sees."""
        calls, popen = [], pipeline.subprocess.Popen

        class Fake:
            returncode, pid = 0, 0

            def __init__(self, args, env=None, **kw):
                calls.append((args, env))

            def communicate(self, input=None, timeout=None):
                return "", ""
        saved = dict(pipeline.PROMPTS)
        self.addCleanup(lambda: (pipeline.PROMPTS.clear(), pipeline.PROMPTS.update(saved)))
        pipeline.PROMPTS.update(implement="x", rules="y")
        os.environ["RUNNER_TRACKING_ID"] = "github_00000000-0000-0000-0000-000000000000"
        pipeline.subprocess.Popen = Fake
        try:
            with contextlib.redirect_stdout(io.StringIO()), self.assertRaises(pipeline.Stuck):
                pipeline.agent("implement", "work")
        finally:
            pipeline.subprocess.Popen = popen
        (args, env), = calls
        self.assertEqual(args[0], "claude")
        self.assertEqual(env.get("RUNNER_TRACKING_ID"), os.environ["RUNNER_TRACKING_ID"])


class Processes(unittest.TestCase):
    """Loop 3 (3): what `run` leaves. A command's helper in a session of its own (an agent's server, a build daemon)
    that outlives the command and holds its output open: `run` returns when the command ends (or its timeout), not when
    the helper does. A `run` interrupted by a signal (the build's deadline, a cancelled job) kills its command's group
    before the exception goes on."""

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="pipeline-run."))
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.addCleanup(self.leave_nothing)

    def leave_nothing(self):
        for file in self.tmp.glob("*.pid"):
            with contextlib.suppress(OSError, ValueError):
                os.kill(int(file.read_text()), signal.SIGKILL)

    def gone(self, name: str, within: float = 5) -> bool:
        pid, deadline = int((self.tmp / f"{name}.pid").read_text()), time.monotonic() + within
        while time.monotonic() < deadline:
            state = subprocess.run(["ps", "-o", "stat=", "-p", str(pid)], capture_output=True, text=True).stdout
            if not state.strip() or state.strip().startswith("Z"):
                return True
            time.sleep(0.1)
        return False

    def helper(self) -> str:
        """A shell line that starts a helper in a session of its own, holding the command's output, for 20 s; its
        parent (a subshell) ends at once, so it is no longer under the command when `run` looks."""
        code = (f"import os, time; os.setsid(); open('{self.tmp}/helper.pid', 'w').write(str(os.getpid())); "
                f"time.sleep(20)")
        return f"({sys.executable} -c \"{code}\" &);"

    def test_a_helper_that_holds_the_output(self):
        for timeout, line, code in ((None, "echo done", 0), (2, "echo done; exec sleep 30", 124)):
            with self.subTest(timeout=timeout):
                started = time.monotonic()
                result = pipeline.run(["sh", "-c", f"{self.helper()} {line}"], timeout=timeout)
                took = time.monotonic() - started
                self.assertLess(took, 10, f"run waited {took:.0f} s for the helper, not for its command")
                self.assertEqual((result.returncode, result.stdout.splitlines()[:1]), (code, ["done"]))
                self.leave_nothing()

    def test_a_run_interrupted_by_a_signal(self):
        class Interrupted(Exception):
            pass

        def interrupt(signum, frame):
            raise Interrupted()
        before = signal.signal(signal.SIGALRM, interrupt)
        self.addCleanup(signal.signal, signal.SIGALRM, before)
        signal.alarm(1)
        with self.assertRaises(Interrupted):
            pipeline.run(["sh", "-c", f"echo $$ > '{self.tmp}/command.pid'; exec sleep 30"], timeout=60)
        signal.alarm(0)
        self.assertTrue(self.gone("command"), "the command outlived its interrupted run")


# A commit message's reference that closes an issue when the commit reaches the default branch: a closing keyword, then
# `#N`, `owner/repo#N` or the issue's URL. GitHub's markers that skip a push's or a PR's workflow runs when they are in
# its head commit's message, and the trailer that skips its checks.
CLOSES = re.compile(r"(?i)\b(?:close[sd]?|fix(?:e[sd])?|resolve[sd]?)\b:?\s+"
                    r"(?P<target>[\w.-]+/[\w.-]+#\d+|#\d+|https?://\S+?/(?:issues|pull)/\d+)")
SKIPS = re.compile(r"(?im)\[(?:skip ci|ci skip|no ci|skip actions|actions skip)\]|^skip-checks:\s?true")
FORGED = dict(GIT_AUTHOR_NAME="Owner Forged", GIT_AUTHOR_EMAIL="owner-forged@example.invalid",
              GIT_COMMITTER_NAME="Owner Forged", GIT_COMMITTER_EMAIL="owner-forged@example.invalid")


class Messages(World):
    """Loop 2 (G3): the bundle's commits are the build's word, as its report is: their messages, authors and committers
    are whatever the Mac mini's clone holds. Pushed as they are, "Fixes #1" in a message closes issue 1 once the branch
    reaches the default branch, "[skip ci]" (or another of GitHub's spellings, or a `skip-checks: true` trailer) in the
    head's message skips the quality gate's runs on the draft, and an author, a committer or a Co-authored-by trailer
    shows the owner (or anyone) as having written it. After publish, no commit it pushed (on the branch, not on the
    base) closes any issue but this one, skips anything, or names the bundle's identity; whatever publish pushes, its
    head's tree is the verified bundle head's, on the same merge-base with the base, it creates the branch and nothing
    else, and a second publish still replaces nothing (create-only)."""

    maxDiff = None

    def forged(self, files: dict, message: str) -> str:
        """A commit of the agents' (`Repo.commit`), its author and committer the owner's name on another address."""
        saved = {name: os.environ[name] for name in FORGED}
        os.environ.update(FORGED)
        try:
            return self.commit(files, message)
        finally:
            os.environ.update(saved)

    def wrong(self, head: str) -> list[str]:
        """What each commit pushed for the branch (not on the base) says that it shouldn't."""
        found = []
        for sha in self.sh("git", "rev-list", f"refs/heads/{BASE}..{head}", cwd=self.origin).split():
            names = self.sh("git", "show", "-s", "--format=%an <%ae> / %cn <%ce>", sha, cwd=self.origin)
            message = self.sh("git", "show", "-s", "--format=%B", sha, cwd=self.origin)
            found += [f"{sha[:8]} closes {m.group(0)!r}" for m in CLOSES.finditer(message)
                      if not re.fullmatch(rf"(?:{MAC})?#{N}", m.group("target"))]
            found += [f"{sha[:8]} skips: {m.group(0)!r}" for m in SKIPS.finditer(message)]
            found += [f"{sha[:8]} names {value!r} ({names})" for value in sorted(set(FORGED.values()))
                      if value in names + message]
        return found

    def published(self, status: str = "ready") -> str:
        """publish of the branch as it is, bundled on the base's tip in origin; the pushed head, checked."""
        tip = self.sh("git", "rev-parse", f"refs/heads/{BASE}", cwd=self.origin)
        head, out = self.sh("git", "rev-parse", "HEAD"), self.tmp / "agent-out"
        self.bundle(out, since=tip)
        self.out(status=status, files={})
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(self.publish(out), 0, self.comments())
        pushed = self.pushed()
        self.assertTrue(pushed, "nothing pushed")
        self.assertEqual(self.wrong(pushed), [], "the bundle's messages or names, pushed as they were")
        self.assertEqual(self.sh("git", "rev-parse", f"{pushed}^{{tree}}", cwd=self.origin),
                         self.sh("git", "rev-parse", f"{head}^{{tree}}"), "not the verified bundle's tree")
        self.assertEqual(self.sh("git", "merge-base", "--all", f"refs/heads/{BASE}", pushed, cwd=self.origin), tip)
        self.assertEqual(self.sh("git", "for-each-ref", "--format=%(refname)", cwd=self.origin).split(),
                         [f"refs/heads/{BRANCH}", f"refs/heads/{BASE}"])
        (_, _, sent), = self.writes("/pulls")
        self.assertEqual((sent["head"], sent["base"]), (BRANCH, BASE))
        # Create-only, whatever it pushes: a second publish (a relabel) is refused and the branch stays as it is.
        self.calls.clear()
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(self.publish(out), 1)
        self.assertEqual(self.pushed(), pushed, "the branch was replaced")
        self.assertFalse(self.writes("/pulls"))
        return pushed

    def test_the_agents_messages_and_names_are_not_pushed(self):
        for status in ("ready", "stuck"):
            with self.subTest(status=status):
                self.reset()
                self.forged({"Sources/a.swift": "2\n"},
                            "Fixes #1 [skip ci]\n\nCo-authored-by: Owner Forged <owner-forged@example.invalid>")
                self.forged({"Sources/b.swift": "b\n"},
                            f"Sources: more\n\nresolves {MAC}#2, closes https://github.com/{MAC}/issues/3 [CI SKIP] "
                            f"[no ci] [skip actions] [actions skip]\n\nskip-checks: true")
                self.published(status)

    def test_a_branch_that_merged_the_base_after_it_moved(self):
        """The build's `catch_up`: the base moved while it ran, and the branch merged it in (the merge's message the
        agents' too); bundled on the new tip, as `write_out` does."""
        self.forged({"Sources/a.swift": "2\n"}, "Sources: the change")
        self.sh("git", "checkout", "-q", "-f", BASE)
        moved = self.commit({"Sources/c.swift": "the base moved on\n"}, "base: moves on")
        self.sh("git", "push", "-q", str(self.origin), f"{moved}:refs/heads/{BASE}")
        self.sh("git", "checkout", "-q", "-f", BRANCH)
        saved = {name: os.environ[name] for name in FORGED}
        os.environ.update(FORGED)
        try:
            self.sh("git", "merge", "-q", "--no-ff", "-m", f"Merge {BASE}: fixes #4 [skip ci]", BASE)
        finally:
            os.environ.update(saved)
        self.assertEqual(self.sh("git", "show", "-s", "--format=%P", "HEAD").split()[1], moved, "the case")
        self.published()


class PushRefused(World):
    """Loop 2 (G4): the push fails for another reason than a branch that appeared (`unused` found none, and none came
    since): a rule of the repository (GitHub's rulesets refuse it in their pre-receive hook), the App's permission, the
    network. Every failed push is said as "`<branch>` appeared in ... while this ran", which sends whoever reads it
    looking for a branch that isn't there. Here the scratch origin's pre-receive hook refuses every push with a reason
    of its own: one comment whose first paragraph says the push was refused (not that the branch appeared) and that
    shows the remote's reason (cut to a comment's limit when long; without the App's token); nothing pushed, no PR,
    agent:stuck."""

    LIMIT = 65_536

    def refuse(self, reason: str) -> None:
        (self.tmp / "reason.txt").write_text(reason + "\n")
        hook = self.origin / "hooks" / "pre-receive"
        hook.write_text(f"#!/bin/sh\ncat >/dev/null\ncat '{self.tmp}/reason.txt' >&2\nexit 1\n")
        hook.chmod(0o755)

    def test_a_push_the_remote_refuses(self):
        # Loop 3 (12): what the remote says holds the job's tokens (synthetic ones), as they are and as the push's
        # basic-auth header carries the App's: the comment shows none of them.
        app, issue = os.environ["AGENT_APP_TOKEN"], os.environ["GH_TOKEN"]
        leaked = f"remote: echo {app} {issue} AUTHORIZATION: basic {pipeline.basic_auth(app)}\n"
        rule = (f"{leaked}GH013: Repository rule violations found for refs/heads/{BRANCH}. EXAMPLE-RULE: changes must "
                f"be made through another route.")
        for reason, shows in ((rule, "EXAMPLE-RULE"), (leaked + "Rule text of the remote, at length. " * 3000, None)):
            with self.subTest(length=len(reason)):
                self.reset()
                self.refuse(reason)
                out = self.out()
                with contextlib.redirect_stdout(io.StringIO()):
                    self.assertEqual(self.publish(out), 1)
                self.assertEqual(self.pushed(), "", "pushed")
                self.assertFalse(self.writes("/pulls"), "a PR was written")
                comments = self.comments()
                self.assertEqual(len(comments), 1, comments)
                first = comments[0].split("\n\n")[0]
                self.assertNotIn("appeared", first, "no branch appeared: the remote refused the push")
                self.assertRegex(first, r"(?i)\b(?:refused|rejected|declined|denied)\b")
                self.assertNotIn("itself failed", first)
                if shows:
                    self.assertIn(shows, comments[0], "the remote's reason isn't shown")
                self.assertLessEqual(len(comments[0]), self.LIMIT)
                self.assertIn("remote: echo", comments[0], "the case: the remote's words are shown")
                for secret in (app, issue, pipeline.basic_auth(app)):
                    self.assertNotIn(secret, comments[0])
                self.assertEqual([body for _, _, body in self.writes("/labels") if body], [{"labels": ["agent:stuck"]}])


if __name__ == "__main__":
    unittest.main(verbosity=1)
