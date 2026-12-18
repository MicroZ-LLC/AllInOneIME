#!/usr/bin/env python3
# The agent pipeline's own logic, offline (no GitHub, no network, no agents): that no command but git and gh gets a
# token, the agents none of the runner's variables, and the Mac mini's job no App variable; the bundles `publish`
# accepts and those it refuses (`verify_bundle`) and what is put back in the clone (`guard`, `keep_tests`), in scratch
# git repositories; the push, which only creates a branch; and `scrub`. Run by `make lint` (`pipeline-check`).
#
#   python3 -B .github/agent/test_pipeline.py

import importlib.util
import os
import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
os.environ.setdefault("GITHUB_REPOSITORY", "MicroZ-LLC/AllInOneIME")
spec = importlib.util.spec_from_file_location("pipeline", HERE / "pipeline.py")
pipeline = importlib.util.module_from_spec(spec)
spec.loader.exec_module(pipeline)

A = "a" * 40
BRANCH = "0.7.9/issue-9"


class Scratch(unittest.TestCase):
    """A scratch folder, and git that reads no configuration of this machine's."""

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="pipeline-test."))
        self.saved = {name: os.environ.get(name) for name in ("GIT_CONFIG_GLOBAL", "GIT_CONFIG_NOSYSTEM",
                                                               "GIT_AUTHOR_NAME", "GIT_AUTHOR_EMAIL",
                                                               "GIT_COMMITTER_NAME", "GIT_COMMITTER_EMAIL")}
        os.environ.update(GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_NOSYSTEM="1", GIT_AUTHOR_NAME="test",
                          GIT_AUTHOR_EMAIL="test@example.invalid", GIT_COMMITTER_NAME="test",
                          GIT_COMMITTER_EMAIL="test@example.invalid")

    def tearDown(self):
        for name, value in self.saved.items():
            if value is None:
                os.environ.pop(name, None)
            else:
                os.environ[name] = value
        shutil.rmtree(self.tmp, ignore_errors=True)


class Tokens(unittest.TestCase):
    """(a) No command but git and gh gets a token; git never the issue's; the build phase has no App variable."""

    def setUp(self):
        self.calls, self.popen = [], pipeline.subprocess.Popen
        test = self

        class Fake:
            returncode, pid = 0, 0

            def __init__(self, args, env=None, **kw):
                test.calls.append((args, env))

            def communicate(self, input=None, timeout=None):
                return "", ""

        pipeline.subprocess.Popen = Fake
        os.environ.update(GH_TOKEN="ghs_issue000", GITHUB_TOKEN="ghs_issue000", AGENT_APP_TOKEN="ghs_app111")

    def tearDown(self):
        pipeline.subprocess.Popen = self.popen
        for name in ("GH_TOKEN", "GITHUB_TOKEN", "AGENT_APP_TOKEN"):
            os.environ.pop(name, None)

    def test_only_gh_gets_a_token(self):
        pipeline.PROMPTS.update(verify="x", rules="y")
        pipeline.checks("release-0.7.9")
        pipeline.retest({"A/b"}, pipeline.tokenless_env())
        with self.assertRaises(ValueError):  # the build reads the issue anonymously; the fake curl answers nothing
            pipeline.fetch_issue(9)
        pipeline.git("status")
        pipeline.run(["make", "test"])
        pipeline.run(["python3", "Scripts/changelog.py", "check"])
        with self.assertRaises(pipeline.Stuck):
            pipeline.agent("verify", "verdict")
        pipeline.push("HEAD:refs/heads/x", cwd=Path("."))
        pipeline.gh_run("api", "user")
        pipeline.gh_run("api", "user", app=True)
        self.assertEqual([env["GH_TOKEN"] for args, env in self.calls if args[0] == "gh"],
                         ["ghs_issue000", "ghs_app111"])  # the issue's token, then the App's when asked
        commands = {args[0] for args, _ in self.calls}
        self.assertTrue({"make", "swift", "claude", "git", "gh", "python3", "curl"} <= commands, commands)
        for args, env in self.calls:
            self.assertIsNotNone(env, args)  # never the whole environment
            values = " ".join(env.values())
            if args[0] == "gh":
                self.assertNotIn("GITHUB_TOKEN", env)
                continue
            self.assertFalse(set(env) & {"GH_TOKEN", "GITHUB_TOKEN", "AGENT_APP_TOKEN"}, args)
            self.assertNotIn("ghs_issue000", values, args)
            if args[1:4] != ["-c", "core.hooksPath=/dev/null", "push"]:
                self.assertNotIn(pipeline.basic_auth("ghs_app111"), values, args)

    # T12 (after v1): an agent's environment is the allowlist (ENV) alone: no token, no App or Actions variable, none of
    # the job's step files; and no command at all gets an ACTIONS_ variable or a step file.
    def test_the_agents_get_none_of_the_runners_variables(self):
        extra = dict(AGENT_APP_CLIENT_ID="Iv1.EXAMPLE", ACTIONS_RUNTIME_TOKEN="actionsEXAMPLE",
                     ACTIONS_ID_TOKEN_REQUEST_TOKEN="actionsEXAMPLE", GITHUB_OUTPUT="/nonexistent/output",
                     GITHUB_ENV="/nonexistent/env", GITHUB_PATH="/nonexistent/path")
        os.environ.update(extra)
        self.addCleanup(lambda: [os.environ.pop(name, None) for name in extra])
        pipeline.PROMPTS.update(implement="x", rules="y")
        with self.assertRaises(pipeline.Stuck):
            pipeline.agent("implement", "work")
        pipeline.checks("release-0.7.9")
        pipeline.gh_run("api", "user")
        (_, env), = [(args, env) for args, env in self.calls if args[0] == "claude"]
        self.assertLessEqual(set(env), set(pipeline.ENV) | {"AGENT_SCRATCH"})
        for name in env:
            self.assertFalse(name in ("GH_TOKEN", "GITHUB_TOKEN") or
                             name.startswith(("AGENT_APP", "ACTIONS_", "GITHUB_")), name)
        for args, env in self.calls:
            self.assertFalse([name for name in env if name.startswith("ACTIONS_") or
                              name in ("GITHUB_OUTPUT", "GITHUB_ENV", "GITHUB_PATH")], args)

    def test_build_refuses_an_app_variable(self):
        with self.assertRaises(SystemExit):
            pipeline.build(9, Path(tempfile.gettempdir()) / "pipeline-test-out")

    def test_the_build_job_holds_no_secret(self):
        text = (ROOT / ".github/workflows/agent.yml").read_text()
        build = text[text.index("\n  build:\n"):text.index("\n  publish:\n")]
        for word in ("secrets.", "create-github-app-token", "AGENT_APP", "AGENT_APP_TOKEN"):
            self.assertNotIn(word, build)
        self.assertIn("group: agent-build", build)


class Paths(unittest.TestCase):
    def test_acceptance_in_either_repository(self):
        for path in ("Tests/AllInOneIMECoreTests/Acceptance/Issue9Tests.swift",
                     "Tests/AllInOneIMETestSupport/Acceptance/X.swift", "Tests/AllInOneIMEMacTests/Acceptance/Y.swift",
                     "Tests/AllInOneIMERimeTests/Acceptance/Z.swift"):
            self.assertTrue(pipeline.is_acceptance(path), path)
        for path in ("Tests/AllInOneIMECoreTests/ComposerTests.swift", "Sources/Acceptance/A.swift",
                     "Core/Tests/AllInOneIMECoreTests/Acceptance/A.swift", "Tests/Acceptance.swift"):
            self.assertFalse(pipeline.is_acceptance(path), path)

    def test_what_the_pipeline_owns(self):
        self.assertTrue(pipeline.owned_by_pipeline(".github/workflows/quality.yml"))
        self.assertTrue(pipeline.owned_by_pipeline("Package.resolved"))
        self.assertFalse(pipeline.owned_by_pipeline("Sources/AllInOneIME/x.swift"))


class Guard(Scratch):
    """`guard` and `keep_tests` in a scratch git repository standing for the clone (passed as `cwd`: never the real
    one)."""

    def setUp(self):
        super().setUp()
        self.clone = self.tmp / "mac"
        self.write({"Sources/a.swift": "1", "Package.resolved": "{}", ".github/x.yml": "1",
                    "Tests/T/Acceptance/Old.swift": "1", "Tests/T/Unit.swift": "1"})
        subprocess.run(["git", "init", "-q", str(self.clone)], check=True)
        self.base = self.commit()

    def write(self, files):
        for path, text in files.items():
            (self.clone / path).parent.mkdir(parents=True, exist_ok=True)
            (self.clone / path).write_text(text)

    def commit(self):
        pipeline.git("add", "-A", cwd=self.clone)
        pipeline.git("commit", "-q", "-m", "base", cwd=self.clone)
        return pipeline.git("rev-parse", "HEAD", cwd=self.clone)

    def test_test_author_keeps_only_tests(self):
        self.write({"Tests/T/Acceptance/New.swift": "t", "Sources/a.swift": "changed"})
        files, commit = pipeline.keep_tests("Tests: new", self.base, cwd=self.clone)
        self.assertEqual(files, ["Tests/T/Acceptance/New.swift"])
        self.assertIsNotNone(commit)
        self.assertEqual(commit, pipeline.git("rev-parse", "HEAD", cwd=self.clone))
        self.assertEqual((self.clone / "Sources/a.swift").read_text(), "1")
        self.assertEqual(pipeline.listing(files), "- Tests/T/Acceptance/New.swift")

    def test_implementer_changes_put_back(self):
        self.write({"Sources/a.swift": "fixed", "Package.resolved": '{"edited": true}', ".github/x.yml": "2",
                    "Tests/T/Acceptance/Old.swift": "weakened", "Tests/T/Unit.swift": "2"})
        notes = pipeline.guard([], None, self.base, self.base, cwd=self.clone)
        self.assertEqual((self.clone / "Sources/a.swift").read_text(), "fixed")
        self.assertEqual((self.clone / "Tests/T/Unit.swift").read_text(), "2")
        self.assertEqual((self.clone / "Tests/T/Acceptance/Old.swift").read_text(), "1")
        self.assertEqual((self.clone / ".github/x.yml").read_text(), "1")
        self.assertEqual((self.clone / "Package.resolved").read_text(), "{}")  # the pin is the pipeline's
        self.assertIn("Tests/T/Acceptance/Old.swift (an acceptance test)", notes)
        self.assertEqual(sorted(note.split(" (")[0] for note in notes),
                         [".github/x.yml", "Package.resolved", "Tests/T/Acceptance/Old.swift"])


class Bundles(Scratch):
    """`verify_bundle` on bundles made like the build's, and wrong in each way it checks."""

    def setUp(self):
        super().setUp()
        self.origin, self.work = self.tmp / "origin.git", self.tmp / "work"
        self.sh("git", "init", "-q", "-b", "release-0.7.9", str(self.work), cwd=self.tmp)
        manifest = (ROOT / "Package.swift").read_text()
        self.files({"Package.swift": manifest, "Package.resolved": "{}", "Sources/a.swift": "1"})
        self.base0 = self.save("base 0")
        self.files({"Sources/a.swift": "2"})
        self.base = self.save("base 1")
        self.sh("git", "clone", "-q", "--bare", str(self.work), str(self.origin))
        self.sh("git", "checkout", "-q", "-b", BRANCH)

    def sh(self, *args, cwd=None):
        return subprocess.run(args, cwd=cwd or self.work, check=True, capture_output=True, text=True).stdout.strip()

    def files(self, files):
        for path, text in files.items():
            (self.work / path).parent.mkdir(parents=True, exist_ok=True)
            (self.work / path).write_text(text)

    def save(self, message):
        self.sh("git", "add", "-A")
        self.sh("git", "commit", "-q", "-m", message)
        return self.sh("git", "rev-parse", "HEAD")

    def bundle(self, *refs, on=None):
        path = self.tmp / f"b{len(list(self.tmp.glob('*.bundle')))}.bundle"
        self.sh("git", "bundle", "create", "-q", str(path), *refs, f"^{on or self.base}")
        return path

    def verify(self, bundle):
        check = self.tmp / f"check{len(list(self.tmp.glob('check*')))}"
        self.sh("git", "clone", "-q", str(self.origin), str(check), cwd=self.tmp)
        return pipeline.verify_bundle(check, bundle, BRANCH, "release-0.7.9")

    def refused(self, bundle, words):
        with self.assertRaises(pipeline.Refused) as caught:
            self.verify(bundle)
        self.assertIn(words, caught.exception.reason)

    def test_a_good_bundle(self):
        self.files({"Sources/a.swift": "fixed", "Tests/T/Acceptance/A.swift": "t"})
        head = self.save("fix")
        self.assertEqual(self.verify(self.bundle(f"refs/heads/{BRANCH}")), head)

    def test_a_good_bundle_after_the_base_was_merged_in(self):
        self.files({"Sources/b.swift": "fixed"})
        self.save("fix")
        self.sh("git", "checkout", "-q", "release-0.7.9")
        self.files({"Sources/c.swift": "newer base"})
        newer = self.save("base 2")
        self.sh("git", "push", "-q", str(self.origin), "release-0.7.9")
        self.sh("git", "checkout", "-q", BRANCH)
        self.sh("git", "merge", "-q", "--no-ff", "-m", "merge", "release-0.7.9")
        head = self.sh("git", "rev-parse", "HEAD")
        self.assertEqual(self.verify(self.bundle(f"refs/heads/{BRANCH}", on=newer)), head)

    def test_two_refs(self):
        self.files({"Sources/a.swift": "fixed"})
        self.save("fix")
        self.sh("git", "branch", "other")
        self.refused(self.bundle(f"refs/heads/{BRANCH}", "refs/heads/other"), "not refs/heads/0.7.9/issue-9 alone")

    def test_a_wrong_ref_name(self):
        self.sh("git", "checkout", "-q", "-b", "0.7.9/issue-8")
        self.files({"Sources/a.swift": "fixed"})
        self.save("fix")
        self.refused(self.bundle("refs/heads/0.7.9/issue-8"), "not refs/heads/0.7.9/issue-9 alone")

    # P9: no commit the build names is the base (v1 takes none); where the bundle was cut doesn't decide either.
    def test_a_bundle_cut_on_an_older_base_commit_or_off_the_base(self):
        # The base moved on (here: its pin), and the branch sits on its tip.
        self.sh("git", "checkout", "-q", "release-0.7.9")
        self.files({"Package.resolved": '{"pins": ["newer"]}'})
        newer = self.save("base 2: the pin moves")
        self.sh("git", "push", "-q", str(self.origin), "release-0.7.9")
        self.sh("git", "checkout", "-q", "-B", BRANCH, newer)
        self.files({"Sources/a.swift": "fixed"})
        head = self.save("fix")
        # Cut on an older base commit than it sits on: read from where it leaves the base (their merge-base), so the
        # base's own later change of the pin isn't taken for the bundle's.
        self.assertEqual(self.verify(self.bundle(f"refs/heads/{BRANCH}", on=self.base0)), head)
        # Cut on a commit that isn't on the base branch at all (one beside it in the repository): refused.
        self.sh("git", "checkout", "-q", "-b", "side", self.base)
        self.files({"Sources/side.swift": "s"})
        side = self.save("side")
        self.sh("git", "push", "-q", str(self.origin), "side")
        self.sh("git", "checkout", "-q", "-B", BRANCH, side)
        self.files({"Sources/a.swift": "fixed again"})
        self.save("fix")
        self.refused(self.bundle(f"refs/heads/{BRANCH}", on=side), "not on commits of `release-0.7.9`")

    def test_a_change_under_github(self):
        self.files({".github/workflows/x.yml": "on: push"})
        self.save("workflow")
        self.refused(self.bundle(f"refs/heads/{BRANCH}"), ".github/workflows/x.yml")

    def test_the_pin_in_the_mac_bundle(self):
        self.files({"Package.resolved": '{"pins": []}'})
        self.save("pin")
        self.refused(self.bundle(f"refs/heads/{BRANCH}"), "Package.resolved")

    def test_the_core_dependency_in_package_swift(self):
        manifest = (self.work / "Package.swift").read_text()
        self.files({"Package.swift": re.sub(r'let coreRevision = "[0-9a-f]+"', f'let coreRevision = "{A}"', manifest)})
        self.save("pin")
        self.refused(self.bundle(f"refs/heads/{BRANCH}"), "dependency on the core")

    def test_not_a_bundle(self):
        path = self.tmp / "x.bundle"
        path.write_text("hello\n")
        self.refused(path, "doesn't verify")


class Push(Scratch):
    """`push`: the App's token in git's environment alone, and a lease that names the ref with no value: it only
    creates."""

    def sh(self, *args, cwd, input=None):
        return subprocess.run(args, cwd=cwd, check=True, capture_output=True, text=True, input=input).stdout.strip()

    def repo(self, name, files):
        path = self.tmp / name
        self.sh("git", "init", "-q", "-b", "release-0.7.9", str(path), cwd=self.tmp)
        return self.save(path, files)

    def save(self, path, files):
        for name, text in files.items():
            (path / name).parent.mkdir(parents=True, exist_ok=True)
            (path / name).write_text(text)
        self.sh("git", "add", "-A", cwd=path)
        self.sh("git", "commit", "-q", "-m", "x", cwd=path)
        return path, self.sh("git", "rev-parse", "HEAD", cwd=path)

    # 5. The push replaces no head it didn't make: a branch that is there, whatever it holds, stays (P11: create-only).
    def test_the_push_lease(self):
        _, first = self.repo("work", {"a": "1"})
        origin = self.tmp / "origin.git"
        self.sh("git", "clone", "-q", "--bare", str(self.tmp / "work"), str(origin), cwd=self.tmp)
        clone = self.tmp / "clone"
        self.sh("git", "clone", "-q", str(origin), str(clone), cwd=self.tmp)
        _, second = self.save(clone, {"a": "2"})
        os.environ["AGENT_APP_TOKEN"] = "ghs_app111"
        try:
            # There already: not moved, not even forward.
            self.assertFalse(pipeline.push(f"{second}:refs/heads/release-0.7.9", cwd=clone))
            self.assertEqual(self.sh("git", "rev-parse", "release-0.7.9", cwd=origin), first)
            # Not there: created.
            self.assertTrue(pipeline.push(f"{second}:refs/heads/{BRANCH}", cwd=clone))
            self.assertEqual(self.sh("git", "rev-parse", f"refs/heads/{BRANCH}", cwd=origin), second)
            # Once there (a second run, or another that got there first), never replaced.
            _, third = self.save(clone, {"a": "3"})
            self.assertFalse(pipeline.push(f"{third}:refs/heads/{BRANCH}", cwd=clone))
            self.assertEqual(self.sh("git", "rev-parse", f"refs/heads/{BRANCH}", cwd=origin), second)
        finally:
            os.environ.pop("AGENT_APP_TOKEN")


class Scrub(unittest.TestCase):
    def test_scrub(self):
        os.environ.update(GH_TOKEN="ghs_issue000", AGENT_APP_TOKEN="ghs_app111")
        try:
            text = pipeline.scrub(f"a ghs_issue000 b ghs_app111 c {pipeline.basic_auth('ghs_app111')}")
            self.assertEqual(text, "a *** b *** c ***")
        finally:
            os.environ.pop("GH_TOKEN")
            os.environ.pop("AGENT_APP_TOKEN")


if __name__ == "__main__":
    unittest.main(verbosity=1)
