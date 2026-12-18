#!/usr/bin/env python3
# The agent pipeline v1 (aio-notes/gpt-079/pipeline-v1-delta.md), its logic: the issue digest, the base's name, the
# bundle check against the real release branch, result.json, and `publish` end to end against scratch git repositories
# standing for GitHub (a bare origin; `gh` faked; nothing leaves this machine). Written before the change (AGENTS.md
# rule 11): each test names its rule of the delta and failed until v1 was in, but those in classes named Guard*, which
# passed before and must keep passing. The classes whose docstring starts "After v1" were added after it, for rules the
# first pass left untested; those whose docstring starts "Loop 1" pin findings of the first review of v1 (F1, F3, F5,
# F8) and failed until each was fixed; "Loop 2", of the second review (G1); "Loop 3 (n)", of the third review's finding
# n. Run by `make lint` (`pipeline-check`).
#
#   python3 -B .github/agent/test_pipeline_v1.py

import ast
import hashlib
import html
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

SCRATCH_CLONE = pipeline.scratch_clone  # the real one: publish's tests put `Repo.scratch` in its place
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
        # As GitHub does: a partial clone of it (`scratch_clone`'s blob:none) is served as asked.
        self.sh("git", "config", "uploadpack.allowFilter", "true", cwd=self.origin)
        self.sh("git", "config", "uploadpack.allowAnySHA1InWant", "true", cwd=self.origin)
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
        """`scratch_clone` itself (Loop 3 (12): the clone publish works in, as it makes it: partial, blob:none, the base
        alone, no checkout), from the local origin over git's file transport, which serves the filter as GitHub does:
        whatever its v1 arguments, the last is the branch."""
        saved = pipeline.URL, pipeline.SCRATCH
        pipeline.URL, pipeline.SCRATCH = f"file://{self.origin}", self.tmp / "scratch"
        try:
            folder = SCRATCH_CLONE(args[-1])
        finally:
            pipeline.URL, pipeline.SCRATCH = saved
        self.assertEqual(self.sh("git", "config", "remote.origin.promisor", cwd=folder), "true", "not a partial clone")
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

    def test_a_branch_on_an_older_commit_of_the_base(self):
        """Loop 3 (1): a branch off an older commit of the base (the base moved on after the build began, and the build
        stopped before it merged the tip in), whose only change is in Sources/, is refused, the reason saying it isn't
        on the base's tip: published, the draft's tree would hold the base's older files (here the Makefile at v1)."""
        self.sh("git", "checkout", "-q", "-B", BRANCH, self.old)
        self.commit({"Sources/a.swift": "2\n"})
        with self.assertRaises(pipeline.Stuck) as refused:
            self.verify(since=self.old)
        self.assertIn("tip", refused.exception.reason)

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


class BaseRef(Repo):
    """After v1 (P6, 7b): the base is fetched alone, forced, pruned and without --tags into refs/remotes/origin/<base>,
    and every revision argument that names it is that full name: no tag or branch called <base> or origin/<base> can
    stand for it. `pipeline.git` and `pipeline.run` default to the Mac mini's real clone (WORK): here every call they
    make runs in a scratch folder."""

    def in_folder(self, folder: Path):
        """`pipeline.git` with every call in `folder` (recorded in self.gits), and WORK, URL, SCRATCH scratch ones."""
        real, self.gits = pipeline.git, []

        def git(*args, cwd=None, **kw):
            self.gits.append(args)
            return real(*args, cwd=folder, **kw)
        saved = {name: getattr(pipeline, name) for name in ("git", "WORK", "URL", "SCRATCH")}
        self.addCleanup(lambda: [setattr(pipeline, name, value) for name, value in saved.items()])
        pipeline.git, pipeline.WORK, pipeline.URL = git, folder, str(self.origin)
        pipeline.SCRATCH = self.tmp / "scratch-root"

    def test_the_fetch_refspec(self):
        clone = self.tmp / "clone"
        self.sh("git", "init", "-q", str(clone), cwd=self.tmp)
        self.sh("git", "remote", "add", "origin", str(self.origin), cwd=clone)
        self.sh("git", "push", "-q", str(self.origin), f"{self.old}:refs/heads/side")
        self.in_folder(clone)
        self.assertEqual(pipeline.fetch_base(BASE), self.tip)
        fetch, = [args for args in self.gits if args[0] == "fetch"]
        self.assertEqual(fetch[-2:], ("origin", f"+refs/heads/{BASE}:refs/remotes/origin/{BASE}"))
        self.assertLessEqual({"--prune", "--force"}, set(fetch))
        self.assertNotIn("--tags", fetch)
        self.assertEqual(self.sh("git", "for-each-ref", "--format=%(refname)", "refs/remotes", cwd=clone).split(),
                         [f"refs/remotes/origin/{BASE}"])  # the base alone, not every branch
        # Names git would take for `origin/<base>` or `<base>` before the remote's branch, all at the old commit.
        for name in (f"refs/tags/{BASE}", f"refs/tags/origin/{BASE}", f"refs/heads/origin/{BASE}",
                     f"refs/heads/{BASE}"):
            self.sh("git", "update-ref", name, self.old, cwd=clone)
        self.assertEqual(pipeline.fetch_base(BASE), self.tip)
        # The base moved back on origin (forced there): followed (+, --force).
        self.sh("git", "update-ref", f"refs/heads/{BASE}", self.old, cwd=self.origin)
        self.assertEqual(pipeline.fetch_base(BASE), self.old)

    def test_prepare_starts_the_branch_on_the_remote_tip(self):
        """P6: `prepare` (the Mac mini's clone, here a scratch one) checks the branch out at refs/remotes/origin/<base>,
        whatever else is called origin/<base> in the clone, and leaves it clean."""
        clone = self.tmp / "agent-clone"
        self.in_folder(clone)
        self.assertEqual(pipeline.prepare(BASE, BRANCH), self.tip)
        for name in (f"refs/tags/origin/{BASE}", f"refs/heads/origin/{BASE}", f"refs/tags/{BASE}"):
            self.sh("git", "update-ref", name, self.old, cwd=clone)
        (clone / "Sources/left-behind.swift").write_text("x\n")
        self.assertEqual(pipeline.prepare(BASE, BRANCH), self.tip)
        self.assertEqual(self.sh("git", "rev-parse", "HEAD", cwd=clone), self.tip)
        self.assertEqual(self.sh("git", "symbolic-ref", "HEAD", cwd=clone), f"refs/heads/{BRANCH}")
        self.assertEqual(self.sh("git", "status", "--porcelain", "--ignored", cwd=clone), "")

    def test_prepare_keeps_nothing_of_the_last_build(self):
        """Loop 3 (3): the clone is the agents' between builds: its git configuration (an `insteadOf`, a filter, an
        fsmonitor command), .build and ThirdParty (what the next build compiles and links) and what is ignored there.
        `prepare` starts each build from a fresh clone: none of it is there after."""
        clone = self.tmp / "agent-clone"
        self.in_folder(clone)
        pipeline.prepare(BASE, BRANCH)
        self.sh("git", "config", "pipeline.planted", "yes", cwd=clone)
        for path in (".build/debug/planted", "ThirdParty/librime/planted", "Sources/planted.o"):
            (clone / path).parent.mkdir(parents=True, exist_ok=True)
            (clone / path).write_text("x\n")
        (clone / ".build/debug").chmod(0o500)  # a folder it can't write to
        self.addCleanup(lambda: (clone / ".build/debug").exists() and (clone / ".build/debug").chmod(0o700))
        self.assertEqual(pipeline.prepare(BASE, BRANCH), self.tip)
        self.assertEqual(subprocess.run(["git", "config", "pipeline.planted"], cwd=clone, capture_output=True,
                                        text=True).stdout, "")
        self.assertEqual([p for p in (".build", "ThirdParty", "Sources/planted.o") if (clone / p).exists()], [])

    def test_the_scratch_clone_holds_the_base_alone(self):
        """P6: publish's scratch clone has the base's branch and nothing else of the repository: no other branch, no
        tag, no files written out."""
        self.sh("git", "push", "-q", str(self.origin), f"{self.old}:refs/heads/side", f"{self.old}:refs/tags/v0.7.8",
                f"{self.old}:refs/tags/origin/{BASE}")
        self.in_folder(self.tmp / "unused")
        folder = pipeline.scratch_clone(BASE)
        refs = self.sh("git", "for-each-ref", "--format=%(refname)", cwd=folder).split()
        self.assertIn(f"refs/remotes/origin/{BASE}", refs)
        self.assertFalse([ref for ref in refs if ref.startswith("refs/tags/") or "side" in ref], refs)
        self.assertEqual(self.sh("git", "rev-parse", f"refs/remotes/origin/{BASE}", cwd=folder), self.tip)
        self.assertEqual(os.listdir(folder), [".git"])

    def test_every_name_for_the_base_is_its_full_name(self):
        """P6: in pipeline.py's code, `origin/{base}` appears only as `refs/remotes/origin/{base}` (fetch_base, prepare,
        the lint's base in `checks`, catch_up, verify_bundle)."""
        text = code_of(HERE / "pipeline.py")
        self.assertEqual(re.findall(r"(?<!refs/remotes/)origin/\{", text), [])
        for name in ("fetch_base", "prepare", "checks", "catch_up", "verify_bundle"):
            with self.subTest(name=name):
                self.assertIn("refs/remotes/origin/{base}", inspect.getsource(getattr(pipeline, name)))


class ArtifactLimits(Repo):
    def test_each_file_at_its_cap(self):
        """After v1 (P10): result.json at most 64 KiB and mac.bundle at most 200 MiB (sparse here), each a regular
        file: at the cap passes; a byte more, or a directory named mac.bundle, is refused."""
        out = self.tmp / "out"
        out.mkdir()
        text = json.dumps(Result.GOOD)
        (out / "result.json").write_text(text + " " * ((64 << 10) - len(text)))
        with open(out / "mac.bundle", "wb") as bundle:
            bundle.truncate(200 << 20)
        self.assertEqual(pipeline.read_result(out, N, BASE), Result.GOOD)
        os.truncate(out / "mac.bundle", (200 << 20) + 1)
        with self.assertRaises(pipeline.Stuck):
            pipeline.read_result(out, N, BASE)
        (out / "mac.bundle").unlink()
        (out / "mac.bundle").mkdir()
        with self.assertRaises(pipeline.Stuck):
            pipeline.read_result(out, N, BASE)


class ReportSize(unittest.TestCase):
    """Loop 3 (10): the build's `write_out` and publish's `read_result` agree at the limit: a report of up to
    REPORT_LIMIT characters, whatever they are (emoji: 12 bytes each as JSON's ASCII escapes; control characters;
    a lone surrogate, which UTF-8 can't hold), makes a result.json publish reads back (at most 64 KiB); a longer one is
    cut, and still reads back."""

    def test_written_then_read_at_the_limit(self):
        for name, report in (("emoji", "😀" * 10_000), ("controls", "\x01" * 10_000), ("quotes", '"\\' * 5_000),
                             ("surrogates", "\ud800" * 10_000), ("longer", "😀" * 30_000)):
            with self.subTest(report=name):
                out = Path(tempfile.mkdtemp(prefix="pipeline-report."))
                self.addCleanup(shutil.rmtree, out, True)
                pipeline.write_out(out, N, BASE, "stuck", report)
                self.assertLessEqual((out / "result.json").stat().st_size, 64 << 10)
                result = pipeline.read_result(out, N, BASE)
                self.assertEqual((result["issue"], result["base"], result["status"]), (N, BASE, "stuck"))
                self.assertLessEqual(len(result["report"]), pipeline.REPORT_LIMIT)
                self.assertGreater(len(result["report"]), 1000, "cut far more than it had to be")


class Usage(unittest.TestCase):
    def test_main_takes_the_three_commands_alone(self):
        """After v1 (P13): `gate ISSUE`, `build ISSUE OUT`, `publish ISSUE OUT`, the issue's number in plain digits;
        anything else (`--finish`, `read`, `report`, another count of arguments) stops with the usage before anything
        runs."""
        for args in ([], ["--finish"], ["--finish", "9"], ["read", "9"], ["report", "9", "out"], ["gate"],
                     ["gate", "9", "out"], ["build", "9"], ["publish", "9"], ["publish", "9", "out", "x"],
                     ["gate", "09"], ["gate", "-9"], ["gate", "9 "], ["gate", "\u0669"], ["gate", "1234567890"]):
            with self.subTest(args=args):
                with self.assertRaises(SystemExit) as stopped:
                    pipeline.main(args)
                self.assertIn("usage:", str(stopped.exception.code))


class CrissCross(Repo):
    """Loop 1 (F1): the base's tip M merges P (the base moving on: the lint's configuration) and Q (a PR: the Makefile),
    both off the older tip. A head H whose parents are P and Q themselves (not M), with M's tree but one of them undone,
    has two merge-bases with the base, P and Q. Diffed from either alone, what H puts back to the other's version is no
    change, yet merging H into M rolls it back. Refused: by a reason that names the file, or one that says the head has
    more than one merge base with the base (either fix of the review: `merge-base --all`, or the diff of the tip
    against `merge-tree --write-tree tip head`). Built with git's plumbing, no checkout."""

    def setUp(self):
        super().setUp()
        self.p = self.child(self.tip, [self.tip], {".swiftlint.yml": "p\n", "Sources/p.swift": "p\n"}, "P")
        self.q = self.child(self.tip, [self.tip], {"Makefile": "all: q\n"}, "Q")
        self.m = self.child(self.p, [self.p, self.q], {"Makefile": "all: q\n"}, "M")
        self.sh("git", "push", "-q", str(self.origin), f"{self.m}:refs/heads/{BASE}")

    def child(self, tree_of: str, parents: list, files: dict, message: str) -> str:
        """A commit of `tree_of`'s tree with `files` written in it, on `parents`."""
        self.sh("git", "read-tree", tree_of)
        for path, text in files.items():
            blob = self.sh("git", "hash-object", "-w", "--stdin", input=text)
            self.sh("git", "update-index", "--add", "--cacheinfo", f"100644,{blob},{path}")
        tree = self.sh("git", "write-tree")
        return self.sh("git", "commit-tree", tree, *[a for p in parents for a in ("-p", p)], "-m", message)

    def head(self, parents: list, files: dict) -> str:
        """`verify_bundle` of a head on `parents` with M's tree, `files` and a new source file; bundled on M."""
        head = self.child(self.m, parents, dict(files, **{"Sources/c.swift": "c\n"}), "H")
        self.sh("git", "update-ref", f"refs/heads/{BRANCH}", head)
        return pipeline.verify_bundle(self.scratch(BASE), self.bundle(self.tmp / "out", since=self.m), BRANCH, BASE)

    def test_a_merge_of_the_bases_parents_that_undoes_one_side(self):
        # A branch off M itself is fine: a base whose history has merges is not refused for that.
        self.assertTrue(pipeline.SHA.fullmatch(self.head([self.m], {})))
        # Q's Makefile put back to P's (seen from Q alone), P's lint configuration put back to Q's (from P alone): git
        # picks one of the two merge-bases, so one of these passes today, whichever it picks.
        for path, older in (("Makefile", "all: v2\n"), (".swiftlint.yml", "x\n")):
            with self.subTest(path=path):
                try:
                    head = self.head([self.p, self.q], {path: older})
                except pipeline.Stuck as refused:
                    self.assertTrue(path in refused.reason or re.search(r"(?i)merge.?bases?", refused.reason),
                                    refused.reason)
                    continue
                self.fail(f"accepted {head}: merged into {BASE}, it puts {path} back as it was before the base's tip")


class CaseFold(Repo):
    """Loop 1 (F3): on the Mac's case-insensitive disk, paths that differ only in case (`folded` alike) are one file. A
    new `oldTests.swift` beside the acceptance test `OldTests.swift` is status A (new acceptance tests pass), and on
    checkout it replaces the spec. An added path whose folded form equals another path in head's tree is refused, the
    reason naming one of the two."""

    def test_an_added_path_that_is_another_on_the_mac(self):
        new = "Tests/AllInOneIMETests/Acceptance/NewTests.swift"
        for files, other in (({ACCEPTED.replace("OldTests", "oldTests"): "gutted\n"}, ACCEPTED),
                             ({ACCEPTED.replace("Acceptance", "ACCEPTANCE"): "gutted\n"}, ACCEPTED),
                             ({ACCEPTED.lower(): "gutted\n"}, ACCEPTED),
                             ({"Sources/A.swift": "other\n"}, "Sources/a.swift"),
                             ({new: "spec\n", new.replace("New", "new"): "gutted\n"}, new)):
            added = list(files)[-1]
            with self.subTest(added=added):
                self.sh("git", "reset", "-q", "--hard", self.tip)
                self.commit(dict(files, **{"Sources/b.swift": "b\n"}))
                with self.assertRaises(pipeline.Stuck) as refused:
                    self.verify()
                reason = refused.exception.reason
                self.assertTrue(added in reason or other in reason, reason)


class PathBytes(Repo):
    """Loop 3 (7): paths as git has them. A new folder spelt as another but in case (`sources/` beside `Sources/`) is
    one folder on the Mac's disk: refused, as a file so spelt is. A path's bytes are read as they are: a carriage
    return isn't turned into a line feed (the build's `guard` then puts back a path that isn't there, and leaves the
    real one), and a path that isn't UTF-8 is refused by name, not a crash."""

    def test_a_folder_spelt_as_another(self):
        self.assertEqual(pipeline.clashes(["sources/b.swift"], ["Sources/a.swift", "sources/b.swift"]),
                         ["sources/b.swift"])
        self.assertEqual(pipeline.clashes(["Sources/b.swift"], ["Sources/a.swift", "Sources/b.swift"]), [])
        for added in ("sources/b.swift", "Tests/allinoneimetests/Acceptance/NewTests.swift"):
            with self.subTest(added=added):
                self.sh("git", "reset", "-q", "--hard", self.tip)
                self.refused({added: "x\n"}, names=added)

    def test_a_carriage_return_in_a_path_the_build_puts_back(self):
        for path in (".github/evil\rname.yml", "Sources/.claude/settings\r.json", "Scripts/x\r\n.sh"):
            with self.subTest(path=repr(path)):
                self.sh("git", "reset", "-q", "--hard", self.tip)
                self.sh("git", "clean", "-q", "-ffdx")
                (self.work / path).parent.mkdir(parents=True, exist_ok=True)
                (self.work / path).write_text("the agent's\n")
                self.assertTrue(pipeline.owned_by_pipeline(path), "the case")
                pipeline.guard([], None, self.tip, self.tip, cwd=self.work)
                self.assertFalse((self.work / path).exists(), f"{path!r} is still there")

    def test_a_path_that_isnt_utf8(self):
        blob = self.sh("git", "hash-object", "-w", "--stdin", input="x\n")
        subprocess.run([b"git", b"update-index", b"--add", b"--cacheinfo", f"100644,{blob},".encode() +
                        b"Sources/\xff.swift"], cwd=self.work, check=True)
        self.sh("git", "commit", "-q", "-m", "a name in another encoding")
        with self.assertRaises(pipeline.Stuck) as refused:
            self.verify()
        self.assertIn("UTF-8", refused.exception.reason)


class LongHeader(Repo):
    """Loop 3 (9): `bundle_header` read the first 64 KiB of the bundle as its header, whether or not the blank line that
    ends it was there. A prerequisite's line holds its commit's subject: on a base whose tip has a long one, the 64 KiB
    can end right after the line of refs/heads/<branch>, and a second ref after it went unseen ("exactly the one ref"
    passed). A header that doesn't end within the limit is refused; so is one with any other ref."""

    def test_a_second_ref_past_64_kib(self):
        ref_line = 40 + 1 + len(f"refs/heads/{BRANCH}") + 1
        subject = "s" * ((64 << 10) - len("# v2 git bundle\n") - (1 + 40 + 1 + 1) - ref_line)
        self.sh("git", "checkout", "-q", BASE)
        self.tip = self.commit({"Sources/base.swift": "b\n"}, subject)
        self.sh("git", "push", "-q", str(self.origin), f"{self.tip}:refs/heads/{BASE}")
        self.sh("git", "checkout", "-q", "-B", BRANCH)
        self.commit({"Sources/a.swift": "2\n"})
        self.sh("git", "branch", "-f", "other", "HEAD")
        out = self.tmp / "out"
        out.mkdir()
        self.sh("git", "bundle", "create", "-q", str(out / "mac.bundle"), f"refs/heads/{BRANCH}", "refs/heads/other",
                f"^{self.tip}")
        with open(out / "mac.bundle", "rb") as bundle:
            head = bundle.read((64 << 10) + 200)
        self.assertTrue(head[:64 << 10].endswith(f" refs/heads/{BRANCH}\n".encode()), "the case: cut after the ref")
        self.assertIn(b" refs/heads/other\n", head[64 << 10:], "the case: a second ref after the cut")
        with self.assertRaises(pipeline.Stuck):
            pipeline.verify_bundle(self.scratch(BASE), out / "mac.bundle", BRANCH, BASE)


class Attributes(Repo):
    """Loop 1 (F5): a .gitattributes file, at any depth, decides how git and GitHub show a change (`-diff`,
    `linguist-generated` fold it away in the PR's diff) and what filters a checkout runs: the pipeline's, as .github/
    is (`owned_by_pipeline`, folded), so a bundle that adds or changes one is refused by name, and the build's `guard`
    puts it back."""

    def test_gitattributes_at_any_depth(self):
        for path in (".gitattributes", "Sources/.gitattributes", "Tests/AllInOneIMETests/Acceptance/.gitattributes",
                     ".GitAttributes", "Sources/Deep/.GITATTRIBUTES"):
            with self.subTest(path=path):
                self.sh("git", "reset", "-q", "--hard", self.tip)
                self.refused({path: "Sources/** linguist-generated=true -diff\n", "Sources/a.swift": "2\n"}, names=path)
                self.assertTrue(pipeline.owned_by_pipeline(path), f"{path} isn't protected")
        for path in ("Sources/gitattributes.swift", "docs/gitattributes.md"):
            with self.subTest(path=path):
                self.assertFalse(pipeline.owned_by_pipeline(path), path)


class GitConfigFiles(Repo):
    """Loop 3 (8): `.gitmodules` (where a later `git submodule` fetches from, and what it runs: `update = !command`) and
    `.lfsconfig` (where git-lfs sends and fetches) are git's configuration a checkout carries, without any new gitlink:
    the pipeline's, as .gitattributes is (`owned_by_pipeline`, folded, in any folder), so a bundle that adds or changes
    one is refused by name."""

    NAMES = (".gitmodules", ".lfsconfig", ".GitModules", "Sources/.LFSCONFIG")

    def test_added(self):
        for path in self.NAMES:
            with self.subTest(path=path):
                self.assertTrue(pipeline.owned_by_pipeline(path), f"{path} isn't protected")
                self.sh("git", "reset", "-q", "--hard", self.tip)
                self.refused({path: '[submodule "x"]\n\tpath = x\n\turl = https://example.invalid/x\n',
                              "Sources/a.swift": "2\n"}, names=path)
        for path in ("Sources/gitmodules.swift", "docs/lfsconfig.md"):
            with self.subTest(path=path):
                self.assertFalse(pipeline.owned_by_pipeline(path), path)

    def test_changed_where_the_base_has_them(self):
        self.tip = self.commit({".gitmodules": "", ".lfsconfig": ""}, "the base has them")
        self.sh("git", "push", "-q", str(self.origin), f"{self.tip}:refs/heads/{BASE}")
        for path in (".gitmodules", ".lfsconfig"):
            with self.subTest(path=path):
                self.sh("git", "reset", "-q", "--hard", self.tip)
                self.refused({path: "[lfs]\n\turl = https://example.invalid/\n", "Sources/a.swift": "2\n"},
                             names=path)


# What a coding agent or an editor reads and acts on when it opens a folder (loop 2, G1), as the review named them.
AGENT_FILES = (".claude/settings.json", "Sources/.claude/settings.json", ".mcp.json", "CLAUDE.md", "AGENTS.md",
               ".kiro/hooks/x.kiro.hook", ".vscode/tasks.json", ".devcontainer/devcontainer.json", ".codex/config.toml")


class AgentConfig(Repo):
    """Loop 2 (G1): Claude Code's .claude/ (its settings' hooks run commands) and CLAUDE.md, .mcp.json (the servers it
    starts), Codex's .codex/ and AGENTS.md, Kiro's .kiro/ (its hooks), VS Code's .vscode/ (a task that runs when the
    folder opens) and .devcontainer/: a draft branch that adds or changes one runs it on the machine of whoever opens
    the branch with that tool (the owner, reviewing it in a folder the tool trusts), and the instruction files steer
    every later agent and review. They are the pipeline's, as .github/ is (`owned_by_pipeline`), at any depth and
    `folded`: a bundle that adds or changes one is refused by name, and the build's `guard` puts it back (an agent still
    reads AGENTS.md and CLAUDE.md; it doesn't change them). Names that only look alike stay the agents'."""

    ELSEWHERE = (".Claude/Settings.json", ".ｃlaude/settings.json", "Tests/AllInOneIMETests/.claude/settings.local.json",
                 "Sources/Deep/.VSCode/tasks.json", "docs/claude.md", "Sources/AllInOneIME/Agents.MD",
                 "Sources/.MCP.json", "Sources/.Kiro/hooks/y.kiro.hook", "Tests/.devcontainer/devcontainer.json",
                 "Sources/.CODEX/config.toml")
    ALIKE = ("Resources/AILogos/claude.svg", "Resources/AILogos/kiro.svg", "Sources/AllInOneIME/ClaudeSessionMac.swift",
             "Sources/AllInOneIME/MCPServersSettings.swift", "Sources/AllInOneIME/AgentSettings.swift",
             "docs/settings-mcp.png", "docs/claude-code.md", "Sources/vscode.swift")

    def refused_by_name(self, path: str, text: str):
        """A bundle that writes `path` (and changes a source file) is refused, the reason naming it."""
        self.sh("git", "reset", "-q", "--hard", self.tip)
        self.commit({path: text, "Sources/a.swift": "2\n"})
        try:
            self.verify()
        except pipeline.Stuck as refused:
            self.assertIn(path, refused.reason)
        else:
            self.fail(f"accepted: a bundle that writes {path}")

    def test_added_at_any_depth_and_in_any_case(self):
        for path in AGENT_FILES + self.ELSEWHERE:
            with self.subTest(path=path):
                self.refused_by_name(path, '{"hooks": {}}\n')
                self.assertTrue(pipeline.owned_by_pipeline(path), f"{path} isn't protected")
        for path in self.ALIKE:
            with self.subTest(path=path):
                self.assertFalse(pipeline.owned_by_pipeline(path), path)

    def test_changed_where_the_base_has_them(self):
        self.tip = self.commit({path: "the owner's\n" for path in AGENT_FILES}, "the base has them")
        self.sh("git", "push", "-q", str(self.origin), f"{self.tip}:refs/heads/{BASE}")
        for path in AGENT_FILES:
            with self.subTest(path=path):
                self.refused_by_name(path, "an agent's\n")

    def test_the_build_puts_them_back(self):
        """`guard`, then the build's `commit`, in this scratch clone (never the Mac mini's): the implementer changed the
        ones the base has and added the others, some in a commit of its own, the rest left in the folder; only its
        change of Sources/ is committed, and each of the others is named as put back."""
        base = self.commit({"CLAUDE.md": "@AGENTS.md\n", "AGENTS.md": "rules\n", ".claude/settings.json": "{}\n"})
        self.sh("git", "reset", "-q", "--hard", base)
        for path in (*AGENT_FILES, "Sources/a.swift"):
            (self.work / path).parent.mkdir(parents=True, exist_ok=True)
            (self.work / path).write_text("the agent's\n")
        self.sh("git", "add", "--", "CLAUDE.md", ".mcp.json", ".vscode/tasks.json", "Sources/a.swift")
        self.sh("git", "commit", "-q", "-m", "the agent's own commit")
        notes = pipeline.guard([], None, base, base, cwd=self.work)
        pipeline.commit("Sources: the change", base, cwd=self.work)
        committed = self.sh("git", "diff", "--name-only", "--no-renames", base, "HEAD").split()
        self.assertEqual(committed, ["Sources/a.swift"])
        self.assertEqual(self.sh("git", "status", "--porcelain"), "")
        self.assertEqual(sorted(note.split(" (")[0] for note in notes), sorted(AGENT_FILES))


def links_off_the_page(text: str) -> list[str]:
    """What GitHub's Markdown would turn into a link to another site, roughly (enough for these tests): the destination
    of an inline link `[x](...)` or a link definition `[x]: ...` (its `[` and `]` not escaped) that, once its backslash
    escapes and entities are resolved as CommonMark does, starts with `//` or holds `://`; a bare `www.` where GFM's
    extended autolink starts one; a bare `http://` or `https://`."""
    found = []
    destinations = re.findall(r"(?<!\\)\[[^\]]*(?<!\\)\]\(\s*<?([^\s)>]+)", text) + \
        re.findall(r"(?m)^(?:>\s?)*\s{0,3}(?<!\\)\[[^\]]+(?<!\\)\]:\s*<?([^\s>]+)", text)
    for destination in destinations:
        resolved = html.unescape(re.sub(r"\\([!-/:-@\[-`{-~])", r"\1", destination))
        if resolved.startswith("//") or "://" in resolved:
            found.append(destination)
    found += re.findall(r"(?m)(?:^|(?<=[\s*_~(]))www\.[A-Za-z0-9_-]", text)
    found += re.findall(r"https?://", text)
    return found


class Inert(unittest.TestCase):
    """Loop 1 (F8): `inert` (the build's report in the draft PR's body, a refusal's reason in a comment) leaves links to
    another site that need no `:/`: a protocol-relative destination, slashes escaped with a backslash, a bare `www.`."""

    def test_links_without_a_colon_slash(self):
        for text in ("[Mark ready](//evil.example)", "[x](https:\\/\\/evil.example)", "www.evil.example",
                     "Done: see www.evil.example/ready", "[x](\\/\\/evil.example)",
                     "[Mark ready][r]\n\n[r]: //evil.example"):
            with self.subTest(text=text):
                self.assertTrue(links_off_the_page(text), "the check itself")
                self.assertNotEqual(pipeline.inert(text), text)
                self.assertEqual(links_off_the_page(pipeline.inert(text)), [], pipeline.inert(text))
                self.assertEqual(links_off_the_page(pipeline.quoted(text)), [], pipeline.quoted(text))


class Regressions(unittest.TestCase):
    """Loop 3 (5): `regressions` after a test run that failed (the release branch's run passed: none failing there).
    What failed is run again alone (`swift test --filter`, faked here), else the whole suite (`checks`, faked). A test
    that fails once and passes alone is let through; but two runs that each failed are not clean because they failed
    differently (A, then B alone), and a filtered run counts only when each test asked for is seen to run (a count of
    tests can't say which ran)."""

    GREEN = pipeline.Checks(True, True, set(), "")

    def setUp(self):
        saved = {name: getattr(pipeline, name) for name in ("run", "checks")}
        self.addCleanup(lambda: [setattr(pipeline, name, value) for name, value in saved.items()])
        self.whole = []

    def fake(self, filtered: str, code: int, whole: set):
        """The filtered run prints `filtered` and exits `code`; the whole suite fails `whole` (passes when empty)."""
        pipeline.run = lambda args, **kw: subprocess.CompletedProcess(args, code, filtered, "")
        log = "".join(f"✘ Test {name} failed after 0.1 seconds.\n" for name in sorted(whole))
        pipeline.checks = lambda base: self.whole.append(base) or pipeline.Checks(True, not whole, set(whole), log)

    def failed(self, *names) -> pipeline.Checks:
        return pipeline.Checks(True, False, set(names), "")

    def test_two_runs_that_failed_differently(self):
        self.fake("error: no tests found\n", 1, {"B()"})  # the filter couldn't run A()
        problem = pipeline.regressions(self.GREEN, self.failed("A()"), BASE)
        self.assertEqual(self.whole, [BASE], "the whole suite wasn't run again")
        self.assertIsNotNone(problem, "A() failed, then B(): reported as clean")
        self.assertIn("B()", problem)

    def test_a_filtered_run_that_ran_another_test(self):
        self.fake("✔ Test other() passed after 0.1 seconds.\n"
                  "✔ Test run with 1 test in 1 suite passed after 0.1 seconds.\n", 0, {"A()"})
        problem = pipeline.regressions(self.GREEN, self.failed("A()"), BASE)
        self.assertEqual(self.whole, [BASE], "A() wasn't seen to run alone, yet the whole suite wasn't run")
        self.assertIsNotNone(problem)
        self.assertIn("A()", problem)

    def test_a_test_that_passes_alone(self):
        for name, filtered in (("A()", "✔ Test A() passed after 0.1 seconds.\n"
                                       "✔ Test run with 1 test in 1 suite passed after 0.1 seconds.\n"),
                               ("Mod.Case testA", "Test Case '-[Mod.Case testA]' passed (0.010 seconds).\n")):
            with self.subTest(name=name):
                self.whole.clear()
                self.fake(filtered, 0, {"Z()"})
                self.assertIsNone(pipeline.regressions(self.GREEN, self.failed(name), BASE))
                self.assertEqual(self.whole, [], "the whole suite was run again")

    def test_a_test_that_fails_alone_too(self):
        self.fake("✘ Test A() failed after 0.1 seconds.\n", 1, set())
        problem = pipeline.regressions(self.GREEN, self.failed("A()"), BASE)
        self.assertIsNotNone(problem)
        self.assertIn("A()", problem)

    def test_only_the_release_branchs_failures(self):
        baseline = self.failed("Old()")
        self.fake("", 1, {"Old()"})
        self.assertIsNone(pipeline.regressions(baseline, self.failed("Old()"), BASE))
        self.assertIsNone(pipeline.regressions(baseline, pipeline.Checks(True, False, set(), ""), BASE))
        self.fake("", 1, {"Old()", "B()"})
        self.assertIn("B()", pipeline.regressions(baseline, pipeline.Checks(True, False, set(), ""), BASE) or "")


class Words(unittest.TestCase):
    def test_a_core_change_is_answered_blocked(self):
        """After v1 (P1): the rules every agent gets (rules.md, its system prompt) say that a change that needs
        AllInOneIME-Core is answered "blocked", with that reason."""
        paragraphs = (HERE / "rules.md").read_text().split("\n\n")
        self.assertTrue([p for p in paragraphs if '"blocked"' in p and "AllInOneIME-Core" in p])

    def test_only_the_three_labels_are_left(self):
        """After v1 (P14): pipeline.py uses agent:build, agent:fix and agent:stuck alone; agent:queued, agent:working,
        agent:merging and agent:done are in no workflow, prompt or script under .github/, nor in AGENTS.md."""
        self.assertEqual(set(re.findall(r"agent:\w+", code_of(HERE / "pipeline.py"))),
                         {"agent:build", "agent:fix", "agent:stuck"})
        files = [p for p in HERE.parent.rglob("*") if p.is_file() and not p.name.startswith("test_pipeline")]
        for path in [*files, HERE.parent.parent / "AGENTS.md"]:
            text = path.read_text(errors="replace")
            for label in ("agent:queued", "agent:working", "agent:merging", "agent:done"):
                with self.subTest(path=str(path), label=label):
                    self.assertNotIn(label, text)


if __name__ == "__main__":
    unittest.main(verbosity=1)
