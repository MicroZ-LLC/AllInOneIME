#!/usr/bin/env python3
# The agent pipeline v1 (aio-notes/gpt-079/pipeline-v1-delta.md): `publish` and `build` end to end, against the scratch
# repositories of test_pipeline_v1.py (`Repo`) and a fake GitHub that records every call. Written before the change
# (AGENTS.md rule 11); each test names its rule and fails until v1 is in. Not in `make pipeline-check` until the
# implementer wires it with the fix.
#
#   python3 -B .github/agent/test_pipeline_v1_publish.py

import json
import os
import re
import subprocess
import sys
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
                          AGENT_BUILD_RESULT="success", GH_TOKEN="ghs_issueEXAMPLE", AGENT_APP_TOKEN="ghs_appEXAMPLE")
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
        """P11/T9/W5: branch created, one POST pulls with draft true into the base, title the issue's, body with
        `Closes #9`, App token only for the push and the PR, the issue token for the comment; no PATCH, no PUT (merge),
        no GraphQL (ready), no DELETE but labels."""
        self.assertEqual(self.publish(self.out()), 0)
        self.assertEqual(self.pushed(), self.sh("git", "rev-parse", "HEAD"))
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


if __name__ == "__main__":
    unittest.main(verbosity=1)
