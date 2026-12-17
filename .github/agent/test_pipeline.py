#!/usr/bin/env python3
# The agent pipeline's own logic, offline (no GitHub, no network, no agents): that no command but git and gh gets a
# token, and the Mac mini's job no App variable; what `--finish` does next from its PRs' state (`next_step`), the pair
# it accepts and the Core PR it won't merge before the app's tests ran on it; the bundles `publish` accepts and those it
# refuses (`verify_bundle`) and what is put back in each clone (`guard`), in scratch git repositories; the computed pin
# (`pinned`), checked by Scripts/check-core-pin.sh --offline. Run by `make lint` (`pipeline-check`).
#
#   python3 -B .github/agent/test_pipeline.py

import hashlib
import importlib.util
import json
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
os.environ["AGENT_APP_SLUG"] = "allinoneime-agent"
spec = importlib.util.spec_from_file_location("pipeline", HERE / "pipeline.py")
pipeline = importlib.util.module_from_spec(spec)
spec.loader.exec_module(pipeline)
os.environ.pop("AGENT_APP_SLUG")

CORE = "MicroZ-LLC/AllInOneIME-Core"
MAC = "MicroZ-LLC/AllInOneIME"
A, B, C = "a" * 40, "b" * 40, "c" * 40
BRANCH = "0.7.9/issue-9"


def rollup(**runs):
    """A statusCheckRollup with these check runs: name → conclusion ("" while running)."""
    nodes = [{"__typename": "CheckRun", "name": name, "status": "COMPLETED" if c else "IN_PROGRESS",
              "conclusion": c or None, "startedAt": "2026-12-17T10:00:00Z", "isRequired": False}
             for name, c in runs.items()]
    return {"nodes": [{"commit": {"statusCheckRollup": {"contexts": {"nodes": nodes}}}}]}


def pr(repo=MAC, number=1, state="OPEN", merged=False, draft=False, behind=False, merge_commit=None, head=C,
       mac_test="SUCCESS"):
    return {"repo": repo, "number": number, "state": state, "merged": merged, "isDraft": draft, "id": f"node{number}",
            "mergeStateStatus": "BEHIND" if behind else "CLEAN", "headRefOid": head, "headRefName": BRANCH,
            "baseRefName": "release-0.7.9", "mergeCommit": {"oid": merge_commit} if merge_commit else None,
            "author": {"login": "allinoneime-agent"}, "headRepository": {"nameWithOwner": repo},
            "commits": rollup(**({pipeline.MAC_TEST: mac_test} if mac_test is not None else {}))}


class Gate:
    """A fake `gate`: each PR's (failed, waiting) by repository; remembers whom it was asked about."""

    def __init__(self, **by_repo):
        self.by_repo, self.asked = by_repo, []

    def __call__(self, pull):
        self.asked.append(pull["repo"])
        return self.by_repo.get("core" if pull["repo"] == CORE else "mac", ([], []))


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
        pipeline.swiftpm("resolve")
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
        self.assertTrue({"make", "swift", "claude", "git", "gh", "python3"} <= commands, commands)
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

    def test_build_refuses_an_app_variable(self):
        with self.assertRaises(SystemExit):
            pipeline.build(9, Path(tempfile.gettempdir()) / "pipeline-test-out")

    def test_the_build_job_holds_no_secret(self):
        text = (ROOT / ".github/workflows/agent.yml").read_text()
        build = text[text.index("\n  build:\n"):text.index("\n  publish:\n")]
        for word in ("secrets.", "create-github-app-token", "AGENT_APP", "AGENT_APP_TOKEN"):
            self.assertNotIn(word, build)
        self.assertIn("group: agent-build", build)


class NextStep(unittest.TestCase):
    def step(self, core, mac, pinned=None, gate=None):
        return pipeline.next_step(core, mac, pinned, gate or Gate())

    # This repository alone: as before the split.
    def test_mac_alone(self):
        mac = pr()
        self.assertEqual(self.step(None, mac), ("merge", mac))
        self.assertEqual(self.step(None, mac, gate=Gate(mac=(["Quality gate"], []))), ("failed", mac, ["Quality gate"]))
        self.assertEqual(self.step(None, mac, gate=Gate(mac=([], ["review"]))), ("wait", mac, ["review"]))
        self.assertEqual(self.step(None, pr(behind=True))[0], "update")
        self.assertEqual(self.step(None, pr(merged=True, state="MERGED")), ("done",))
        self.assertEqual(self.step(None, None)[0], "gone")
        self.assertEqual(self.step(None, pr(state="CLOSED"))[0], "gone")

    # (b) The Core PR open: only it is gated, and it merges only once the PR here ran the app's tests on its head.
    def test_core_first_and_only_after_mac_test(self):
        core = pr(CORE, 5, head=A)
        gate = Gate(mac=(["Quality gate"], []))
        self.assertEqual(self.step(core, pr(draft=True), pinned=A, gate=gate), ("merge", core))
        self.assertEqual(gate.asked, [CORE])
        self.assertEqual(self.step(core, pr(draft=True, mac_test=""), pinned=A), ("wait", pr(draft=True, mac_test=""),
                                                                                 [pipeline.MAC_TEST]))
        self.assertEqual(self.step(core, pr(draft=True, mac_test=None), pinned=A)[0], "wait")
        self.assertEqual(self.step(core, pr(draft=True, mac_test="FAILURE"), pinned=A)[0], "failed")
        self.assertEqual(self.step(core, pr(draft=True, mac_test="SKIPPED"), pinned=A)[0], "failed")
        self.assertEqual(self.step(core, pr(draft=True), pinned=A, gate=Gate(core=(["review"], []))),
                         ("failed", core, ["review"]))
        self.assertEqual(self.step(pr(CORE, 5, head=A, behind=True), pr(), pinned=A)[0], "update")
        self.assertEqual(self.step(pr(CORE, 5, state="CLOSED"), pr(), pinned=A)[0], "gone")
        # The Core PR moved since the pin: the pin follows it (not ready), and its mac-test runs again.
        self.assertEqual(self.step(core, pr(draft=True), pinned=B), ("repin", A, False))

    def test_after_the_core_merged(self):
        core = pr(CORE, 5, state="MERGED", merged=True, merge_commit=B, head=A)
        gate = Gate()
        self.assertEqual(self.step(core, pr(draft=True), pinned=A, gate=gate), ("repin", B, True))
        self.assertEqual(gate.asked, [])
        self.assertEqual(self.step(core, pr(draft=True), pinned=B), ("ready", pr(draft=True)))
        self.assertEqual(self.step(core, pr(), pinned=B), ("merge", pr()))
        self.assertEqual(self.step(core, pr(), pinned=B, gate=Gate(mac=(["Quality gate"], [])))[0], "failed")
        self.assertEqual(self.step(core, pr(merged=True, state="MERGED"), pinned=B), ("done",))
        self.assertEqual(self.step(pr(CORE, 5, state="MERGED", merged=True), pr(), pinned=A)[0], "wait")
        self.assertEqual(self.step(core, pr(state="CLOSED"), pinned=B)[0], "gone")

    def test_the_pair(self):
        mac = pr()
        self.assertIsNone(pipeline.pair_refused(pr(CORE, 5), mac))
        fork = dict(pr(CORE, 5), headRepository={"nameWithOwner": "someone/AllInOneIME-Core"})
        self.assertIn("fork", pipeline.pair_refused(fork, mac))
        self.assertIn("branch", pipeline.pair_refused(dict(pr(CORE, 5), headRefName="0.7.9/other"), mac))
        self.assertIn("App", pipeline.pair_refused(dict(pr(CORE, 5), author={"login": "someone"}), mac))
        self.assertIn("App", pipeline.pair_refused(dict(pr(CORE, 5), author=None), mac))
        self.assertEqual(pipeline.paired_core(f"Closes #9.\n\n**The core's change** is {CORE}#17. This"), 17)
        self.assertIsNone(pipeline.paired_core("Closes #9."))

    def test_workflow_runs_from_the_rollup(self):
        runs = pipeline.workflow_runs(pr(mac_test=None) | {"commits": rollup(**{"Quality gate": "SUCCESS",
                                                                               "Independent review": ""})})
        self.assertEqual(runs, {"Quality gate": "completed", "Independent review": "in_progress"})
        runs = pipeline.workflow_runs(pr(mac_test=None) | {"commits": rollup(**{"Independent review": "CANCELLED"})})
        self.assertEqual(runs, {"Independent review": "unsuccessful"})


class Finish(unittest.TestCase):
    """`finish` over a fake GitHub: what it does, step after step, as the PRs' state changes."""

    def setUp(self):
        self.saved = {name: getattr(pipeline, name) for name in (
            "gh", "agent_pr", "pull", "mac_pin", "pr_gate", "merge_pr", "comment", "labels", "done", "repin",
            "set_draft", "APP")}
        pipeline.APP = "allinoneime-agent"
        self.did, self.core, self.mac, self.pinned = [], pr(CORE, 5, head=A), pr(draft=True), A
        self.mac["body"] = f"Closes #9.\n\n**The core's change** is {CORE}#5. This PR pins its head"
        pipeline.gh = lambda *args, **kw: {"state": "open", "labels": [{"name": pipeline.MERGING}]}
        pipeline.agent_pr = lambda number: self.mac
        pipeline.pull = lambda repo, number: self.core
        pipeline.mac_pin = lambda pull: self.pinned
        pipeline.pr_gate = lambda pull: ([], [])
        pipeline.comment = lambda number, body: self.did.append("comment")
        pipeline.labels = lambda number, add=(), remove=(): self.did.append(f"labels +{','.join(add)}")
        pipeline.done = lambda number, mac: self.did.append("done")
        pipeline.set_draft = lambda node, draft: self.did.append("ready")

        def merge_pr(number, names, pull):
            self.did.append(f"merge {pull['repo']}")
            pull.update(merged=True, state="MERGED", mergeCommit={"oid": B})
            return True

        def repin(pull, sha, core, ready):
            self.did.append(f"repin {sha[:1]}")
            self.pinned = sha
            pull["isDraft"] = not ready

        pipeline.merge_pr, pipeline.repin = merge_pr, repin

    def tearDown(self):
        for name, value in self.saved.items():
            setattr(pipeline, name, value)

    def test_core_merged_then_pin_moved_then_merged(self):
        pipeline.finish(9)
        self.assertEqual(self.did, [f"merge {CORE}", "repin b"])
        self.did.clear()
        pipeline.finish(9)
        self.assertEqual(self.did, [f"merge {MAC}", "done"])

    def test_not_before_mac_test(self):
        self.mac.update(commits=rollup(**{pipeline.MAC_TEST: ""}))
        pipeline.finish(9)
        self.assertEqual(self.did, [])

    def test_a_refused_pair_is_said_and_not_merged(self):
        self.core["headRepository"] = {"nameWithOwner": "someone/AllInOneIME-Core"}
        pipeline.finish(9)
        self.assertEqual(self.did, ["comment", "labels +agent:stuck"])

    def test_a_failed_check_of_the_core_is_said_once(self):
        pipeline.pr_gate = lambda pull: (["Quality gate"], [])
        pipeline.finish(9)
        self.assertEqual(self.did, ["comment", "labels +agent:stuck"])

    def test_change_of_this_repository_alone(self):
        self.mac = pr()
        self.mac["body"] = "Closes #9."
        pipeline.pull = lambda repo, number: self.fail("no core PR to read")
        pipeline.finish(9)
        self.assertEqual(self.did, [f"merge {MAC}", "done"])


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
        self.assertTrue(pipeline.owned_by_pipeline(pipeline.MAC, ".github/workflows/quality.yml"))
        self.assertTrue(pipeline.owned_by_pipeline(pipeline.CORE, ".github/workflows/quality.yml"))
        self.assertTrue(pipeline.owned_by_pipeline(pipeline.MAC, "Package.resolved"))
        self.assertFalse(pipeline.owned_by_pipeline(pipeline.CORE, "Package.resolved"))
        self.assertFalse(pipeline.owned_by_pipeline(pipeline.MAC, "Sources/AllInOneIME/x.swift"))


class Guard(Scratch):
    """`guard` and `tests_only` in two scratch git repositories standing for the clones."""

    def setUp(self):
        super().setUp()
        self.paths = (pipeline.MAC.path, pipeline.CORE.path)
        pipeline.MAC.path, pipeline.CORE.path = self.tmp / "mac", self.tmp / "core"
        self.base = {}
        for clone in pipeline.CLONES:
            self.write(clone, {"Sources/a.swift": "1", "Package.resolved": "{}", ".github/x.yml": "1",
                               "Tests/T/Acceptance/Old.swift": "1", "Tests/T/Unit.swift": "1"})
            subprocess.run(["git", "init", "-q", str(clone.path)], check=True)
            self.base[clone.key] = self.commit(clone)

    def tearDown(self):
        pipeline.MAC.path, pipeline.CORE.path = self.paths
        super().tearDown()

    def write(self, clone, files):
        for path, text in files.items():
            (clone.path / path).parent.mkdir(parents=True, exist_ok=True)
            (clone.path / path).write_text(text)

    def commit(self, clone):
        pipeline.git("add", "-A", cwd=clone.path)
        pipeline.git("commit", "-q", "-m", "base", cwd=clone.path)
        return pipeline.git("rev-parse", "HEAD", cwd=clone.path)

    def test_test_author_keeps_only_tests_in_each_clone(self):
        start = {c.key: self.base[c.key] for c in pipeline.CLONES}
        for clone in pipeline.CLONES:
            self.write(clone, {"Tests/T/Acceptance/New.swift": "t", "Sources/a.swift": "changed"})
        files, commits = pipeline.keep_tests("Tests: new", start)
        for clone in pipeline.CLONES:
            self.assertEqual(files[clone.key], ["Tests/T/Acceptance/New.swift"])
            self.assertIsNotNone(commits[clone.key])
            self.assertEqual((clone.path / "Sources/a.swift").read_text(), "1")
        self.assertEqual(pipeline.listing(files), "- Tests/T/Acceptance/New.swift\n"
                                                  "- AllInOneIME-Core: Tests/T/Acceptance/New.swift")

    def test_implementer_changes_put_back_per_clone(self):
        for clone in pipeline.CLONES:
            self.write(clone, {"Sources/a.swift": "fixed", "Package.resolved": '{"edited": true}', ".github/x.yml": "2",
                               "Tests/T/Acceptance/Old.swift": "weakened", "Tests/T/Unit.swift": "2"})
        notes = []
        for clone in pipeline.CLONES:
            notes += pipeline.guard(clone, [], None, self.base[clone.key], self.base[clone.key])
        mac, core = pipeline.MAC.path, pipeline.CORE.path
        for path in (mac, core):
            self.assertEqual((path / "Sources/a.swift").read_text(), "fixed")
            self.assertEqual((path / "Tests/T/Unit.swift").read_text(), "2")
            self.assertEqual((path / "Tests/T/Acceptance/Old.swift").read_text(), "1")
            self.assertEqual((path / ".github/x.yml").read_text(), "1")
        self.assertEqual((mac / "Package.resolved").read_text(), "{}")  # the pin is the pipeline's here
        self.assertEqual((core / "Package.resolved").read_text(), '{"edited": true}')  # the core's own file
        self.assertIn("AllInOneIME-Core: Tests/T/Acceptance/Old.swift (an acceptance test)", notes)
        self.assertIn("Tests/T/Acceptance/Old.swift (an acceptance test)", notes)
        self.assertNotIn("AllInOneIME-Core: Package.resolved", " ".join(notes))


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

    def verify(self, bundle, mac=True, base_sha=None):
        check = self.tmp / f"check{len(list(self.tmp.glob('check*')))}"
        self.sh("git", "clone", "-q", str(self.origin), str(check), cwd=self.tmp)
        return pipeline.verify_bundle(check, bundle, BRANCH, "release-0.7.9", base_sha or self.base, mac)

    def refused(self, bundle, words, **kw):
        with self.assertRaises(pipeline.Refused) as caught:
            self.verify(bundle, **kw)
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
        self.assertTrue(self.verify(self.bundle(f"refs/heads/{BRANCH}", on=newer), base_sha=newer))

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

    def test_a_base_that_isnt_the_named_commit(self):
        self.files({"Sources/a.swift": "fixed"})
        self.save("fix")
        # Named an older base commit than it sits on.
        self.refused(self.bundle(f"refs/heads/{BRANCH}"), "not on the base commit", base_sha=self.base0)
        # Named a commit that isn't on the base branch at all.
        self.refused(self.bundle(f"refs/heads/{BRANCH}"), "isn't on `release-0.7.9`",
                     base_sha=self.sh("git", "rev-parse", "HEAD"))

    def test_a_change_under_github(self):
        self.files({".github/workflows/x.yml": "on: push"})
        self.save("workflow")
        self.refused(self.bundle(f"refs/heads/{BRANCH}"), ".github/workflows/x.yml")
        self.refused(self.bundle(f"refs/heads/{BRANCH}"), ".github/workflows/x.yml", mac=False)

    def test_the_pin_in_the_mac_bundle(self):
        self.files({"Package.resolved": '{"pins": []}'})
        self.save("pin")
        self.refused(self.bundle(f"refs/heads/{BRANCH}"), "Package.resolved")
        self.assertTrue(self.verify(self.bundle(f"refs/heads/{BRANCH}"), mac=False))  # the core's own file

    def test_the_core_dependency_in_package_swift(self):
        manifest = (self.work / "Package.swift").read_text()
        self.files({"Package.swift": re.sub(r'let coreRevision = "[0-9a-f]+"', f'let coreRevision = "{A}"', manifest)})
        self.save("pin")
        self.refused(self.bundle(f"refs/heads/{BRANCH}"), "dependency on the core")

    def test_not_a_bundle(self):
        path = self.tmp / "x.bundle"
        path.write_text("hello\n")
        self.refused(path, "doesn't verify")


class Pin(Scratch):
    """(c) The computed pin: what `swift package resolve` writes when the core's dependencies stay."""

    def test_origin_hash_is_the_manifests_sha256_at_every_pin_move(self):
        moves = subprocess.run(["git", "log", "--format=%H", "-3", "--", "Package.resolved"], cwd=ROOT,
                               capture_output=True, text=True).stdout.split()
        for commit in ["HEAD", *moves]:
            show = lambda path: subprocess.run(["git", "show", f"{commit}:{path}"], cwd=ROOT,  # noqa: E731
                                               capture_output=True).stdout
            self.assertIn(hashlib.sha256(show("Package.swift")).hexdigest().encode(), show("Package.resolved"), commit)

    def test_pinned_passes_check_core_pin_offline(self):
        manifest, resolved = (ROOT / "Package.swift").read_text(), (ROOT / "Package.resolved").read_text()
        new_manifest, new_resolved = pipeline.pinned(manifest, resolved, B)
        self.assertEqual(json.loads(new_resolved)["originHash"], hashlib.sha256(new_manifest.encode()).hexdigest())
        self.assertEqual(pipeline.resolved_pin(new_resolved), B)
        self.assertIn(f'let coreRevision = "{B}"', new_manifest)
        # Only the three values changed, byte for byte otherwise.
        self.assertEqual(len(new_resolved), len(resolved))
        self.assertEqual([a for a, b in zip(resolved.splitlines(), new_resolved.splitlines()) if a != b].__len__(), 2)
        (self.tmp / "Scripts").mkdir()
        shutil.copy(ROOT / "Scripts/check-core-pin.sh", self.tmp / "Scripts")
        (self.tmp / "Package.swift").write_text(new_manifest)
        (self.tmp / "Package.resolved").write_text(new_resolved)
        checked = subprocess.run(["sh", "Scripts/check-core-pin.sh", "--offline"], cwd=self.tmp, capture_output=True,
                                 text=True)
        self.assertEqual(checked.returncode, 0, checked.stdout + checked.stderr)
        self.assertIn(B, checked.stdout)

    def test_refused_input(self):
        manifest, resolved = (ROOT / "Package.swift").read_text(), (ROOT / "Package.resolved").read_text()
        with self.assertRaises(ValueError):
            pipeline.pinned(manifest, resolved, "abc1234")
        with self.assertRaises(RuntimeError):
            pipeline.pinned("let other = 1\n", resolved, B)
        with self.assertRaises(RuntimeError):
            pipeline.pinned(manifest, '{"pins": [], "version": 3}', B)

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
