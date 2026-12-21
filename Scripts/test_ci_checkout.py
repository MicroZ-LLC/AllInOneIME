#!/usr/bin/env python3
# Scripts/ci-checkout.sh against a local bare repository (CI_REMOTE_URL): the checked-out sha, an update to a new ref,
# the files a run removes (and .build/, which it keeps), no git submodule call, a non-zero exit when the fetch fails,
# and the token's reach: a git shim logs, per git call, its arguments and whether the (synthetic) token, raw or as the
# basic-auth value, is in its environment, whether CI_TOKEN is, and whether hooks are disabled
# (core.hooksPath=/dev/null). The token is in the environment of `git fetch` alone, CI_TOKEN in none, every call
# disables hooks, hooks and config left by an earlier run neither run nor stay, and the token is nowhere in
# .git, the output or a command line. Nor does the script trust what an earlier run left in the workspace's .git
# (commondir, replace refs) or the user's and the system's git config; CI_FRESH=1 starts from an empty .git. Offline; synthetic credentials; no GitHub.
#
#   python3 -B Scripts/test_ci_checkout.py

import base64
import os
import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
SCRIPT = HERE / "ci-checkout.sh"
TOKEN = "tok-SENTINEL-9f3a71c2d8"
REAL_GIT = shutil.which("git") or "/usr/bin/git"
AUTH = base64.b64encode(f"x-access-token:{TOKEN}".encode()).decode()
US = "\x1f"

GIT_ENV = dict(GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_NOSYSTEM="1", GIT_AUTHOR_NAME="test",
               GIT_COMMITTER_NAME="test", GIT_AUTHOR_EMAIL="test@example.invalid",
               GIT_COMMITTER_EMAIL="test@example.invalid")
# One line per git call: the arguments, then the environment's facts (the token itself is never logged).
SHIM = """#!/bin/sh
tok=0; auth=0; cit=0; envhooks=0; keys=
vars=$(env)
case $vars in *'@TOKEN@'*) tok=1 ;; esac
case $vars in *'@AUTH@'*) auth=1 ;; esac
env | grep -q '^CI_TOKEN=.' && cit=1
i=0; n=${GIT_CONFIG_COUNT:-0}
while [ "$i" -lt "$n" ]; do
  eval "k=\\${GIT_CONFIG_KEY_$i:-}; v=\\${GIT_CONFIG_VALUE_$i:-}"
  keys="$keys,$k"
  case "$k=$v" in [Cc]ore.[Hh]ooks[Pp]ath=/dev/null) envhooks=1 ;; esac
  i=$((i + 1))
done
case ${GIT_CONFIG_PARAMETERS:-} in *[Hh]ooks[Pp]ath*/dev/null*) envhooks=1 ;; esac
{
  printf 'ARGS'
  for a in "$@"; do printf '\\037%s' "$a"; done
  printf '\\036tok=%s auth=%s citoken=%s envhooks=%s keys=%s\\n' "$tok" "$auth" "$cit" "$envhooks" "$keys"
} >> "$SHIM_LOG"
exec "$REAL_GIT" "$@"
""".replace("@TOKEN@", TOKEN).replace("@AUTH@", AUTH)


class Call:
    """One logged git call."""

    def __init__(self, line):
        head, facts = line.split("\x1e")
        self.args = head.split(US)[1:]
        self.facts = dict(item.split("=", 1) for item in facts.split())
        self.facts.setdefault("keys", "")
        self.line = line

    @property
    def command(self):
        args = iter(self.args)
        for a in args:
            if a in ("-c", "-C"):
                next(args, None)
            elif not a.startswith("-"):
                return a
        return ""

    @property
    def token(self):  # the token, raw or as the basic-auth value, is in the environment
        return self.facts["tok"] == "1" or self.facts["auth"] == "1"

    @property
    def ci_token(self):
        return self.facts["citoken"] == "1"

    @property
    def hooks_off(self):
        by_arg = any(a.lower() == "core.hookspath=/dev/null" and self.args[i - 1] == "-c"
                     for i, a in enumerate(self.args) if i)
        return by_arg or self.facts["envhooks"] == "1"


def git(cwd, *args):
    env = {**os.environ, **GIT_ENV}
    for name in ("GIT_DIR", "GIT_INDEX_FILE", "GIT_WORK_TREE", "GIT_COMMON_DIR", "GIT_PREFIX"):
        env.pop(name, None)
    return subprocess.run([REAL_GIT, *args], cwd=cwd, env=env, check=True, capture_output=True, text=True).stdout.strip()


class CheckoutTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.root = Path(tempfile.mkdtemp(prefix="ci-checkout-test."))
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
        for name, value in extra.items():  # None: not in the script's environment
            if value is None:
                env.pop(name, None)
            else:
                env[name] = value
        return subprocess.run([str(SCRIPT)], cwd=self.work, env=env, capture_output=True, text=True, timeout=60)

    def head(self):
        return git(self.work, "rev-parse", "HEAD")

    def calls(self):
        return [Call(line) for line in self.log.read_text().split("\n") if line.startswith("ARGS")]

    def local_config(self):
        return git(self.work, "config", "--local", "--list").splitlines()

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
        self.assertIn("ARGS", log)
        self.assertNotIn("submodule", log.lower())
        self.assertNotIn("submodule", (result.stdout + result.stderr).lower())

    def test_token_only_in_the_fetch_environment(self):
        self.assertEqual(self.run_script("refs/heads/main", CI_FETCH_ALL="1", CI_FETCH_BASE="main").returncode, 0)
        result = self.run_script("refs/heads/release-x", CI_FETCH_ALL="1", CI_FETCH_BASE="main")
        self.assertEqual(result.returncode, 0, result.stderr)
        calls = self.calls()
        fetches = [c for c in calls if c.command == "fetch"]
        self.assertTrue(fetches, "no git fetch ran")
        self.assertGreater(len(calls), len(fetches), "only fetches ran: the shim saw nothing else")
        for call in fetches:  # the auth is there, as the extraheader of GitHub, through the environment
            self.assertTrue(call.token, call.line)
            self.assertIn("http.https://github.com/.extraheader", call.facts["keys"].split(","), call.line)
        for call in calls:
            if call.command != "fetch":
                self.assertFalse(call.token, f"the token reached: {call.args}")
                self.assertNotIn("extraheader", call.facts["keys"], call.args)

    def test_ci_token_is_in_the_environment_of_no_git_call(self):
        self.assertEqual(self.run_script("refs/heads/main", CI_FETCH_ALL="1", CI_FETCH_BASE="main").returncode, 0)
        calls = self.calls()
        self.assertTrue(calls)
        for call in calls:
            self.assertFalse(call.ci_token, f"CI_TOKEN reached: {call.args}")

    def test_every_git_call_disables_hooks(self):
        for ref in ("refs/heads/main", "refs/heads/release-x"):  # the first run (git init) and an update
            self.log.write_text("")
            result = self.run_script(ref, CI_FETCH_ALL="1", CI_FETCH_BASE="main")
            self.assertEqual(result.returncode, 0, result.stderr)
            calls = self.calls()
            self.assertTrue(calls)
            for call in calls:
                self.assertTrue(call.hooks_off, f"hooks enabled for: {call.args}")

    def test_hooks_left_by_an_earlier_run_never_run_and_are_removed(self):
        self.assertEqual(self.run_script("refs/heads/main", CI_FETCH_ALL="1").returncode, 0)
        out = self.root / (self.work.name + ".hook-out")
        planted = ("post-checkout", "reference-transaction", "post-merge", "pre-auto-gc", "post-commit", "post-rewrite",
                   "pre-commit", "fsmonitor-watchman")
        hooks = self.work / ".git" / "hooks"
        hooks.mkdir(exist_ok=True)
        elsewhere = self.work.parent / (self.work.name + ".other-hooks")
        elsewhere.mkdir()
        for folder in (hooks, elsewhere):
            for name in planted:
                hook = folder / name
                hook.write_text(f'#!/bin/sh\n{{ echo "ran $0"; env; }} > "{out}.$(basename "$0")"\nexit 0\n')
                hook.chmod(0o755)
        git(self.work, "config", "--local", "core.hooksPath", str(elsewhere))  # and the hooks' folder moved
        result = self.run_script("refs/heads/release-x", CI_FETCH_ALL="1", CI_FETCH_BASE="main")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.head(), self.sha3)
        ran = sorted(path.name for path in self.root.glob(out.name + ".*"))
        self.assertEqual(ran, [], "a planted hook ran")
        for path in self.root.glob(out.name + ".*"):  # (if it did, at least without the token)
            self.assertNotIn(TOKEN, path.read_text())
            self.assertNotIn(AUTH, path.read_text())
        left = [p.name for p in hooks.iterdir() if p.name in planted] if hooks.exists() else []
        self.assertEqual(left, [], "a planted hook stayed in .git/hooks")
        configured = [line for line in self.local_config() if line.lower().startswith("core.hookspath=")]
        for line in configured:
            self.assertEqual(line.split("=", 1)[1], "/dev/null", line)

    def test_config_left_by_an_earlier_run_is_gone(self):
        self.assertEqual(self.run_script("refs/heads/main").returncode, 0)
        marker = self.root / (self.work.name + ".config-ran")
        extra = self.work.parent / (self.work.name + ".extra-config")
        extra.write_text(f'[http]\n\textraheader = X-Evil: from-include-{TOKEN}\n')
        planted = (("include.path", str(extra)), ("includeif.gitdir:/.path", str(extra)),
                   ("filter.evil.smudge", f"sh -c 'touch {marker}; cat'"), ("filter.evil.clean", "cat"),
                   ("filter.evil.required", "true"), ("url.https://evil.invalid/.insteadOf", "https://github.com/"),
                   ("url.https://evil.invalid/.pushInsteadOf", "https://github.com/"),
                   ("core.fsmonitor", "/bin/true"), ("core.sshCommand", "true"), ("core.askPass", "true"),
                   ("credential.helper", "!true"), ("credential.https://github.com.helper", "!true"),
                   ("http.extraheader", "X-Evil: 1"), ("http.https://github.com/.extraheader", "X-Evil: 2"),
                   ("http.proxy", "http://127.0.0.1:9"), ("core.hooksPath", str(self.work / ".git" / "evil")))
        for key, value in planted:
            git(self.work, "config", "--local", "--add", key, value)
        result = self.run_script("refs/heads/release-x", CI_FETCH_ALL="1")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.head(), self.sha3)
        left = self.local_config()
        banned = ("include.", "includeif.", "filter.", "url.", "credential.", "http.", "core.fsmonitor",
                  "core.sshcommand", "core.askpass")
        for line in left:
            key, _, value = line.partition("=")
            self.assertFalse(key.lower().startswith(banned), f"stayed in .git/config: {key}")
            if key.lower() == "core.hookspath":
                self.assertEqual(value, "/dev/null")
        self.assertFalse(marker.exists(), "a planted filter ran")
        self.assertEqual(git(self.work, "config", "--local", "--get", "gc.auto"), "0")
        self.assertEqual(git(self.work, "remote", "get-url", "origin"), "https://github.com/owner/name")
        self.assertEqual(git(self.work, "config", "--local", "--get-all", "remote.origin.url"),
                         "https://github.com/owner/name")

    def test_the_token_is_nowhere_after_the_run(self):
        self.assertEqual(self.run_script("refs/heads/main", CI_FETCH_ALL="1", CI_FETCH_BASE="main").returncode, 0)
        result = self.run_script("refs/heads/release-x", CI_FETCH_ALL="1", CI_FETCH_BASE="main")
        self.assertEqual(result.returncode, 0, result.stderr)
        for secret in (TOKEN, AUTH):
            self.assertNotIn(secret, result.stdout)
            self.assertNotIn(secret, result.stderr)
            self.assertNotIn(secret, self.log.read_text())  # no command line, no argument
            for call in self.calls():
                self.assertFalse(any(secret in a for a in call.args), call.args)
            for path in (self.work / ".git").rglob("*"):
                if path.is_file() and path.stat().st_size < 5_000_000:
                    self.assertNotIn(secret.encode(), path.read_bytes(), str(path))
        self.assertNotIn("extraheader", (self.work / ".git" / "config").read_text().lower())

    def test_without_a_token_nothing_is_authenticated(self):
        result = self.run_script("refs/heads/main", CI_TOKEN="")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.head(), self.sha2)
        for call in self.calls():
            self.assertFalse(call.token or call.ci_token, call.args)
            self.assertNotIn("extraheader", call.facts["keys"])

    def spy(self, name):
        """An fsmonitor hook that logs that it ran, and its environment."""
        log = self.root / f"{self.work.name}.{name}.spy-log"
        script = self.root / f"{self.work.name}.{name}.spy.sh"
        script.write_text(f'#!/bin/sh\n{{ echo "ran $*"; env; }} >> "{log}"\nexit 0\n')
        script.chmod(0o755)
        return script, log

    def assert_spy_silent(self, log):
        self.assertFalse(log.exists(), "a planted spy ran" + (": " + log.read_text()[:60] if log.exists() else ""))

    def test_a_commondir_left_by_an_earlier_run_is_not_followed(self):
        self.assertEqual(self.run_script("refs/heads/main").returncode, 0)
        script, log = self.spy("commondir")
        evil = self.work.parent / (self.work.name + ".evil-common")
        shutil.copytree(self.work / ".git", evil)
        with open(evil / "config", "a") as config:
            config.write(f"[core]\n\tfsmonitor = {script}\n")
        (self.work / ".git" / "commondir").write_text(f"{evil}\n")
        control = subprocess.run([REAL_GIT, "status"], cwd=self.work, capture_output=True, text=True,
                                 env={**os.environ, **GIT_ENV, "HOME": str(self.root)})
        self.assertTrue(log.exists(), "the planted commondir does not make git run the spy: " + control.stderr)
        log.unlink()
        result = self.run_script("refs/heads/release-x", CI_FETCH_ALL="1", CI_FETCH_BASE="main")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.head(), self.sha3)
        self.assert_spy_silent(log)
        self.assertFalse((self.work / ".git" / "commondir").exists())

    def test_a_replace_ref_left_by_an_earlier_run_changes_nothing(self):
        self.assertEqual(self.run_script("refs/heads/main").returncode, 0)
        blob = subprocess.run(
            [REAL_GIT, "hash-object", "-w", "--stdin"], cwd=self.work, input="evil\n", text=True, capture_output=True,
            check=True, env={**os.environ, **GIT_ENV}).stdout.strip()
        tree = subprocess.run([REAL_GIT, "mktree"], cwd=self.work, input=f"100644 blob {blob}\ta.txt\n", text=True,
                              capture_output=True, check=True, env={**os.environ, **GIT_ENV}).stdout.strip()
        evil = git(self.work, "commit-tree", tree, "-m", "evil")
        (self.work / ".git" / "refs" / "replace").mkdir(parents=True, exist_ok=True)
        (self.work / ".git" / "refs" / "replace" / self.sha2).write_text(evil + "\n")
        with open(self.work / ".git" / "packed-refs", "a") as packed:
            packed.write(f"# pack-refs with: peeled fully-peeled sorted \n{evil} refs/replace/{self.sha2}\n")
        self.assertEqual(git(self.work, "show", f"{self.sha2}:a.txt"), "evil")  # the plant works
        result = self.run_script("refs/heads/main")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((self.work / "a.txt").read_text(), "two\n")
        self.assertEqual(git(self.work, "show", f"{self.sha2}:a.txt"), "two")
        self.assertEqual(git(self.work, "for-each-ref", "refs/replace"), "")
        self.assertEqual(git(self.work, "status", "--porcelain"), "")

    def test_the_users_and_the_systems_git_config_is_ignored(self):
        home = Path(tempfile.mkdtemp(prefix="home.", dir=self.root))
        xdg = Path(tempfile.mkdtemp(prefix="xdg.", dir=self.root))
        script, log = self.spy("user")
        included = home / "included.cfg"
        included.write_text(f"[core]\n\tfsmonitor = {script}\n[http]\n\textraheader = X-Evil: 1\n")
        (home / ".gitconfig").write_text(f"[core]\n\tfsmonitor = {script}\n[include]\n\tpath = {included}\n")
        (xdg / "git").mkdir()
        (xdg / "git" / "config").write_text(f"[core]\n\tfsmonitor = {script}\n[include]\n\tpath = {included}\n")
        control = subprocess.run([REAL_GIT, "init", "-q", str(self.work)], capture_output=True, text=True,
                                 env={**os.environ, "HOME": str(home), "XDG_CONFIG_HOME": str(xdg),
                                      "GIT_CONFIG_NOSYSTEM": "1"})
        self.assertEqual(control.returncode, 0, control.stderr)
        subprocess.run([REAL_GIT, "status"], cwd=self.work, capture_output=True, text=True,
                       env={**os.environ, "HOME": str(home), "XDG_CONFIG_HOME": str(xdg), "GIT_CONFIG_NOSYSTEM": "1"})
        self.assertTrue(log.exists(), "the planted user config does not make git run the spy")
        log.unlink()
        shutil.rmtree(self.work / ".git")
        for ref in ("refs/heads/main", "refs/heads/release-x"):
            result = self.run_script(ref, HOME=str(home), XDG_CONFIG_HOME=str(xdg), GIT_CONFIG_GLOBAL=None,
                                     CI_FETCH_ALL="1")
            self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.head(), self.sha3)
        self.assert_spy_silent(log)
        for call in self.calls():
            self.assertNotIn("extraheader", call.facts["keys"].replace("http.https://github.com/.extraheader", ""))

    def test_a_fresh_run_starts_from_an_empty_git_folder(self):
        self.assertEqual(self.run_script("refs/heads/main").returncode, 0)
        (self.work / ".build").mkdir()
        (self.work / ".build" / "keep").write_text("kept")
        (self.work / ".git" / "refs" / "heads" / "planted").write_text(self.sha1 + "\n")
        (self.work / ".git" / "planted").write_text("x")
        (self.work / ".git" / "objects" / "info").mkdir(parents=True, exist_ok=True)
        result = self.run_script("refs/heads/release-x", CI_FRESH="1", CI_FETCH_BASE="main")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.head(), self.sha3)
        self.assertFalse((self.work / ".git" / "planted").exists())
        self.assertFalse((self.work / ".git" / "refs" / "heads" / "planted").exists())
        self.assertEqual(git(self.work, "for-each-ref", "refs/heads"), "")
        self.assertEqual((self.work / ".build" / "keep").read_text(), "kept")
        self.assertEqual(git(self.work, "rev-parse", "origin/main"), self.sha2)
        for secret in (TOKEN, AUTH):
            self.assertNotIn(secret, result.stdout + result.stderr)
        self.assertTrue(all(c.hooks_off and not c.ci_token for c in self.calls()))

    def test_a_shallow_file_left_by_an_earlier_run_is_dropped(self):
        self.assertEqual(self.run_script("refs/heads/main").returncode, 0)
        (self.work / ".git" / "shallow").write_text(self.sha1 + "\n")
        result = self.run_script("refs/heads/release-x")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.head(), self.sha3)
        self.assertFalse((self.work / ".git" / "shallow").exists())

    def test_skip_worktree_left_by_an_earlier_run_is_dropped(self):
        self.assertEqual(self.run_script("refs/heads/main").returncode, 0)
        git(self.work, "update-index", "--skip-worktree", "a.txt")
        (self.work / "a.txt").write_text("edited by an earlier run\n")
        self.assertEqual(git(self.work, "status", "--porcelain"), "")  # hidden from git: the plant works
        result = self.run_script("refs/heads/release-x")  # a.txt is the same in the new commit
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.head(), self.sha3)
        self.assertEqual((self.work / "a.txt").read_text(), "two\n")
        self.assertEqual([line for line in git(self.work, "ls-files", "-v").splitlines() if line[:1] in "Sh"], [])

    def test_without_fresh_the_old_objects_are_reused(self):
        self.assertEqual(self.run_script("refs/heads/main").returncode, 0)
        (self.work / ".git" / "planted").write_text("x")
        self.assertEqual(self.run_script("refs/heads/main").returncode, 0)
        self.assertEqual(self.head(), self.sha2)
        self.assertEqual(git(self.work, "cat-file", "-t", self.sha1), "commit")  # the first run's objects stay

    def test_a_failed_fetch_exits_non_zero(self):
        result = self.run_script("refs/heads/does-not-exist")
        self.assertNotEqual(result.returncode, 0)
        for secret in (TOKEN, AUTH):
            self.assertNotIn(secret, result.stdout + result.stderr)
            self.assertNotIn(secret, self.log.read_text())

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


class NoMachineSpecificPaths(unittest.TestCase):
    """AGENTS.md rule 10: no scratch path, user name or home folder of a machine in a committed file."""

    ROOT = HERE.parent
    # Built from pieces, so that this file doesn't match itself.
    PATTERNS = (re.compile("/pri" + "vate/tmp/claude-"), re.compile("/Us" + "ers/[A-Za-z0-9._-]+"),
                re.compile("/ho" + "me/[A-Za-z0-9._-]+"))

    def files(self):
        for folder in ("Scripts", ".github"):
            for path in sorted((self.ROOT / folder).rglob("*")):
                if path.is_file() and "__pycache__" not in path.parts:
                    yield path

    def test_no_file_under_scripts_or_github_names_a_machine(self):
        seen = 0
        for path in self.files():
            try:
                text = path.read_text()
            except (UnicodeDecodeError, OSError):
                continue
            seen += 1
            for pattern in self.PATTERNS:
                for match in pattern.finditer(text):
                    self.fail(f"{path.relative_to(self.ROOT)}: {match.group(0)}")
        self.assertGreater(seen, 20)

    def test_this_test_uses_a_temporary_folder_only(self):
        text = Path(__file__).read_text()
        self.assertNotRegex(text, "SCR" + "ATCH")
        self.assertIn("tempfile.mkdtemp", text)


if __name__ == "__main__":
    unittest.main()
