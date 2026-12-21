#!/usr/bin/env python3
# Scripts/ci-checkout.sh against a local bare repository (CI_REMOTE_URL): the checked-out sha, an update to a new ref,
# the files a run removes (and .build/, which it keeps), no git submodule call, the token only in the environment of
# the fetch, and a non-zero exit when the fetch fails. Offline; no GitHub.
#
#   python3 -B Scripts/test_ci_checkout.py

import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
SCRIPT = HERE / "ci-checkout.sh"
TOKEN = "tok-SENTINEL-9f3a71c2d8"
REAL_GIT = shutil.which("git") or "/usr/bin/git"
SCRATCH = "/private/tmp/claude-501/s/450754653917/scratchpad"

GIT_ENV = dict(GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_NOSYSTEM="1", GIT_AUTHOR_NAME="test",
               GIT_COMMITTER_NAME="test", GIT_AUTHOR_EMAIL="test@example.invalid",
               GIT_COMMITTER_EMAIL="test@example.invalid")
SHIM = """#!/bin/sh
{
  printf 'ARGS:'
  for a in "$@"; do printf ' [%s]' "$a"; done
  printf '\\n'
  case " $* " in *" fetch "*) printf 'FETCHENV: key0=%s count=%s\\n' "${GIT_CONFIG_KEY_0:-}" "${GIT_CONFIG_COUNT:-}" ;; esac
} >> "$SHIM_LOG"
exec "$REAL_GIT" "$@"
"""


def git(cwd, *args):
    env = {**os.environ, **GIT_ENV}
    for name in ("GIT_DIR", "GIT_INDEX_FILE", "GIT_WORK_TREE", "GIT_COMMON_DIR", "GIT_PREFIX"):
        env.pop(name, None)
    return subprocess.run([REAL_GIT, *args], cwd=cwd, env=env, check=True, capture_output=True, text=True).stdout.strip()


class CheckoutTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        base = SCRATCH if os.path.isdir(SCRATCH) else None
        cls.root = Path(tempfile.mkdtemp(prefix="ci-checkout-test.", dir=base))
        cls.bare = cls.root / "remote.git"
        src = cls.root / "src"
        git(cls.root, "init", "--bare", "-b", "main", str(cls.bare))
        git(cls.root, "init", "-b", "main", str(src))
        (src / "a.txt").write_text("one\n")
        git(src, "add", ".")
        git(src, "commit", "-m", "one")
        cls.sha1 = git(src, "rev-parse", "HEAD")
        git(src, "push", str(cls.bare), "main")
        (src / "a.txt").write_text("two\n")
        (src / "b.txt").write_text("b\n")
        git(src, "add", ".")
        git(src, "commit", "-m", "two")
        cls.sha2 = git(src, "rev-parse", "HEAD")
        git(src, "push", str(cls.bare), "main")
        git(src, "checkout", "-b", "release-x")
        (src / "c.txt").write_text("c\n")
        git(src, "add", ".")
        git(src, "commit", "-m", "three")
        cls.sha3 = git(src, "rev-parse", "HEAD")
        git(src, "push", str(cls.bare), "release-x")
        git(src, "push", str(cls.bare), f"{cls.sha3}:refs/pull/7/merge")
        cls.shim_dir = cls.root / "shim"
        cls.shim_dir.mkdir()
        shim = cls.shim_dir / "git"
        shim.write_text(SHIM)
        shim.chmod(0o755)

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.root, ignore_errors=True)

    def setUp(self):
        self.work = Path(tempfile.mkdtemp(prefix="work.", dir=self.root))
        self.log = self.work.parent / (self.work.name + ".log")
        self.log.write_text("")

    def run_script(self, ref, **extra):
        env = {**os.environ, **GIT_ENV, "PATH": f"{self.shim_dir}:{os.environ['PATH']}", "SHIM_LOG": str(self.log),
               "REAL_GIT": REAL_GIT, "CI_REPO": "owner/name", "CI_REF": ref, "CI_TOKEN": TOKEN,
               "CI_REMOTE_URL": str(self.bare), "HOME": str(self.root)}
        for name in ("GIT_DIR", "GIT_INDEX_FILE", "GIT_WORK_TREE", "GIT_COMMON_DIR", "GIT_PREFIX", "CI_FETCH_BASE",
                     "CI_FETCH_ALL", "GITHUB_TOKEN", "GH_TOKEN"):
            env.pop(name, None)
        env.update(extra)
        return subprocess.run([str(SCRIPT)], cwd=self.work, env=env, capture_output=True, text=True, timeout=60)

    def head(self):
        return git(self.work, "rev-parse", "HEAD")

    def test_first_checkout_into_an_empty_dir(self):
        result = self.run_script("refs/heads/main")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.head(), self.sha2)
        self.assertEqual(result.stdout.strip(), self.sha2)
        self.assertEqual((self.work / "a.txt").read_text(), "two\n")
        self.assertEqual(git(self.work, "rev-parse", "--abbrev-ref", "HEAD"), "HEAD")
        self.assertEqual(git(self.work, "remote", "get-url", "origin"), "https://github.com/owner/name")
        self.assertEqual(git(self.work, "config", "--get", "gc.auto"), "0")

    def test_a_pull_request_ref(self):
        result = self.run_script("refs/pull/7/merge")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.head(), self.sha3)

    def test_a_sha_as_ref(self):
        result = self.run_script(self.sha1)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.head(), self.sha1)

    def test_second_run_with_a_new_ref_updates(self):
        self.assertEqual(self.run_script(self.sha1).returncode, 0)
        self.assertEqual(self.head(), self.sha1)
        result = self.run_script("refs/heads/release-x")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.head(), self.sha3)
        self.assertTrue((self.work / "c.txt").exists())
        self.assertEqual(result.stdout.strip(), self.sha3)

    def test_local_edits_to_tracked_files_are_dropped(self):
        self.assertEqual(self.run_script("refs/heads/main").returncode, 0)
        (self.work / "a.txt").write_text("edited\n")
        self.assertEqual(self.run_script("refs/heads/main").returncode, 0)
        self.assertEqual((self.work / "a.txt").read_text(), "two\n")

    def test_clean_removes_untracked_but_keeps_build(self):
        self.assertEqual(self.run_script("refs/heads/main").returncode, 0)
        (self.work / "stray.txt").write_text("x")
        (self.work / "dir" / "deep").mkdir(parents=True)
        (self.work / "dir" / "deep" / "f").write_text("x")
        (self.work / ".build" / "checkouts").mkdir(parents=True)
        (self.work / ".build" / "checkouts" / "keep").write_text("kept")
        (self.work / ".gitignore").write_text("ignored.log\n")
        (self.work / "ignored.log").write_text("x")
        result = self.run_script("refs/heads/main")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse((self.work / "stray.txt").exists())
        self.assertFalse((self.work / "dir").exists())
        self.assertFalse((self.work / "ignored.log").exists())
        self.assertEqual((self.work / ".build" / "checkouts" / "keep").read_text(), "kept")

    def test_fetch_base_and_all(self):
        result = self.run_script("refs/heads/release-x", CI_FETCH_BASE="main")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(git(self.work, "rev-parse", "origin/main"), self.sha2)
        other = Path(tempfile.mkdtemp(prefix="work.", dir=self.root))
        self.work = other
        result = self.run_script("refs/heads/main", CI_FETCH_ALL="1")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(git(self.work, "rev-parse", "origin/release-x"), self.sha3)
        self.assertEqual(git(self.work, "rev-parse", "origin/main"), self.sha2)

    def test_no_submodule_command(self):
        for ref in ("refs/heads/main", "refs/heads/release-x"):
            result = self.run_script(ref, CI_FETCH_ALL="1", CI_FETCH_BASE="main")
            self.assertEqual(result.returncode, 0, result.stderr)
        log = self.log.read_text()
        self.assertIn("ARGS:", log)
        self.assertNotIn("submodule", log.lower())
        self.assertNotIn("submodule", (result.stdout + result.stderr).lower())

    def test_token_only_in_the_fetch_environment(self):
        self.assertEqual(self.run_script("refs/heads/main", CI_FETCH_ALL="1", CI_FETCH_BASE="main").returncode, 0)
        result = self.run_script("refs/heads/release-x", CI_FETCH_ALL="1", CI_FETCH_BASE="main")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertNotIn(TOKEN, result.stdout)
        self.assertNotIn(TOKEN, result.stderr)
        self.assertNotIn(TOKEN, self.log.read_text())
        for path in (self.work / ".git").rglob("*"):
            if path.is_file() and path.stat().st_size < 5_000_000:
                self.assertNotIn(TOKEN.encode(), path.read_bytes(), str(path))
        self.assertNotIn("extraheader", (self.work / ".git" / "config").read_text().lower())
        fetches = [line for line in self.log.read_text().splitlines() if line.startswith("FETCHENV:")]
        self.assertTrue(fetches, "no git fetch ran")
        for line in fetches:
            self.assertIn("key0=http.https://github.com/.extraheader", line)
            self.assertIn("count=", line)

    def test_a_failed_fetch_exits_non_zero(self):
        result = self.run_script("refs/heads/does-not-exist")
        self.assertNotEqual(result.returncode, 0)
        self.assertNotIn(TOKEN, result.stdout + result.stderr)
        self.assertNotIn(TOKEN, self.log.read_text())

    def test_an_unreachable_remote_exits_non_zero(self):
        result = self.run_script("refs/heads/main", CI_REMOTE_URL=str(self.root / "missing.git"))
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(result.stdout.strip(), "")

    def test_a_failed_run_keeps_the_last_checkout_intact(self):
        self.assertEqual(self.run_script("refs/heads/main").returncode, 0)
        self.assertNotEqual(self.run_script("refs/heads/does-not-exist").returncode, 0)
        self.assertEqual(self.head(), self.sha2)

    def test_missing_inputs_fail(self):
        for name in ("CI_REPO", "CI_REF"):
            env = {name: ""}
            result = self.run_script("refs/heads/main", **env)
            self.assertNotEqual(result.returncode, 0, name)


if __name__ == "__main__":
    unittest.main()
