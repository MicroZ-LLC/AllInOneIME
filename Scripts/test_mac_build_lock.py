#!/usr/bin/env python3
# Scripts/mac-build-lock.sh, the one lock for full Mac test runs, run as CI and the agents run it, in temporary
# directories and a temporary HOME. Offline; only processes started here are signalled.
#
#   python3 -B Scripts/test_mac_build_lock.py

import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent / "mac-build-lock.sh"
DEADLINE = 30
NAP = f"60.{os.getpid():07d}"
SIGNALS = ((signal.SIGINT, 130), (signal.SIGTERM, 143), (signal.SIGHUP, 129))


def default_signals():
    for number in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP, signal.SIGQUIT):
        signal.signal(number, signal.SIG_DFL)


def alive(pid):
    state = subprocess.run(["ps", "-o", "stat=", "-p", str(pid)], capture_output=True, text=True).stdout.strip()
    return bool(state) and not state.startswith("Z")


def kill_naps():
    listing = subprocess.run(["ps", "-A", "-o", "pid=,args="], capture_output=True, text=True).stdout
    for line in listing.splitlines():
        fields = line.split()
        if fields[1:] == ["sleep", NAP]:
            try:
                os.kill(int(fields[0]), signal.SIGKILL)
            except ProcessLookupError:
                pass


class LockCase(unittest.TestCase):
    def setUp(self):
        self.assertTrue(SCRIPT.is_file(), f"{SCRIPT} does not exist")
        self.tmp = Path(tempfile.mkdtemp(prefix="mac-lock."))
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.addCleanup(kill_naps)
        (self.tmp / "home").mkdir()
        (self.tmp / "locks").mkdir()
        self.lock = self.tmp / "locks" / "build.lock"
        self.ran = self.tmp / "ran"
        self.count = 0

    def env(self, **extra):
        env = {k: v for k, v in os.environ.items() if not k.startswith(("MAC_BUILD_", "GITHUB_"))}
        env.update(HOME=str(self.tmp / "home"), MAC_BUILD_LOCK_DIR=str(self.lock), MAC_BUILD_LOCK_POLL="0.1",
                   MAC_BUILD_LOCK_WAIT="60")
        for name, value in extra.items():
            if value is None:
                env.pop(name, None)
            else:
                env[name] = value
        return env

    def start(self, args, stdin=None, **env):
        self.count += 1
        out, err = self.tmp / f"out{self.count}", self.tmp / f"err{self.count}"
        with open(out, "w") as o, open(err, "w") as e:
            proc = subprocess.Popen(args, env=self.env(**env), stdout=o, stderr=e, cwd=self.tmp,
                                    stdin=subprocess.PIPE if stdin is not None else subprocess.DEVNULL,
                                    start_new_session=True, preexec_fn=default_signals)
        proc.out, proc.err = out, err
        self.addCleanup(self.stop, proc)
        if stdin is not None:
            proc.stdin.write(stdin.encode())
            proc.stdin.close()
        return proc

    def stop(self, proc):
        if proc.poll() is None:
            try:
                os.killpg(proc.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
        proc.wait(timeout=DEADLINE)

    def locked(self, *command, **kwargs):
        return self.start([str(SCRIPT), *command], **kwargs)

    def finish(self, proc):
        try:
            proc.wait(timeout=DEADLINE)
        except subprocess.TimeoutExpired:
            self.fail(f"still running after {DEADLINE} s: {proc.err.read_text()}")
        proc.stdout_text, proc.stderr_text = proc.out.read_text(), proc.err.read_text()
        return proc

    def run_locked(self, *command, **kwargs):
        return self.finish(self.locked(*command, **kwargs))

    def mark(self, **env):
        return self.run_locked("touch", str(self.ran), **env)

    def until(self, condition, what):
        end = time.monotonic() + DEADLINE
        while not condition():
            if time.monotonic() > end:
                self.fail(f"timed out waiting for {what}")
            time.sleep(0.02)

    def holder(self, *command):
        proc = self.start(list(command) or ["sleep", NAP])
        return proc

    def hold(self, pid, age=None):
        self.lock.mkdir(exist_ok=True)
        if pid is not None:
            (self.lock / "pid").write_text(f"{pid}\n")
        if age is not None:
            then = time.time() - age
            os.utime(self.lock, (then, then))

    def pid_in_lock(self):
        return (self.lock / "pid").read_text().strip()

    def dead_pid(self):
        proc = subprocess.Popen(["true"])
        proc.wait()
        return proc.pid

    def assert_ran(self, proc, code=0):
        self.assertEqual(proc.returncode, code, proc.stderr_text)

    def assert_gave_up(self, proc):
        self.assert_ran(proc, 75)
        self.assertFalse(self.ran.exists(), "the command ran without the lock")


class RunningTests(LockCase):
    def test_it_is_an_executable_bash_script(self):
        self.assertTrue(os.access(SCRIPT, os.X_OK))
        self.assertEqual(SCRIPT.read_text().splitlines()[0], "#!/bin/bash")

    def test_no_command_is_a_usage_error(self):
        proc = self.run_locked()
        self.assert_ran(proc, 2)
        self.assertEqual(proc.stdout_text, "")
        self.assertIn("usage", proc.stderr_text.lower())
        self.assertFalse(self.lock.exists())

    def test_arguments_stdin_stdout_stderr_and_exit_code_pass_through(self):
        arguments = ["a b", "", "*", "$HOME", "x'y\"z", "-n", "--", "two\nlines", "back\\slash"]
        program = "import json,sys; print(json.dumps([sys.argv[1:], sys.stdin.read()])); print('oops', file=sys.stderr); sys.exit(7)"
        proc = self.run_locked(sys.executable, "-c", program, *arguments, stdin="one\ntwo  three\n")
        self.assert_ran(proc, 7)
        self.assertEqual(json.loads(proc.stdout_text), [arguments, "one\ntwo  three\n"])
        self.assertIn("oops", proc.stderr_text)
        self.assertFalse(self.lock.exists())

    def test_the_pid_file_holds_the_scripts_own_pid_while_the_command_runs(self):
        proc = self.run_locked("cat", str(self.lock / "pid"))
        self.assert_ran(proc)
        self.assertEqual(proc.stdout_text.strip(), str(proc.pid))
        self.assertFalse(self.lock.exists())

    def test_the_default_lock_is_under_agent_work_or_else_in_home(self):
        home = self.tmp / "home"
        unset = dict(MAC_BUILD_LOCK_DIR=None, MAC_BUILD_LOCK_WAIT=None, MAC_BUILD_LOCK_POLL=None)
        proc = self.run_locked("test", "-f", str(home / ".mac-build.lock" / "pid"), **unset)
        self.assert_ran(proc)
        self.assertFalse((home / "agent-work").exists())
        (home / "agent-work").mkdir()
        proc = self.run_locked("test", "-f", str(home / "agent-work" / ".mac-build.lock" / "pid"), **unset)
        self.assert_ran(proc)
        self.assertEqual(list((home / "agent-work").glob(".mac-build.lock")), [])

    def test_a_pid_changed_by_someone_else_keeps_the_lock(self):
        other = self.holder()
        proc = self.run_locked("sh", "-c", 'echo "$1" > "$2"', "sh", str(other.pid), str(self.lock / "pid"))
        self.assert_ran(proc)
        self.assertEqual(self.pid_in_lock(), str(other.pid))

    def test_bad_values_are_errors_and_the_command_does_not_run(self):
        cases = [("MAC_BUILD_LOCK_WAIT", v) for v in ("abc", "-1", "1.5", "5s", "1 2")]
        cases += [("MAC_BUILD_LOCK_POLL", v) for v in ("abc", "-1", "1..2", "1,5", "5s")]
        for name, value in cases:
            with self.subTest(name=name, value=value):
                proc = self.mark(**{name: value})
                self.assert_ran(proc, 2)
                self.assertIn(name, proc.stderr_text)
                self.assertFalse(self.ran.exists())

    def test_a_lock_that_cannot_be_made_is_an_error_not_an_endless_wait(self):
        locks = [self.tmp / "missing" / "build.lock"]
        if os.geteuid() != 0:
            closed = self.tmp / "closed"
            closed.mkdir(mode=0o500)
            self.addCleanup(closed.chmod, 0o700)
            locks.append(closed / "build.lock")
        for lock in locks:
            with self.subTest(lock=lock.parent.name):
                proc = self.mark(MAC_BUILD_LOCK_DIR=str(lock), MAC_BUILD_LOCK_WAIT="1800")
                self.assertNotEqual(proc.returncode, 0)
                self.assertTrue(proc.stderr_text.strip())
                self.assertFalse(self.ran.exists())
        self.assertFalse((self.tmp / "missing").exists())


class HolderTests(LockCase):
    def test_a_live_holder_is_waited_for_and_named_without_its_command_line(self):
        first = self.holder("sh", "-c", f"sleep {NAP}; : FIRST_SECRET")
        second = self.holder("sh", "-c", f"sleep {NAP}; : SECOND_SECRET")
        self.hold(first.pid)
        proc = self.locked("touch", str(self.ran))
        self.until(lambda: str(first.pid) in proc.err.read_text(), "the holder's PID on stderr")
        self.hold(second.pid)
        self.until(lambda: str(second.pid) in proc.err.read_text(), "the new holder's PID on stderr")
        time.sleep(0.5)
        self.assertIsNone(proc.poll())
        self.assertFalse(self.ran.exists())
        self.assertLess(len(proc.err.read_text().splitlines()), 5, "one message per holder, not one per try")
        self.stop(second)
        self.finish(proc)
        self.assert_ran(proc)
        self.assertTrue(self.ran.exists())
        self.assertNotIn("SECRET", proc.stderr_text)
        self.assertFalse(self.lock.exists())

    def test_the_wait_limit_exits_75_and_leaves_the_lock(self):
        other = self.holder()
        for wait, actions in (("0", None), ("1", None), ("1", "true")):
            with self.subTest(wait=wait, actions=actions):
                self.hold(other.pid)
                proc = self.mark(MAC_BUILD_LOCK_WAIT=wait, GITHUB_ACTIONS=actions)
                self.assert_gave_up(proc)
                errors = [line for line in proc.stderr_text.splitlines() if str(self.lock) in line]
                self.assertTrue(errors, proc.stderr_text)
                line = errors[-1]
                self.assertIn(str(other.pid), line)
                self.assertIn(wait, line.replace(str(self.lock), "").replace(str(other.pid), ""))
                self.assertEqual(line.startswith("::error::"), actions == "true", line)
                self.assertEqual(self.pid_in_lock(), str(other.pid))
                self.assertEqual(os.listdir(self.lock), ["pid"])

    def test_wait_0_takes_a_free_or_dead_lock(self):
        self.assert_ran(self.mark(MAC_BUILD_LOCK_WAIT="0"))
        self.hold(self.dead_pid())
        self.assert_ran(self.mark(MAC_BUILD_LOCK_WAIT="0"))
        self.assertFalse(self.lock.exists())

    def test_a_dead_holder_is_taken_over_at_once(self):
        self.hold(self.dead_pid())
        proc = self.mark(MAC_BUILD_LOCK_POLL="20", MAC_BUILD_LOCK_WAIT="20")
        self.assert_ran(proc)
        self.assertTrue(self.ran.exists())
        self.assertFalse(self.lock.exists())

    def test_an_old_lock_of_a_live_holder_is_not_stale(self):
        self.hold(self.holder().pid, age=3600)
        self.assert_gave_up(self.mark(MAC_BUILD_LOCK_WAIT="0"))

    def test_another_users_process_counts_as_alive(self):
        ancestors, pid = set(), os.getpid()
        while pid > 1:
            ancestors.add(pid)
            pid = int(subprocess.run(["ps", "-o", "ppid=", "-p", str(pid)], capture_output=True, text=True).stdout or 0)
        listing = subprocess.run(["ps", "-A", "-o", "pid=,uid="], capture_output=True, text=True).stdout
        others = sorted(int(p) for p, uid in (line.split() for line in listing.splitlines())
                        if int(uid) != os.getuid() and int(p) > 1 and int(p) not in ancestors)
        if not others:
            self.skipTest("no other user's process to see")
        self.hold(others[0])
        self.assert_gave_up(self.mark(MAC_BUILD_LOCK_WAIT="0"))

    def test_a_lock_without_a_valid_pid_is_a_starting_holder_until_60_s_old(self):
        for text in (None, "", "abc", "0", "-5"):
            for age, stale in ((0, False), (30, False), (120, True)):
                with self.subTest(pid=text, age=age):
                    shutil.rmtree(self.lock, True)
                    if self.ran.exists():
                        self.ran.unlink()
                    self.hold(text, age=age)
                    proc = self.mark(MAC_BUILD_LOCK_WAIT="0")
                    if stale:
                        self.assert_ran(proc)
                        self.assertTrue(self.ran.exists())
                    else:
                        self.assert_gave_up(proc)
                        self.assertTrue(self.lock.is_dir())

    def test_a_lock_that_vanishes_during_a_try_is_no_error(self):
        churn = """
import os, sys, time
lock, ready = sys.argv[1:]
open(ready, "w").close()
end = time.monotonic() + 120
while time.monotonic() < end:
    try:
        os.mkdir(lock)
        os.rmdir(lock)
    except OSError:
        pass
"""
        ready = self.tmp / "ready"
        churner = self.start([sys.executable, "-c", churn, str(self.lock), str(ready)])
        self.until(ready.exists, "the churner to start")
        env = self.env(MAC_BUILD_LOCK_POLL="0.01")

        def run(_):
            return subprocess.run([str(SCRIPT), "true"], env=env, capture_output=True, text=True, timeout=90)

        with ThreadPoolExecutor(4) as pool:
            runs = list(pool.map(run, range(40)))
        self.assertIsNone(churner.poll(), churner.err.read_text())
        self.stop(churner)
        self.assertEqual([(r.returncode, r.stderr) for r in runs if r.returncode], [])

    def waiters(self, prepare, rounds, number=12):
        sentinel = self.lock.parent / "other.lock"
        sentinel.mkdir()
        (sentinel / "pid").write_text("kept\n")
        command = ('mkdir "$1" 2>/dev/null || { echo overlap >> "$2"; exit 9; }; sleep 0.05; '
                   'echo ran >> "$3"; rmdir "$1" || exit 8')
        gated = 'i=0; while [ ! -e "$1" ] && [ $i -lt 1000 ]; do sleep 0.01; i=$((i+1)); done; shift; exec "$@"'
        for turn in range(rounds):
            with self.subTest(round=turn):
                gate, overlap, ran = (self.tmp / f"{name}{turn}" for name in ("gate", "overlap", "done"))
                prepare()
                procs = [self.start(["bash", "-c", gated, "bash", str(gate), str(SCRIPT), "sh", "-c", command, "sh",
                                     str(self.tmp / "marker"), str(overlap), str(ran)]) for _ in range(number)]
                gate.touch()
                for proc in procs:
                    self.finish(proc)
                self.assertFalse(overlap.exists(), "two holders at once")
                self.assertEqual([p.returncode for p in procs], [0] * number, procs[0].stderr_text)
                self.assertEqual(len(ran.read_text().splitlines()), number)
                self.assertFalse(self.lock.exists())
        self.assertEqual((sentinel / "pid").read_text(), "kept\n")
        strays = [n for n in os.listdir(self.lock.parent) if not n.startswith(self.lock.name) and n != "other.lock"]
        self.assertEqual(strays, [])

    def test_many_waiters_on_a_dead_holder_never_hold_at_once(self):
        self.waiters(lambda: self.hold(self.dead_pid()), rounds=3)

    def test_many_waiters_on_an_old_lock_without_a_pid_never_hold_at_once(self):
        self.waiters(lambda: self.hold(None, age=120), rounds=1)


class BootTests(LockCase):
    """The file `boot` beside `pid`: a lock from before a restart is stale whatever process has its PID now."""

    EARLIER = "00000000-0000-4000-8000-000000000000"

    def this_boot(self):
        shown = subprocess.run(["/usr/sbin/sysctl", "-n", "kern.bootsessionuuid"], capture_output=True, text=True)
        if shown.returncode or not shown.stdout.strip():
            self.skipTest("no kern.bootsessionuuid here")
        return shown.stdout.strip()

    def hold_from(self, boot, pid):
        shutil.rmtree(self.lock, True)
        self.ran.unlink(missing_ok=True)
        self.hold(pid)
        if boot is not None:
            (self.lock / "boot").write_text(boot)

    def judged_by_the_pid(self):
        return (("this start", self.this_boot() + "\n"), ("no boot", None), ("empty", ""), ("blank", "\n"))

    def test_a_lock_names_this_start_of_the_computer_beside_the_same_pid_file(self):
        proc = self.run_locked("sh", "-c", 'ls "$1"; cat "$1/boot"; cp "$1/pid" "$2"', "sh", str(self.lock), str(self.tmp / "pid"))
        self.assert_ran(proc)
        self.assertEqual(proc.stdout_text.split(), ["boot", "pid", self.this_boot()])
        self.assertEqual((self.tmp / "pid").read_text(), f"{proc.pid}\n")

    def test_a_lock_from_another_start_is_taken_over_at_once_though_its_pid_lives(self):
        self.this_boot()
        for name, pid in (("the test itself", os.getpid()), ("another process", self.holder().pid), ("no PID", None)):
            with self.subTest(pid=name):
                self.hold_from(self.EARLIER + "\n", pid)
                proc = self.run_locked("cat", str(self.lock / "pid"), str(self.lock / "boot"), MAC_BUILD_LOCK_WAIT="0")
                self.assert_ran(proc)
                self.assertEqual(proc.stdout_text.split(), [str(proc.pid), self.this_boot()], "it ran without a lock of its own")
                self.assertNotIn("waiting", proc.stderr_text)
                self.assertFalse(self.lock.exists())

    def test_a_live_pid_is_waited_for_when_the_boot_file_tells_no_other_start(self):
        for name, boot in self.judged_by_the_pid():
            with self.subTest(boot=name):
                other = self.holder()
                self.hold_from(boot, other.pid)
                self.assert_gave_up(self.mark(MAC_BUILD_LOCK_WAIT="0"))
                self.assertEqual(self.pid_in_lock(), str(other.pid))
                self.assertEqual((self.lock / "boot").read_text() if boot is not None else None, boot)
                proc = self.locked("touch", str(self.ran))
                self.until(lambda: str(other.pid) in proc.err.read_text(), "the wait to start")
                self.assertFalse(self.ran.exists())
                self.stop(other)
                self.assert_ran(self.finish(proc))
                self.assertTrue(self.ran.exists())

    def test_a_dead_pid_is_taken_over_when_the_boot_file_tells_no_other_start(self):
        for name, boot in self.judged_by_the_pid():
            with self.subTest(boot=name):
                self.hold_from(boot, self.dead_pid())
                proc = self.run_locked("cat", str(self.lock / "pid"), MAC_BUILD_LOCK_WAIT="0")
                self.assert_ran(proc)
                self.assertEqual(proc.stdout_text.strip(), str(proc.pid))
                self.assertFalse(self.lock.exists())

    def test_the_whole_lock_directory_is_gone_when_the_command_ends(self):
        for code in (0, 7):
            with self.subTest(code=code):
                proc = self.run_locked("sh", "-c", 'test -f "$1/pid" && test -f "$1/boot" || exit 9; exit "$2"', "sh", str(self.lock), str(code))
                self.assert_ran(proc, code)
                self.assertEqual(os.listdir(self.lock.parent), [self.lock.name + ".guard"])


class OrphanTests(LockCase):
    """A waiting script whose parent process is gone, as after a cancelled GitHub Actions job."""

    def wait_under_a_parent(self, **env):
        other = self.holder()
        self.hold(other.pid)
        pid, self.code, recorder = self.tmp / "pid", self.tmp / "code", self.tmp / "recorder"
        # Nobody can wait for an orphan's exit code: the script's bash reads this file first and writes the code down.
        recorder.write_text(f"exit() {{ echo \"$1\" > '{self.code}'; builtin exit \"$1\"; }}\n")
        parent = self.start(["sh", "-c", '"$@" & echo $! > "$0.new"; mv "$0.new" "$0"; wait $!; exit $?', str(pid),
                             str(SCRIPT), "touch", str(self.ran)], BASH_ENV=str(recorder), **env)
        self.until(pid.exists, "the script to start")
        script = int(pid.read_text())
        self.addCleanup(self.kill_script, script)
        self.until(lambda: str(other.pid) in parent.err.read_text(), "the wait to start")
        return other, parent, script

    def kill_script(self, pid):
        args = subprocess.run(["ps", "-o", "args=", "-p", str(pid)], capture_output=True, text=True).stdout
        if str(SCRIPT) in args:
            os.kill(pid, signal.SIGKILL)

    def orphan(self, parent, script):
        parent.kill()
        parent.wait(timeout=DEADLINE)
        self.assertTrue(alive(script), "the script ended with its parent, before it could notice")

    def exit_code(self):
        self.until(lambda: self.code.exists() and self.code.read_text().strip(), "the script's exit code")
        return int(self.code.read_text())

    def test_in_github_actions_an_orphan_stops_waiting_and_leaves_the_lock(self):
        other, parent, script = self.wait_under_a_parent(GITHUB_ACTIONS="true", MAC_BUILD_LOCK_POLL="5",
                                                         MAC_BUILD_LOCK_WAIT="1800")
        self.orphan(parent, script)
        self.until(lambda: not alive(script), "the orphan to stop within six polls")
        self.assertEqual(self.exit_code(), 75, parent.err.read_text())
        self.assertFalse(self.ran.exists(), "the command ran without the lock")
        self.assertTrue(alive(other.pid))
        self.assertEqual(self.pid_in_lock(), str(other.pid))
        self.assertEqual(os.listdir(self.lock), ["pid"])

    def test_outside_github_actions_an_orphan_waits_on_and_runs_its_command(self):
        for actions in (None, "false"):
            with self.subTest(actions=actions):
                for path in (self.ran, self.tmp / "pid", self.tmp / "code"):
                    path.unlink(missing_ok=True)
                other, parent, script = self.wait_under_a_parent(GITHUB_ACTIONS=actions)
                self.orphan(parent, script)
                time.sleep(2)
                self.assertTrue(alive(script), parent.err.read_text())
                self.assertFalse(self.ran.exists())
                self.stop(other)
                self.assertEqual(self.exit_code(), 0, parent.err.read_text())
                self.assertTrue(self.ran.exists())
                self.until(lambda: not self.lock.exists(), "the lock to be given back")

    def test_in_github_actions_a_script_with_a_living_parent_waits_as_before(self):
        other, parent, script = self.wait_under_a_parent(GITHUB_ACTIONS="true")
        time.sleep(2)
        self.assertTrue(alive(script), parent.err.read_text())
        self.assertFalse(self.ran.exists())
        self.assertEqual(self.pid_in_lock(), str(other.pid))
        self.stop(other)
        self.finish(parent)
        self.assert_ran(parent)
        self.assertEqual(self.exit_code(), 0)
        self.assertTrue(self.ran.exists())
        self.assertFalse(self.lock.exists())


class NestedTests(LockCase):
    def test_a_nested_run_just_runs_and_leaves_the_lock(self):
        outer = 'MAC_BUILD_LOCK_WAIT=0 "$1" true || exit; cat "$2"'
        proc = self.run_locked("sh", "-c", outer, "sh", str(SCRIPT), str(self.lock / "pid"))
        self.assert_ran(proc)
        self.assertEqual(proc.stdout_text.strip(), str(proc.pid))
        self.assertFalse(self.lock.exists())

    def test_a_holder_that_is_a_distant_ancestor_lets_the_command_run(self):
        self.hold(os.getpid())
        inner = 'sh -c \'"$0" touch "$1"; exit $?\' "$1" "$2"; exit $?'
        proc = self.finish(self.start(["sh", "-c", inner, "sh", str(SCRIPT), str(self.ran)], MAC_BUILD_LOCK_WAIT="0"))
        self.assert_ran(proc)
        self.assertTrue(self.ran.exists())
        self.assertEqual(self.pid_in_lock(), str(os.getpid()))


class SignalTests(LockCase):
    def tree(self, grandchild=f"exec sleep {NAP}"):
        gc, ready = self.tmp / "gc", self.tmp / "ready"
        for path in (gc, ready):
            if path.exists():
                path.unlink()
        middle = f'sh -c "$3" & echo $! > "$1"; touch "$2"; wait'
        proc = self.locked("sh", "-c", 'sh -c "$0" sh "$@" & wait', middle, str(gc), str(ready), grandchild)
        self.until(ready.exists, "the command to start")
        return proc, int(gc.read_text())

    def assert_stopped(self, proc, grandchild, code):
        self.finish(proc)
        self.assert_ran(proc, code)
        self.until(lambda: not alive(grandchild), "the grandchild to die")
        self.assertFalse(self.lock.exists())

    def test_int_term_and_hup_stop_the_command_and_its_grandchildren(self):
        for number, code in SIGNALS:
            with self.subTest(signal=number):
                proc, grandchild = self.tree()
                proc.send_signal(number)
                self.assert_stopped(proc, grandchild, code)

    def test_a_grandchild_that_ignores_the_signal_is_killed(self):
        proc, grandchild = self.tree(f"trap '' INT TERM HUP; exec sleep {NAP}")
        time.sleep(0.3)
        proc.send_signal(signal.SIGTERM)
        self.assert_stopped(proc, grandchild, 143)

    def test_the_lock_is_held_until_the_command_has_stopped(self):
        ready, seen = self.tmp / "ready", self.tmp / "seen"
        command = ('trap \'sleep 1; if [ -f "$MAC_BUILD_LOCK_DIR/pid" ]; then echo held; else echo gone; fi > "$2"; '
                   'exit 0\' INT TERM HUP; touch "$1"; i=0; while [ $i -lt 300 ]; do sleep 0.1; i=$((i+1)); done')
        proc = self.locked("sh", "-c", command, "sh", str(ready), str(seen))
        self.until(ready.exists, "the command to start")
        proc.send_signal(signal.SIGTERM)
        self.finish(proc)
        self.assert_ran(proc, 143)
        self.assertEqual(seen.read_text().strip(), "held")
        self.assertFalse(self.lock.exists())

    def test_a_signal_while_waiting_ends_it_and_leaves_the_lock(self):
        other = self.holder()
        self.hold(other.pid)
        for number, code in SIGNALS:
            with self.subTest(signal=number):
                proc = self.locked("touch", str(self.ran))
                self.until(lambda: str(other.pid) in proc.err.read_text(), "the wait to start")
                proc.send_signal(number)
                self.finish(proc)
                self.assertIn(proc.returncode, (code, -number), proc.stderr_text)
                self.assertFalse(self.ran.exists())
                self.assertEqual(self.pid_in_lock(), str(other.pid))

    def test_after_kill_the_next_run_takes_the_lock_over(self):
        proc, _ = self.tree()
        proc.send_signal(signal.SIGKILL)
        self.finish(proc)
        self.assertEqual(self.pid_in_lock(), str(proc.pid))
        self.assert_ran(self.mark(MAC_BUILD_LOCK_WAIT="0"))
        self.assertTrue(self.ran.exists())
        self.assertFalse(self.lock.exists())


if __name__ == "__main__":
    unittest.main()
