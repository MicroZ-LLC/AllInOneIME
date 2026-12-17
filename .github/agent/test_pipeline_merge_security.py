#!/usr/bin/env python3
# Reproductions for the agent pipeline's merge side and its bookkeeping (aio-notes/gpt-079/pipeline-hardening-plan.md):
# `--finish` over a fake GitHub merges only the PRs the App opened for an issue a maintainer approved and nobody changed,
# into the base it recorded, on a gate run by the right workflow, and resumes a half-done core-first pair; plus who
# counts as a maintainer and what a refused build leaves queued. Each test fails until the fix. Offline.
#
#   python3 -B .github/agent/test_pipeline_merge_security.py

import importlib.util
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import test_pipeline as tp  # noqa: E402  (its helpers: pr, rollup, run_of; its tests aren't collected here)

os.environ.setdefault("GITHUB_REPOSITORY", "MicroZ-LLC/AllInOneIME")
os.environ["AGENT_APP_SLUG"] = "allinoneime-agent"
spec = importlib.util.spec_from_file_location("pipeline_merge", HERE / "pipeline.py")
pipeline = importlib.util.module_from_spec(spec)
spec.loader.exec_module(pipeline)
os.environ.pop("AGENT_APP_SLUG")

MAC, CORE = tp.MAC, tp.CORE
A, B = tp.A, tp.B
LABELLED = "2026-12-17T10:00:00Z"
ROLES = {"owner": "admin", "keeper": "maintain", "helper": "triage"}


def label(who, name, at=LABELLED):
    return {"__typename": "LabeledEvent", "createdAt": at, "actor": {"login": who}, "label": {"name": name}}


class FinishWorld(unittest.TestCase):
    """A fake GitHub for `finish`: issue #9 (labelled agent:build by its admin, then agent:merging by the pipeline),
    its PRs by (repo, number) and by branch, and what was done."""

    NAMES = ("gh", "gh_run", "pull", "mac_pin", "gate_state", "merge_pr", "comment", "labels", "done", "repin",
             "set_draft", "permission", "open_release", "APP")

    def setUp(self):
        self.saved = {name: getattr(pipeline, name) for name in self.NAMES}
        pipeline.APP = "allinoneime-agent"
        self.did, self.pinned = [], None
        self.mac = tp.pr()
        self.mac.update(body="Closes #9.", editor=None, lastEditedAt=None)
        self.prs = {(MAC, 1): self.mac}
        self.branches = {(MAC, tp.BRANCH): [{"number": 1}]}
        self.events = [label("owner", pipeline.BUILD), label("github-actions", pipeline.MERGING, "2026-12-17T12:00:00Z")]
        self.edits = []
        # The refs GitHub holds: `git/matching-refs` lists them by name, 30 to a page unless asked for all of them.
        self.heads = ["release-0.7.9"]
        self.tags = [f"v0.7.{n}" for n in range(9)]
        pipeline.gh, pipeline.gh_run = self.gh, lambda *a, **k: subprocess.CompletedProcess(a, 0, "", "")
        pipeline.pull = lambda repo, number: self.prs[(repo, number)]
        pipeline.mac_pin = lambda pull: self.pinned
        pipeline.gate_state = lambda pull: ([], [])
        pipeline.comment = lambda number, body: self.did.append("comment")
        pipeline.labels = lambda number, add=(), remove=(): self.did.append(f"labels +{','.join(add)} -{','.join(remove)}")
        pipeline.done = lambda number, mac: self.did.append("done")
        pipeline.set_draft = lambda node, draft: self.did.append("draft" if draft else "ready")
        pipeline.permission = lambda login: ROLES.get(login, "none")
        pipeline.open_release = lambda: "release-0.7.9"

        def merge_pr(number, names, pull):
            self.did.append(f"merge {pull['repo']}")
            pull.update(merged=True, state="MERGED", mergeCommit={"oid": B})
            return True

        def repin(pull, sha, core, ready):
            self.did.append(f"repin {sha[:1]}")
            self.pinned = sha

        pipeline.merge_pr, pipeline.repin = merge_pr, repin

    def tearDown(self):
        for name, value in self.saved.items():
            setattr(pipeline, name, value)

    def gh(self, *args, input=None, app=False):
        query = next((a for a in args if a.startswith("query=")), "")
        if "timelineItems" in query:
            return {"data": {"repository": {"issue": {"userContentEdits": {"nodes": self.edits}, "timelineItems": {
                "nodes": self.events, "pageInfo": {"hasPreviousPage": False, "startCursor": None}}}}}}
        if len(args) > 1 and "/git/matching-refs/" in args[1]:
            kind = args[1].split("/git/matching-refs/")[1].split("/")[0]
            names = sorted(self.heads if kind == "heads" else self.tags)
            refs = [{"ref": f"refs/{kind}/{n}"} for n in names]
            return refs if "--paginate" in args else refs[:30]
        if len(args) > 1 and "/pulls?head=" in args[1]:
            repo = args[1].split("/pulls")[0].removeprefix("repos/")
            return self.branches.get((repo, args[1].split(":", 1)[1].split("&")[0]), [])
        return {"number": 9, "state": "open", "labels": [{"name": pipeline.BUILD}, {"name": pipeline.MERGING}]}

    def merged(self):
        return [d for d in self.did if d.startswith(("merge", "ready", "repin"))]


class Ownership(FinishWorld):
    """B5. `--finish` acts only on what the pipeline made, for what a maintainer asked."""

    def test_guard_the_pipelines_own_pr_merges(self):  # passes today: the fake world is sound
        pipeline.finish(9)
        self.assertEqual(self.did, [f"merge {MAC}", "done"])

    def test_a_pr_the_app_did_not_open(self):
        self.mac["author"] = {"login": "someone"}
        pipeline.finish(9)
        self.assertEqual(self.merged(), [])

    def test_a_pr_from_another_repository_or_into_another_base(self):
        for change in ({"headRepository": {"nameWithOwner": "someone/AllInOneIME"}}, {"baseRefName": "mainline"}):
            self.did.clear()
            self.mac.update(tp.pr(), body="Closes #9.", **change)
            pipeline.finish(9)
            self.assertEqual(self.merged(), [], change)

    # A stuck build's work is published as a draft: an agent:merging label doesn't make it mergeable.
    def test_a_draft_of_stuck_work(self):
        self.mac.update(isDraft=True, body="Work on #9 by the agent pipeline. Stopped: Still not right after 3 rounds.")
        pipeline.finish(9)
        self.assertEqual(self.merged(), [])

    # agent:merging is the pipeline's label: added by anyone else (the build job's token can add labels), nothing.
    def test_agent_merging_added_by_someone_else(self):
        self.events[-1] = label("helper", pipeline.MERGING, "2026-12-17T12:00:00Z")
        pipeline.finish(9)
        self.assertEqual(self.merged(), [])

    # H1. The issue changed after the maintainer's label: it doesn't merge.
    def test_the_issue_edited_after_the_label(self):
        self.edits.append({"editedAt": "2026-12-17T11:00:00Z", "editor": {"login": "helper"}})
        pipeline.finish(9)
        self.assertEqual(self.merged(), [])

    # The pair is named in the PR's body: edited by someone but the App, it names nothing.
    def test_a_pairing_written_by_someone_else(self):
        core = tp.pr(CORE, 5, head=A)
        self.prs[(CORE, 5)], self.pinned = core, A
        self.mac.update(isDraft=True, body=f"Closes #9.\n\n**The core's change** is {CORE}#5.",
                        editor={"login": "someone"}, lastEditedAt="2026-12-17T13:00:00Z")
        pipeline.finish(9)
        self.assertEqual(self.merged(), [])


class Gate(unittest.TestCase):
    """H4. What counts as green."""

    # Only a clean merge state merges: GitHub hasn't worked it out (UNKNOWN), protection blocks it, it conflicts.
    def test_only_a_clean_merge_state(self):
        for state in ("UNKNOWN", "BLOCKED", "DIRTY", "UNSTABLE", "HAS_HOOKS"):
            pr = tp.pr() | {"mergeStateStatus": state}
            self.assertNotEqual(pipeline.checked(pr, lambda p: ([], []))[0], "merge", state)

    # Each job counts from its own workflow: "Quality gate" from quality.yml, "Independent review" from review.yml.
    def test_a_job_from_the_other_gate_workflow(self):
        swapped = [tp.run_of("Quality gate", "SUCCESS", workflow="review.yml"),
                   tp.run_of("Independent review", "SUCCESS", workflow="quality.yml"),
                   tp.status("review", "SUCCESS")]
        failed, waiting = pipeline.gate_state(tp.pr(mac_test=None) | {"commits": tp.rollup(*swapped)})
        self.assertIn("Quality gate", failed + waiting)
        self.assertIn("review", failed + waiting)


class CoreFirst(FinishWorld):
    """H6. Once the core's PR merged, the pair is finished, whatever happens in between."""

    def setUp(self):
        super().setUp()
        self.core = tp.pr(CORE, 5, state="MERGED", merged=True, merge_commit=B, head=A)
        self.prs[(CORE, 5)], self.pinned = self.core, A
        self.mac.update(isDraft=True, body=f"Closes #9.\n\n**The core's change** is {CORE}#5. This PR pins its head")

    def test_guard_it_resumes_on_the_same_release(self):  # passes today
        pipeline.finish(9)
        self.assertEqual(self.did, ["repin b"])

    # The next release branch opened between the two merges: the pair is still found where it was published.
    def test_it_resumes_after_a_new_release_branch_opened(self):
        pipeline.open_release = lambda: "release-0.8.0"
        self.heads.append("release-0.8.0")
        pipeline.finish(9)
        self.assertEqual(self.did, ["repin b"])
        self.assertEqual(self.pinned, B)  # the core's merge commit

    # The opposite: 0.7.9 is released (tagged), only 0.8.0 is open; a stale pair on 0.7.9/issue-9 isn't adopted.
    def test_a_pair_on_a_released_release_is_not_adopted(self):
        pipeline.open_release = lambda: "release-0.8.0"
        self.heads.append("release-0.8.0")
        self.tags.append("v0.7.9")
        pipeline.finish(9)
        self.assertEqual(self.merged(), [])
        self.assertNotIn("ready", self.did)

    # Many tags (this repository has more than 30): the lookup must still see the newest, or a released release looks open.
    def test_a_released_release_stays_closed_with_many_tags(self):
        pipeline.open_release = lambda: "release-0.8.0"
        self.heads.append("release-0.8.0")
        self.tags += [f"v0.0.{n}" for n in range(40)] + ["v0.7.9"]
        self.assertEqual(pipeline.open_bases(), ["release-0.8.0"])

    # The pin's commit fails (the core's own Package.swift moved): the PR stays a draft, its checks don't start
    # on a pin that isn't there.
    def test_a_failed_repin_leaves_the_pr_a_draft(self):
        pipeline.repin = self.saved["repin"]
        tmp = Path(tempfile.mkdtemp(prefix="pipeline-sec."))
        self.addCleanup(shutil.rmtree, tmp, True)
        env = dict(os.environ, GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_NOSYSTEM="1", GIT_AUTHOR_NAME="t",
                   GIT_AUTHOR_EMAIL="t@example.invalid", GIT_COMMITTER_NAME="t", GIT_COMMITTER_EMAIL="t@example.invalid")
        subprocess.run(["git", "init", "-q", str(tmp)], check=True, env=env)
        subprocess.run(["git", "commit", "-q", "--allow-empty", "-m", "x"], cwd=tmp, check=True, env=env)
        self.mac["headRefOid"] = subprocess.run(["git", "rev-parse", "HEAD"], cwd=tmp, capture_output=True,
                                                text=True).stdout.strip()
        saved = (pipeline.scratch_clone, pipeline.pin_commit)
        pipeline.scratch_clone = lambda clone, branch: tmp

        def pin_commit(*args):
            raise pipeline.Stuck("The core's own Package.swift differs")
        pipeline.pin_commit = pin_commit
        try:
            with self.assertRaises(pipeline.Stuck):
                pipeline.repin(self.mac, B, self.core, True)
        finally:
            pipeline.scratch_clone, pipeline.pin_commit = saved
        self.assertNotIn("ready", self.did)

    # A merged pair's branches go by GitHub's own "delete head branches" setting, not by name: a branch that moved since
    # (someone's work on it) isn't deleted.
    def test_done_deletes_no_branch_by_name(self):
        calls = []
        pipeline.done = self.saved["done"]
        pipeline.gh_run = lambda *a, **k: calls.append(a) or subprocess.CompletedProcess(a, 0, "", "")
        pipeline.gh = lambda *a, **k: calls.append(a)
        pipeline.done(9, self.mac | {"merged": True, "state": "MERGED"})
        self.assertFalse([a for a in calls if "DELETE" in a and "git/refs" in " ".join(a)])


class Maintainers(unittest.TestCase):
    """M1. GitHub's `.permission` says "write" for the maintain role; `.role_name` says "maintain"."""

    def setUp(self):
        self.saved = pipeline.gh_run

        def gh_run(*args, input=None, app=False):
            answer = {".permission": "write", ".role_name": "maintain"}
            jq = args[args.index("--jq") + 1] if "--jq" in args else None
            out = answer.get(jq, '{"permission": "write", "role_name": "maintain"}')
            return subprocess.CompletedProcess(args, 0, out, "")
        pipeline.gh_run = gh_run

    def tearDown(self):
        pipeline.gh_run = self.saved

    def test_a_maintain_role_is_a_maintainer(self):
        self.assertTrue(pipeline.maintainers()({"login": "keeper"}))


class Queue(unittest.TestCase):
    """M2. A build refused before it starts (the label isn't a maintainer's) leaves the queue: else the hourly queue
    starts the same issue again and again, ahead of every other."""

    def setUp(self):
        self.saved = {n: getattr(pipeline, n) for n in ("gh", "approval", "comment", "labels")}
        self.tmp = Path(tempfile.mkdtemp(prefix="pipeline-sec."))
        self.removed = []
        pipeline.gh = lambda *a, **k: {"number": 9, "state": "open", "title": "t", "labels": [
            {"name": pipeline.BUILD}, {"name": pipeline.QUEUED}]}

        def approval(issue):
            raise pipeline.Stuck("The label was added by @helper, who isn't a maintainer of this repository.")
        pipeline.approval = approval
        pipeline.comment = lambda number, body: None
        pipeline.labels = lambda number, add=(), remove=(): self.removed.extend(remove)

    def tearDown(self):
        for name, value in self.saved.items():
            setattr(pipeline, name, value)
        shutil.rmtree(self.tmp, ignore_errors=True)

    def test_a_refused_build_leaves_the_queue(self):
        self.assertEqual(pipeline.build(9, self.tmp / "out"), 1)
        self.assertIn(pipeline.QUEUED, self.removed)


if __name__ == "__main__":
    unittest.main(verbosity=1)
