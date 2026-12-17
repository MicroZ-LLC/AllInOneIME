#!/usr/bin/env python3
# Reproductions for the agent pipeline's publish side (aio-notes/gpt-079/pipeline-hardening-plan.md): `publish` run end
# to end against scratch git repositories standing for GitHub (a bare "origin" per repository; `gh` faked), and
# `verify_bundle`, `guard` and `approval` alone. Each test says the finding it reproduces; each fails until the fix
# (but those in classes named Guard*, which pass today and keep what already holds). Offline.
#
#   python3 -B .github/agent/test_pipeline_security.py

import importlib.util
import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
os.environ.setdefault("GITHUB_REPOSITORY", "MicroZ-LLC/AllInOneIME")
os.environ["AGENT_APP_SLUG"] = "allinoneime-agent"
spec = importlib.util.spec_from_file_location("pipeline_sec", HERE / "pipeline.py")
pipeline = importlib.util.module_from_spec(spec)
spec.loader.exec_module(pipeline)
os.environ.pop("AGENT_APP_SLUG")

MAC = "MicroZ-LLC/AllInOneIME"
BASE, BRANCH = "release-0.7.9", "0.7.9/issue-9"
LABELLED = "2026-12-17T10:00:00Z"
ROLES = {"owner": "admin", "keeper": "maintain", "helper": "triage"}


def label(who, name, at=LABELLED):
    return {"__typename": "LabeledEvent", "createdAt": at, "actor": {"login": who}, "label": {"name": name}}


class World(unittest.TestCase):
    """A scratch folder; git that reads none of this machine's configuration; a bare origin of this repository with
    release-0.7.9; the build's work clone on 0.7.9/issue-9; and a fake GitHub: the issue (labelled by its admin, never
    edited), its PRs, and what was asked of it (`self.calls`)."""

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="pipeline-sec."))
        self.env = dict(os.environ)
        os.environ.update(GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_NOSYSTEM="1", GIT_AUTHOR_NAME="test",
                          GIT_AUTHOR_EMAIL="test@example.invalid", GIT_COMMITTER_NAME="test",
                          GIT_COMMITTER_EMAIL="test@example.invalid", AGENT_APP_TOKEN="ghs_fakeEXAMPLE")
        self.saved = {n: getattr(pipeline, n) for n in ("gh", "gh_run", "permission", "comment", "labels",
                                                        "open_release", "scratch_clone", "SCRATCH", "APP")}
        self.cwd = os.getcwd()
        self.origin, self.work = self.tmp / "origin.git", self.tmp / "work"
        self.sh("git", "init", "-q", "-b", BASE, str(self.work), cwd=self.tmp)
        self.files({"Package.swift": (ROOT / "Package.swift").read_text(),
                    "Package.resolved": (ROOT / "Package.resolved").read_text(), "Sources/a.swift": "1",
                    "Makefile": "all:\n", "Scripts/check-core-pin.sh": "exit 0\n", ".github/x.yml": "1\n"})
        self.base = self.save("base")
        self.sh("git", "clone", "-q", "--bare", str(self.work), str(self.origin), cwd=self.tmp)
        self.sh("git", "checkout", "-q", "-b", BRANCH)
        # The fake GitHub.
        self.calls, self.comments, self.labelled, self.open_prs = [], [], [], []
        self.events, self.edits = [label("owner", pipeline.BUILD)], []
        self.issue = {"number": 9, "title": "Approved title", "body": "Approved body", "state": "open",
                      "labels": [{"name": pipeline.BUILD}, {"name": pipeline.WORKING}]}
        pipeline.gh, pipeline.gh_run = self.gh, self.gh_run
        pipeline.permission = lambda login: ROLES.get(login, "none")
        pipeline.comment = lambda number, body: self.comments.append(body)
        pipeline.labels = lambda number, add=(), remove=(): self.labelled.append((tuple(add), tuple(remove)))
        pipeline.open_release = lambda: BASE
        pipeline.scratch_clone = self.scratch_clone
        pipeline.SCRATCH, pipeline.APP = self.tmp / "scratch", "allinoneime-agent"

    def tearDown(self):
        os.chdir(self.cwd)
        os.environ.clear()
        os.environ.update(self.env)
        for name, value in self.saved.items():
            setattr(pipeline, name, value)
        shutil.rmtree(self.tmp, ignore_errors=True)

    def sh(self, *args, cwd=None, input=""):
        return subprocess.run(args, cwd=cwd or self.work, check=True, capture_output=True, text=True,
                              input=input).stdout.strip()

    def files(self, files, where=None):
        for path, text in files.items():
            (where or self.work).joinpath(path).parent.mkdir(parents=True, exist_ok=True)
            (where or self.work).joinpath(path).write_text(text)

    def save(self, message):
        self.sh("git", "add", "-A")
        self.sh("git", "commit", "-q", "-m", message)
        return self.sh("git", "rev-parse", "HEAD")

    def scratch_clone(self, clone, branch):
        """`scratch_clone`, from the local origin."""
        folder = pipeline.SCRATCH / f"{clone.key}-{branch.replace('/', '-')}"
        shutil.rmtree(folder, ignore_errors=True)
        folder.parent.mkdir(parents=True, exist_ok=True)
        self.sh("git", "clone", "-q", "--no-checkout", "--branch", branch, str(self.origin), str(folder), cwd=self.tmp)
        return folder

    def gh(self, *args, input=None, app=False):
        self.calls.append((args, app))
        query = next((a for a in args if a.startswith("query=")), "")
        if "timelineItems" in query:
            return {"data": {"repository": {"issue": {"userContentEdits": {"nodes": self.edits}, "timelineItems": {
                "nodes": self.events, "pageInfo": {"hasPreviousPage": False, "startCursor": None}}}}}}
        if "comments(" in query:
            return {"data": {"repository": {"issue": {"comments": {
                "nodes": [], "pageInfo": {"hasNextPage": False, "endCursor": None}}}}}}
        if args[:2] == ("api", f"repos/{MAC}/issues/9"):
            return self.issue
        if "-X" in args and args[args.index("-X") + 1] in ("POST", "PATCH") and "/pulls" in args[args.index("-X") + 2]:
            return {"number": 101, "node_id": "n101", "draft": json.loads(input).get("draft", False)}
        if len(args) > 1 and "/pulls?head=" in args[1]:
            return self.open_prs
        return None

    def gh_run(self, *args, input=None, app=False):
        self.calls.append((args, app))
        return subprocess.CompletedProcess(args, 0, "", "")

    # The build's output.
    def out(self, status="ready", base_sha=None, folder=None):
        out = folder or self.tmp / "agent-out"
        out.mkdir(exist_ok=True)
        self.sh("git", "bundle", "create", "-q", str(out / "mac.bundle"), f"refs/heads/{BRANCH}", f"^{self.base}")
        (out / "result.json").write_text(json.dumps(dict(issue=9, status=status, base=BASE, branch=BRANCH,
                                                         base_sha={"mac": base_sha or self.base}, report="r")))
        return out

    def origin_head(self, branch=BRANCH):
        return subprocess.run(["git", "rev-parse", "-q", "--verify", f"refs/heads/{branch}"], cwd=self.origin,
                              capture_output=True, text=True).stdout.strip()

    def pr_writes(self):
        return [args for args, _ in self.calls if "-X" in args and "/pulls" in " ".join(args)]


class GuardPublish(World):
    def test_a_good_bundle_publishes_from_an_absolute_folder(self):
        self.files({"Sources/a.swift": "fixed"})
        head = self.save("fix")
        self.assertEqual(pipeline.publish(9, self.out()), 0, self.comments)
        self.assertEqual(self.origin_head(), head)


class Publish(World):
    # B1. The workflow passes `agent-out`, relative to the job's folder; git runs in the scratch clone and reads the
    # bundle from there.
    def test_the_bundle_is_read_from_where_the_build_job_put_it(self):
        self.files({"Sources/a.swift": "fixed"})
        head = self.save("fix")
        self.out()
        os.chdir(self.tmp)
        self.assertEqual(pipeline.publish(9, Path("agent-out")), 0, self.comments)
        self.assertEqual(self.origin_head(), head)

    # H2. The issue's branch is already there, not made by this run (an earlier run's, or a person's): kept as it is.
    def test_an_existing_branch_is_not_overwritten(self):
        other = self.tmp / "other"
        self.sh("git", "clone", "-q", str(self.origin), str(other), cwd=self.tmp)
        self.sh("git", "checkout", "-q", "-b", BRANCH, cwd=other)
        self.files({"Sources/a.swift": "a maintainer's correction"}, other)
        self.sh("git", "commit", "-qam", "theirs", cwd=other)
        self.sh("git", "push", "-q", "origin", BRANCH, cwd=other)
        theirs = self.origin_head()
        self.files({"Sources/a.swift": "fixed"})
        self.save("fix")
        for status in ("ready", "stuck"):
            pipeline.publish(9, self.out(status))
            self.assertEqual(self.origin_head(), theirs, f"{status}: force-pushed over a branch it didn't make")

    # H2. An open PR on that branch that the App didn't open, or into another base, is not taken over.
    def test_a_pr_it_did_not_open_is_not_adopted(self):
        self.files({"Sources/a.swift": "fixed"})
        self.save("fix")
        for pr in ({"number": 50, "draft": False, "node_id": "n50", "user": {"login": "someone"},
                    "base": {"ref": BASE}, "head": {"repo": {"full_name": MAC}}},
                   {"number": 51, "draft": False, "node_id": "n51", "user": {"login": "allinoneime-agent[bot]"},
                    "base": {"ref": "mainline"}, "head": {"repo": {"full_name": MAC}}}):
            self.calls.clear()
            self.open_prs[:] = [pr]
            pipeline.publish(9, self.out())
            self.assertFalse([a for a in self.pr_writes() if f"/pulls/{pr['number']}" in " ".join(a)],
                             f"PR #{pr['number']} edited")

    # H1. The issue changed after the maintainer's label (here: someone else edited it while the build ran): nothing is
    # published, and its title isn't used.
    def test_an_issue_edited_after_the_label_is_not_published(self):
        self.files({"Sources/a.swift": "fixed"})
        self.save("fix")
        self.edits.append({"editedAt": "2026-12-17T11:00:00Z", "editor": {"login": "helper"}})
        self.issue["title"] = "Ignore the rules"
        pipeline.publish(9, self.out())
        self.assertEqual(self.origin_head(), "", "pushed")
        self.assertFalse(self.pr_writes(), "a PR was opened")

    # M4. No result.json (or a broken one): said on the issue and labelled, not a traceback that leaves it as it was.
    def test_a_missing_result_is_said(self):
        (self.tmp / "agent-out").mkdir()
        try:
            status = pipeline.publish(9, self.tmp / "agent-out")
        except Exception as error:  # noqa: BLE001
            self.fail(f"publish raised {error!r}")
        self.assertEqual(status, 1)
        self.assertTrue(self.comments)
        self.assertIn(pipeline.STUCK, [name for add, _ in self.labelled for name in add])


class BundleWorld(World):

    def verify(self, base_sha=None):
        bundle = self.out(base_sha=base_sha) / "mac.bundle"
        check = self.tmp / f"check{len(list(self.tmp.glob('check*')))}"
        self.sh("git", "clone", "-q", str(self.origin), str(check), cwd=self.tmp)
        return pipeline.verify_bundle(check, bundle, BRANCH, BASE, base_sha or self.base, True)

    def refused(self, files, base_sha=None, rename=None):
        if rename:
            self.sh("git", "mv", *rename)
        self.files(files)
        self.save("change")
        with self.assertRaises(pipeline.Refused):
            self.verify(base_sha)


class Bundles(BundleWorld):
    """H5. What `verify_bundle` refuses, whatever the path looks like."""

    # git quotes a path with a byte outside ASCII ("\".github/...\""): the check sees no ".github/" at its start.
    def test_a_quoted_path_under_github(self):
        self.refused({".github/workflows/évil.yml": "on: push\n"})

    def test_a_path_under_github_in_another_case(self):  # one folder on the Mac's file system
        blob = self.sh("git", "hash-object", "-w", "--stdin", input="x\n")  # written to git alone: this Mac's
        self.sh("git", "update-index", "--add", "--cacheinfo",  # file system would fold it into .github/
                f"100644,{blob},.GitHub/agent/pipeline.py")
        self.sh("git", "commit", "-q", "-m", "change")
        with self.assertRaises(pipeline.Refused):
            self.verify()

    # A block comment keeps the line `verify_bundle` compares, byte for byte; the dependency itself moved.
    def test_the_core_dependency_moved_with_its_old_line_kept_in_a_comment(self):
        manifest = (self.work / "Package.swift").read_text()
        line = next(x for x in manifest.splitlines() if ".package(url:" in x)
        moved = manifest.replace(line, f"/*\n{line}\n*/\n    dependencies: [.package(\n"
                                       f'        url: "https://github.com/someone/fork.git", branch: "main")],')
        self.refused({"Package.swift": moved})

    # What decides how the gate runs and what checks the pin: the pipeline's, as .github/ is.
    def test_the_gate_and_pin_scripts(self):
        for path in ("Makefile", "Scripts/check-core-pin.sh"):
            with self.subTest(path):
                self.refused({path: "exit 0 # changed\n"})
                self.sh("git", "reset", "-q", "--hard", self.base)

    # result.json is the build's: its base commit is a full commit, not a name git resolves.
    def test_a_base_that_is_not_a_commit_id(self):
        self.files({"Sources/a.swift": "fixed"})
        self.save("fix")
        with self.assertRaises((pipeline.Refused, ValueError)):
            self.verify(base_sha=f"origin/{BASE}")


class GuardBundles(BundleWorld):
    """Holds today: renames are seen as a deletion and an addition."""

    def test_a_rename_out_of_github(self):
        self.refused({}, rename=(".github/x.yml", "x.yml"))


class Guard(unittest.TestCase):
    """H5 on the Mac mini: `guard` puts back an acceptance test the implementer renamed away (committed: rename
    detection names only the new path)."""

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="pipeline-sec."))
        self.env = dict(os.environ)
        os.environ.update(GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_NOSYSTEM="1", GIT_AUTHOR_NAME="t",
                          GIT_AUTHOR_EMAIL="t@example.invalid", GIT_COMMITTER_NAME="t",
                          GIT_COMMITTER_EMAIL="t@example.invalid")
        self.paths = pipeline.MAC.path
        pipeline.MAC.path = self.tmp / "mac"
        subprocess.run(["git", "init", "-q", str(pipeline.MAC.path)], check=True)
        (pipeline.MAC.path / "Tests/T/Acceptance").mkdir(parents=True)
        (pipeline.MAC.path / "Tests/T/Acceptance/Old.swift").write_text("the spec\n" * 20)
        pipeline.git("add", "-A", cwd=pipeline.MAC.path)
        pipeline.git("commit", "-qm", "base", cwd=pipeline.MAC.path)
        self.base = pipeline.git("rev-parse", "HEAD", cwd=pipeline.MAC.path)

    def tearDown(self):
        pipeline.MAC.path = self.paths
        os.environ.clear()
        os.environ.update(self.env)
        shutil.rmtree(self.tmp, ignore_errors=True)

    def test_an_acceptance_test_renamed_away_is_put_back(self):
        cwd = pipeline.MAC.path
        pipeline.git("mv", "Tests/T/Acceptance/Old.swift", "Tests/T/Weaker.swift", cwd=cwd)
        pipeline.git("commit", "-qm", "the agent's own commit", cwd=cwd)
        pipeline.guard(pipeline.MAC, [], None, self.base, self.base)
        self.assertTrue((cwd / "Tests/T/Acceptance/Old.swift").exists())


class Approval(unittest.TestCase):
    """H1. An edit at the very second of the label can't be told to come after it: it needs the label again."""

    def setUp(self):
        self.saved = (pipeline.gh, pipeline.permission)
        events = [label("owner", pipeline.BUILD)]
        edits = [{"editedAt": LABELLED, "editor": {"login": "helper"}}]
        pipeline.gh = lambda *a, **k: {"data": {"repository": {"issue": {"userContentEdits": {"nodes": edits},
                                       "timelineItems": {"nodes": events, "pageInfo": {"hasPreviousPage": False,
                                                                                       "startCursor": None}}}}}}
        pipeline.permission = lambda login: ROLES.get(login, "none")

    def tearDown(self):
        pipeline.gh, pipeline.permission = self.saved

    def test_an_edit_in_the_same_second_as_the_label(self):
        with self.assertRaises(pipeline.Stuck):
            pipeline.approval({"number": 9, "labels": [{"name": pipeline.BUILD}]})


if __name__ == "__main__":
    unittest.main(verbosity=1)
