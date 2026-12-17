#!/usr/bin/env python3
# The agent pipeline's own logic, offline (no GitHub, no network, no agents): which PRs a change goes into (`route`),
# what `--finish` does next from its PRs' state (`next_step`), what is put back in each clone (`guard`, in scratch git
# repositories), the pin's edit (`set_core_revision`, `resolved_pin`, against this checkout's Package files), the core's
# PR named in a PR's body, the App's token (`app_jwt`, signed with a throwaway key) and `scrub`. Run by `make lint`
# (`pipeline-check`).
#
#   python3 -B .github/agent/test_pipeline.py

import base64
import importlib.util
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
os.environ.setdefault("GITHUB_REPOSITORY", "MicroZ-LLC/AllInOneIME")
os.environ.pop("GH_TOKEN", None)
spec = importlib.util.spec_from_file_location("pipeline", HERE / "pipeline.py")
pipeline = importlib.util.module_from_spec(spec)
spec.loader.exec_module(pipeline)

CORE = "MicroZ-LLC/AllInOneIME-Core"
MAC = "MicroZ-LLC/AllInOneIME"
A, B = "a" * 40, "b" * 40


def pr(repo=MAC, number=1, state="OPEN", merged=False, draft=False, behind=False, merge_commit=None):
    return {"repo": repo, "number": number, "state": state, "merged": merged, "isDraft": draft, "id": f"node{number}",
            "mergeStateStatus": "BEHIND" if behind else "CLEAN", "headRefOid": "c" * 40, "headRefName": "0.7.9/issue-9",
            "baseRefName": "release-0.7.9", "mergeCommit": {"oid": merge_commit} if merge_commit else None}


class Gate:
    """A fake `gate`: each PR's (failed, waiting) by repository; remembers whom it was asked about."""

    def __init__(self, **by_repo):
        self.by_repo, self.asked = by_repo, []

    def __call__(self, pull):
        self.asked.append(pull["repo"])
        return self.by_repo.get("core" if pull["repo"] == CORE else "mac", ([], []))


class Route(unittest.TestCase):
    def test_each_case(self):
        self.assertEqual(pipeline.route(True, False), "core")
        self.assertEqual(pipeline.route(False, True), "mac")
        self.assertEqual(pipeline.route(True, True), "both")
        self.assertEqual(pipeline.route(False, False), "none")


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

    # The core's PR open: only it is checked and merged; the PR here waits (its core-pin fails by design).
    def test_core_first(self):
        core, mac = pr(CORE, 5), pr(draft=True)
        gate = Gate(mac=(["Quality gate"], []))
        self.assertEqual(self.step(core, mac, gate=gate), ("merge", core))
        self.assertEqual(gate.asked, [CORE])
        self.assertEqual(self.step(core, mac, gate=Gate(core=(["review"], []))), ("failed", core, ["review"]))
        self.assertEqual(self.step(core, mac, gate=Gate(core=([], ["Quality gate"])))[0], "wait")
        self.assertEqual(self.step(pr(CORE, 5, behind=True), mac), ("update", pr(CORE, 5, behind=True)))
        self.assertEqual(self.step(pr(CORE, 5, state="CLOSED"), mac)[0], "gone")

    # The core's PR merged: the pin moves to its merge commit, the PR is made ready, then it is checked and merged.
    def test_after_the_core_merged(self):
        core = pr(CORE, 5, state="MERGED", merged=True, merge_commit=B)
        gate = Gate()
        self.assertEqual(self.step(core, pr(draft=True), pinned=A, gate=gate), ("repin", B))
        self.assertEqual(gate.asked, [])
        self.assertEqual(self.step(core, pr(draft=True), pinned=B), ("ready", pr(draft=True)))
        self.assertEqual(self.step(core, pr(), pinned=B), ("merge", pr()))
        self.assertEqual(self.step(core, pr(), pinned=B, gate=Gate(mac=(["Quality gate"], [])))[0], "failed")
        self.assertEqual(self.step(core, pr(merged=True, state="MERGED"), pinned=B), ("done",))
        self.assertEqual(self.step(pr(CORE, 5, state="MERGED", merged=True), pr(), pinned=A)[0], "wait")
        # The PR here closed after the core's merged: said, not merged.
        self.assertEqual(self.step(core, pr(state="CLOSED"), pinned=B)[0], "gone")

    # Run again after each step, the next step follows from the state alone (finish is safe to repeat).
    def test_the_whole_sequence(self):
        mac, core = pr(draft=True), pr(CORE, 5)
        self.assertEqual(self.step(core, mac, pinned=None)[0], "merge")
        core = pr(CORE, 5, state="MERGED", merged=True, merge_commit=B)
        self.assertEqual(self.step(core, mac, pinned=A)[0], "repin")
        self.assertEqual(self.step(core, mac, pinned=B)[0], "ready")
        mac = pr()
        self.assertEqual(self.step(core, mac, pinned=B)[0], "merge")
        self.assertEqual(self.step(core, pr(merged=True, state="MERGED"), pinned=B)[0], "done")


class Finish(unittest.TestCase):
    """`finish` over a fake GitHub: what it does, step after step, as the PRs' state changes."""

    def setUp(self):
        self.saved = {name: getattr(pipeline, name) for name in (
            "gh", "agent_pr", "pull", "mac_pin", "pr_gate", "merge_pr", "comment", "labels", "done", "repin",
            "mark_ready")}
        self.did, self.core, self.mac, self.pinned = [], pr(CORE, 5), pr(draft=True), A
        self.mac["body"] = f"Closes #9.\n\n**The core's change** is {CORE}#5. This PR pins its head"
        pipeline.gh = lambda *args, **kw: {"state": "open", "labels": [{"name": pipeline.MERGING}]}
        pipeline.agent_pr = lambda number: self.mac
        pipeline.pull = lambda repo, number: self.core
        pipeline.mac_pin = lambda pull: self.pinned
        pipeline.pr_gate = lambda pull: ([], [])
        pipeline.comment = lambda number, body: self.did.append("comment")
        pipeline.labels = lambda number, add=(), remove=(): self.did.append(f"labels +{','.join(add)}")
        pipeline.done = lambda number, mac, core: self.did.append("done")
        pipeline.mark_ready = lambda node: self.did.append("ready")

        def merge_pr(number, names, pull):
            self.did.append(f"merge {pull['repo']}")
            pull.update(merged=True, state="MERGED", mergeCommit={"oid": B})
            return True

        def repin(pull, sha, core):
            self.did.append(f"repin {sha[:1]}")
            self.pinned = sha
            pull["isDraft"] = False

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
        for path in ("Tests/AllInOneIMECoreTests/ComposerTests.swift", "Core/Tests/AllInOneIMECoreTests/Acceptance/A.swift",
                     "Sources/Acceptance/A.swift", "Tests/Acceptance.swift"):
            self.assertFalse(pipeline.is_acceptance(path), path)

    def test_what_the_pipeline_owns(self):
        self.assertTrue(pipeline.owned_by_pipeline(pipeline.MAC, ".github/workflows/quality.yml"))
        self.assertTrue(pipeline.owned_by_pipeline(pipeline.CORE, ".github/workflows/quality.yml"))
        self.assertTrue(pipeline.owned_by_pipeline(pipeline.MAC, "Package.resolved"))
        self.assertFalse(pipeline.owned_by_pipeline(pipeline.CORE, "Package.resolved"))
        self.assertFalse(pipeline.owned_by_pipeline(pipeline.MAC, "Package.swift"))
        self.assertFalse(pipeline.owned_by_pipeline(pipeline.MAC, "Sources/AllInOneIME/x.swift"))


class Guard(unittest.TestCase):
    """`guard` and `tests_only` in two scratch git repositories standing for the clones."""

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="pipeline-test."))
        self.saved = {name: os.environ.get(name) for name in ("GIT_CONFIG_GLOBAL", "GIT_CONFIG_NOSYSTEM",
                                                               "GIT_AUTHOR_NAME", "GIT_AUTHOR_EMAIL",
                                                               "GIT_COMMITTER_NAME", "GIT_COMMITTER_EMAIL")}
        os.environ.update(GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_NOSYSTEM="1", GIT_AUTHOR_NAME="test",
                          GIT_AUTHOR_EMAIL="test@example.invalid", GIT_COMMITTER_NAME="test",
                          GIT_COMMITTER_EMAIL="test@example.invalid")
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
        for name, value in self.saved.items():
            if value is None:
                os.environ.pop(name, None)
            else:
                os.environ[name] = value
        shutil.rmtree(self.tmp, ignore_errors=True)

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


class Pin(unittest.TestCase):
    def test_set_core_revision_on_this_package(self):
        manifest = (ROOT / "Package.swift").read_text()
        moved = pipeline.set_core_revision(manifest, B)
        self.assertIn(f'let coreRevision = "{B}"', moved)
        self.assertEqual(len(moved), len(manifest))
        with self.assertRaises(ValueError):
            pipeline.set_core_revision(manifest, "abc1234")
        with self.assertRaises(RuntimeError):
            pipeline.set_core_revision("let other = 1\n", B)

    def test_resolved_pin(self):
        text = (ROOT / "Package.resolved").read_text()
        pins = {p["identity"]: p["state"]["revision"] for p in json.loads(text)["pins"]}
        self.assertEqual(pipeline.resolved_pin(text), pins["allinoneime-core"])
        self.assertIsNone(pipeline.resolved_pin('{"pins": []}'))

    def test_paired_core(self):
        body = f"Closes #9.\n\n**The core's change** is {CORE}#17. This PR pins its head"
        self.assertEqual(pipeline.paired_core(body), 17)
        self.assertIsNone(pipeline.paired_core("Closes #9. Built by the agent pipeline."))
        self.assertIsNone(pipeline.paired_core(None))


class Token(unittest.TestCase):
    @unittest.skipUnless(shutil.which("openssl"), "no openssl")
    def test_app_jwt_is_signed_by_the_key(self):
        with tempfile.TemporaryDirectory() as tmp:
            key, public = Path(tmp) / "key.pem", Path(tmp) / "public.pem"
            subprocess.run(["openssl", "genrsa", "-out", str(key), "2048"], check=True, capture_output=True)
            subprocess.run(["openssl", "rsa", "-in", str(key), "-pubout", "-out", str(public)], check=True,
                           capture_output=True)
            jwt = pipeline.app_jwt("12345", key.read_text(), now=1_000_000)
            header, payload, signature = jwt.split(".")
            pad = lambda s: base64.urlsafe_b64decode(s + "=" * (-len(s) % 4))  # noqa: E731
            self.assertEqual(json.loads(pad(header)), {"alg": "RS256", "typ": "JWT"})
            self.assertEqual(json.loads(pad(payload)), {"iat": 999_940, "exp": 1_000_540, "iss": "12345"})
            (Path(tmp) / "sig").write_bytes(pad(signature))
            verified = subprocess.run(["openssl", "dgst", "-sha256", "-verify", str(public), "-signature",
                                       str(Path(tmp) / "sig")], input=f"{header}.{payload}".encode(),
                                      capture_output=True)
            self.assertEqual(verified.returncode, 0, verified.stdout + verified.stderr)
        with self.assertRaises(RuntimeError):
            pipeline.app_jwt("12345", "not a key")

    def test_scrub_hides_every_token_used(self):
        pipeline.TOKENS[:] = ["ghs_old0000000000", "ghs_new1111111111"]
        try:
            text = pipeline.scrub(f"a ghs_old0000000000 b ghs_new1111111111 c {pipeline.basic_auth('ghs_old0000000000')}")
            self.assertEqual(text, "a *** b *** c ***")
        finally:
            pipeline.TOKENS.clear()

    def test_tokenless_env(self):
        os.environ.update(GH_TOKEN="x", AGENT_APP_ID="1")
        try:
            env = pipeline.tokenless_env()
            self.assertNotIn("GH_TOKEN", env)
            self.assertNotIn("AGENT_APP_ID", env)
        finally:
            os.environ.pop("GH_TOKEN")
            os.environ.pop("AGENT_APP_ID")


if __name__ == "__main__":
    unittest.main(verbosity=1)
