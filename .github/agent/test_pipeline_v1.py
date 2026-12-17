#!/usr/bin/env python3
# The agent pipeline v1 (aio-notes/gpt-079/pipeline-v1-delta.md), its logic: the issue digest, the base's name, the
# bundle check against the real release branch, result.json, and `publish` end to end against scratch git repositories
# standing for GitHub (a bare origin; `gh` faked; nothing leaves this machine). Written before the change (AGENTS.md
# rule 11): each test names its rule of the delta and fails until v1 is in, but those in classes named Guard*, which
# pass today and must keep passing. Not in `make pipeline-check` until the implementer wires it with the fix.
#
#   python3 -B .github/agent/test_pipeline_v1.py

import ast
import hashlib
import importlib.util
import inspect
import json
import os
import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
os.environ.setdefault("GITHUB_REPOSITORY", "MicroZ-LLC/AllInOneIME")
spec = importlib.util.spec_from_file_location("pipeline_v1", HERE / "pipeline.py")
pipeline = importlib.util.module_from_spec(spec)
spec.loader.exec_module(pipeline)

MAC = "MicroZ-LLC/AllInOneIME"
BASE, BRANCH, N = "release-0.7.9", "0.7.9/issue-9", 9
TITLE, BODY = "Approved title", "Approved body"
ACCEPTED = "Tests/AllInOneIMETests/Acceptance/OldTests.swift"
GIT_ENV = dict(GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_NOSYSTEM="1", GIT_AUTHOR_NAME="test", GIT_COMMITTER_NAME="test",
               GIT_AUTHOR_EMAIL="test@example.invalid", GIT_COMMITTER_EMAIL="test@example.invalid")


def code_of(path: Path) -> str:
    """A Python file's code without comments and docstrings (what it does, not what it says)."""
    tree = ast.parse(path.read_text())
    for node in ast.walk(tree):
        body = getattr(node, "body", None)
        if isinstance(body, list) and body and isinstance(body[0], ast.Expr) and \
                isinstance(body[0].value, ast.Constant) and isinstance(body[0].value.value, str):
            body[0] = ast.Pass()
    return ast.unparse(tree)


def need(test: unittest.TestCase, name: str):
    """A v1 name of pipeline.py, or the test fails saying it is missing (rather than an AttributeError)."""
    if not hasattr(pipeline, name):
        test.fail(f"v1: pipeline.{name} is missing")
    return getattr(pipeline, name)


class Repo(unittest.TestCase):
    """A scratch folder; git that reads none of this machine's configuration; the release branch at two commits (the
    Makefile at v1, then v2: the tip) with an acceptance test; a bare origin of it; and the build's branch off the tip.
    Files are written with git's index only, so case, symlinks and gitlinks are exactly what the test says."""

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="pipeline-v1."))
        self.env = dict(os.environ)
        os.environ.update(GIT_ENV)
        for name in ("AGENT_APP_TOKEN", "AGENT_APP_SLUG", "GH_TOKEN", "GITHUB_TOKEN"):
            os.environ.pop(name, None)
        self.work, self.origin = self.tmp / "work", self.tmp / "origin.git"
        self.sh("git", "init", "-q", "-b", BASE, str(self.work), cwd=self.tmp)
        self.old = self.commit({"Makefile": "all: v1\n", "Package.swift": "// p\n", "Package.resolved": "{}\n",
                                "Sources/a.swift": "1\n", ".swiftlint.yml": "x\n", ".swiftlint.baseline.json": "[]\n",
                                "Scripts/check.sh": "exit 0\n", ".github/x.yml": "1\n", ACCEPTED: "old\n"}, "old")
        self.tip = self.commit({"Makefile": "all: v2\n"}, "tip")
        self.sh("git", "clone", "-q", "--bare", str(self.work), str(self.origin), cwd=self.tmp)
        self.sh("git", "checkout", "-q", "-b", BRANCH)

    def tearDown(self):
        os.environ.clear()
        os.environ.update(self.env)
        shutil.rmtree(self.tmp, ignore_errors=True)

    def sh(self, *args, cwd=None, input=None):
        return subprocess.run(args, cwd=cwd or self.work, check=True, capture_output=True, text=True,
                              input=input).stdout.strip()

    def commit(self, files: dict, message="change") -> str:
        """files: path → text (a file), ("link", target), ("gitlink", sha), or None (removed)."""
        for path, what in files.items():
            if what is None:
                self.sh("git", "update-index", "--force-remove", "--", path)
                continue
            mode, data = ("100644", what) if isinstance(what, str) else \
                ({"link": "120000", "gitlink": "160000"}[what[0]], what[1])
            sha = data if mode == "160000" else self.sh("git", "hash-object", "-w", "--stdin", input=data)
            self.sh("git", "update-index", "--add", "--cacheinfo", f"{mode},{sha},{path}")
        self.sh("git", "commit", "-q", "--allow-empty", "-m", message)
        return self.sh("git", "rev-parse", "HEAD")

    def bundle(self, folder: Path, since=None) -> Path:
        folder.mkdir(parents=True, exist_ok=True)
        self.sh("git", "bundle", "create", "-q", str(folder / "mac.bundle"), f"refs/heads/{BRANCH}",
                f"^{since or self.tip}")
        return folder / "mac.bundle"

    def scratch(self, *args) -> Path:
        """`scratch_clone`, from the local origin: whatever its v1 arguments, the last is the branch."""
        folder = self.tmp / "scratch" / str(args[-1]).replace("/", "-")
        shutil.rmtree(folder, ignore_errors=True)
        folder.parent.mkdir(parents=True, exist_ok=True)
        self.sh("git", "clone", "-q", "--no-checkout", "--branch", args[-1], str(self.origin), str(folder),
                cwd=self.tmp)
        return folder

    def verify(self, since=None) -> str:
        """P9: `verify_bundle(cwd, bundle, branch, base)`, no base commit from the build."""
        bundle = self.bundle(self.tmp / "out", since)
        return pipeline.verify_bundle(self.scratch(BASE), bundle, BRANCH, BASE)

    def refused(self, files: dict, names: str = None, since=None):
        self.commit(files)
        with self.assertRaises(pipeline.Stuck) as refused:
            self.verify(since)
        if names:
            self.assertIn(names, refused.exception.reason)


class Digest(unittest.TestCase):
    def test_digest_is_sha256_of_title_newline_body(self):
        """W3/P3/T10: stable, UTF-8, `title + "\\n" + body`, a `None` body is empty; any edit changes it."""
        digest = need(self, "digest")
        self.assertEqual(digest(TITLE, BODY), hashlib.sha256(f"{TITLE}\n{BODY}".encode()).hexdigest())
        self.assertEqual(digest(TITLE, BODY), digest(TITLE, BODY))
        self.assertEqual(digest("标题", None), hashlib.sha256("标题\n".encode()).hexdigest())
        self.assertEqual(digest("t", None), digest("t", ""))
        seen = {digest(t, b) for t, b in [(TITLE, BODY), (TITLE + " ", BODY), (TITLE, BODY + "\n"), (TITLE, "x"),
                                           (TITLE.lower(), BODY)]}
        self.assertEqual(len(seen), 5)


class Base(unittest.TestCase):
    def test_only_a_canonical_release_name(self):
        """W3/7c: AGENT_BASE must match ^release-(0|[1-9][0-9]*)(\\.(0|[1-9][0-9]*)){2}$ (ASCII digits); `branch_for`
        refuses anything else."""
        self.assertEqual(pipeline.branch_for("release-0.7.9", 9), "0.7.9/issue-9")
        self.assertEqual(pipeline.branch_for("release-10.0.12", 9), "10.0.12/issue-9")
        for bad in ("release-01.7.9", "release-0.07.9", "release-0.7.09", "release-٠.7.9", "release-0.7.９",
                    "release-0.7", "release-0.7.9.1", "release-0.7.9/x", "refs/heads/release-0.7.9", " release-0.7.9",
                    "release-0.7.9 ", "release-0.7.9\n", "-release-0.7.9", "Release-0.7.9", "release-+1.7.9", ""):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                pipeline.branch_for(bad, 9)


class Protected(unittest.TestCase):
    def owned(self, path: str) -> bool:
        params = inspect.signature(pipeline.owned_by_pipeline).parameters
        return pipeline.owned_by_pipeline(path) if len(params) == 1 else pipeline.owned_by_pipeline(pipeline.MAC, path)

    def test_the_protected_list(self):
        """P8/N1/2a: dirs .github/, scripts/ (and .swiftpm/ configuration); files makefile, gnumakefile, package.swift,
        package.resolved, .swiftlint.yml, .swiftlint.baseline.json; package@swift-*.swift at the root; folded."""
        for path in (".github/workflows/x.yml", ".GitHub/x", ".ｇithub/x.yml", "Scripts/a.sh", "SCRIPTS/x.sh",
                     "Makefile", "makefile", "GNUmakefile", "gnumakefile", "Package.swift", "package.swift",
                     "Package.resolved", "package.resolved", "Package@swift-6.0.swift", "package@SWIFT-5.9.swift",
                     ".swiftlint.yml", ".SwiftLint.yml", ".swiftlint.baseline.json", ".swiftpm/configuration/x.json"):
            with self.subTest(path=path):
                self.assertTrue(self.owned(path), path)
        for path in ("Sources/a.swift", "Tests/X/Acceptance/A.swift", "docs/Makefile.md", "Sources/Package.swift.md"):
            with self.subTest(path=path):
                self.assertFalse(self.owned(path), path)


class GoodBundle(Repo):
    def test_a_new_acceptance_test_and_a_source_change_pass(self):
        """P9 (v1 signature): a change of Sources/ and a new acceptance test is accepted (v1 signature)."""
        self.commit({"Sources/a.swift": "2\n", "Tests/AllInOneIMETests/Acceptance/NewTests.swift": "new\n"})
        self.assertEqual(self.verify(), self.sh("git", "rev-parse", "HEAD"))


class Bundle(Repo):
    def test_a_rollback_through_an_older_ancestor(self):
        """P9/T1 (review 1): the diff starts at merge-base(refs/remotes/origin/<base>, head), never at a commit the
        build names: a branch that puts back the old Makefile is refused, and so is a bundle cut on the old commit."""
        self.commit({"Makefile": "all: v1\n", "Sources/a.swift": "2\n"})
        with self.assertRaises(pipeline.Stuck) as refused:
            self.verify(since=self.old)
        self.assertIn("Makefile", refused.exception.reason)

    def test_build_entry_points_and_lint_files(self):
        """P8/T2: each added or changed entry point or lint file is refused, by name."""
        for path in ("GNUmakefile", "makefile", "Package@swift-6.0.swift", ".swiftlint.yml", ".swiftlint.baseline.json",
                     "package.resolved", "SCRIPTS/x.sh", ".swiftpm/configuration/registries.json", ".ｇithub/x.yml"):
            with self.subTest(path=path):
                self.sh("git", "reset", "-q", "--hard", self.tip)
                self.refused({path: "changed\n"}, names=path)

    def test_an_acceptance_test_changed_type_changed_or_renamed(self):
        """P9/T3/2b: under an acceptance folder only status A passes: M, T (to a symlink) and a rename away refused."""
        for change in ({ACCEPTED: "weaker\n"}, {ACCEPTED: ("link", "../../../Sources/a.swift")},
                       {ACCEPTED: None, "Tests/AllInOneIMETests/Moved.swift": "old\n"},
                       {ACCEPTED: None, ACCEPTED.replace("Old", "old"): "old\n"}):
            with self.subTest(change=change):
                self.sh("git", "reset", "-q", "--hard", self.tip)
                self.refused(change, names=ACCEPTED)

    def test_a_symlink_or_gitlink_anywhere(self):
        """P9/T4: mode 120000 or 160000 for any added or changed path is refused."""
        for change in ({"Sources/link": ("link", "/etc/passwd")}, {"Sources/a.swift": ("link", "b.swift")},
                       {"Vendor/sub": ("gitlink", "1" * 40)}):
            with self.subTest(change=change):
                self.sh("git", "reset", "-q", "--hard", self.tip)
                self.refused(change, names=next(iter(change)))

    def test_a_bundle_on_a_commit_off_the_base(self):
        """P9: the bundle's prerequisites must be ancestors of the base tip (here a branch of origin beside it)."""
        self.sh("git", "checkout", "-q", "-b", "side", self.tip)
        side = self.commit({"Sources/side.swift": "s\n"})
        self.sh("git", "push", "-q", str(self.origin), "side")
        self.sh("git", "checkout", "-q", "-B", BRANCH, side)
        self.commit({"Sources/a.swift": "2\n"})
        with self.assertRaises(pipeline.Stuck):
            self.verify(since=side)


class Result(Repo):
    GOOD = dict(issue=N, base=BASE, status="ready", report="Done.")

    def read(self, **change):
        out = self.tmp / "out"
        out.mkdir(exist_ok=True)
        result = {k: v for k, v in dict(self.GOOD, **change).items() if v is not ...}
        (out / "result.json").write_text(json.dumps(result))
        return pipeline.read_result(out, N, BASE)

    def test_a_good_result(self):
        """P10 (v1 signature `read_result(out, number, base)`): the four keys pass."""
        self.assertEqual(self.read(), self.GOOD)
        self.assertEqual(self.read(status="stuck", report="x" * 10_000)["status"], "stuck")

    def test_a_result_out_of_its_schema(self):
        """P10/T5/11: exact keys {issue, base, status, report}; issue == number; base == AGENT_BASE (not the file's
        claim); status ready/stuck; report a str ≤ 10 000 chars; anything else refused (Stuck)."""
        for change in (dict(report=...), dict(status=...), dict(issue=...), dict(base=...),
                       dict(base_sha={"mac": "1" * 40}), dict(branch=BRANCH), dict(extra=1), dict(issue=8),
                       dict(issue="9"), dict(issue=9.0), dict(issue=True), dict(base="release-0.7.8"),
                       dict(status="merged"), dict(status="READY"), dict(report=None), dict(report=["x"]),
                       dict(report="x" * 10_001)):
            with self.subTest(change=change), self.assertRaises(pipeline.Stuck):
                self.read(**change)

    def test_result_json_size_and_kind(self):
        """P10: result.json ≤ 64 KiB, a regular file (lstat): a symlink or a directory is refused."""
        out = self.tmp / "out"
        out.mkdir()
        (out / "result.json").write_text(json.dumps(self.GOOD) + " " * 65_536)
        with self.assertRaises(pipeline.Stuck):
            pipeline.read_result(out, N, BASE)
        (self.tmp / "real.json").write_text(json.dumps(self.GOOD))
        (out / "result.json").unlink()
        (out / "result.json").symlink_to(self.tmp / "real.json")
        with self.assertRaises(pipeline.Stuck):
            pipeline.read_result(out, N, BASE)
        (out / "result.json").unlink()
        (out / "result.json").mkdir()
        with self.assertRaises(pipeline.Stuck):
            pipeline.read_result(out, N, BASE)


class Source(unittest.TestCase):
    def test_nothing_merges_marks_ready_or_deletes_a_branch(self):
        """P2/P12/§2: no merge, no auto-merge, no ready, no PATCH of a PR, no branch deletion, no force push, no
        finish, no queue and no Core pairing left in pipeline.py."""
        text = code_of(HERE / "pipeline.py")
        for word in ("/merge", "markPullRequestReadyForReview", "enablePullRequestAutoMerge", "--delete",
                     "git/refs/heads", "--finish", "agent:queued", "agent:merging", "agent:working", "agent:done",
                     "notes.json", "AllInOneIME-Core", "core.bundle", "timelineItems", "PATCH", "required-checks.json"):
            with self.subTest(word=word):
                self.assertFalse(word in text, f"pipeline.py still has {word!r}")
        for name in ("finish", "finish_all", "pin_commit", "open_release", "newer_releases", "approval", "claim",
                     "ensure_pr", "set_draft", "report", "say_note", "merge_pr"):
            with self.subTest(name=name):
                self.assertFalse(hasattr(pipeline, name), f"pipeline.{name} is still there")
        self.assertFalse(re.search(r"'fetch'[^\n]*'--tags'", text), "P6: the base is fetched without --tags")
        self.assertFalse(re.search(r"'push'[^\n]*'(?:-f|--force|\+)", text), "never a plain force push")

    def test_usage_names_the_three_commands(self):
        """P13: `gate ISSUE`, `build ISSUE OUT`, `publish ISSUE OUT`; nothing else."""
        self.assertEqual(re.findall(r"\b(gate|build|publish|read|report|--finish)\b", pipeline.USAGE),
                         ["gate", "build", "publish"])


if __name__ == "__main__":
    unittest.main(verbosity=1)
