#!/usr/bin/env python3
"""Tests for Scripts/check-warnings.py, offline: the warnings it reads in a build's output, and the check, --update and
--base with stand-ins for the build and for `swift --version`. Run by `make lint`:
python3 -B Scripts/test_check_warnings.py"""
import importlib.util
import os
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(HERE, "check-warnings.py")
spec = importlib.util.spec_from_file_location("check_warnings", SCRIPT)
tool = importlib.util.module_from_spec(spec)
spec.loader.exec_module(tool)

GIT_ENV = dict(GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_NOSYSTEM="1", GIT_AUTHOR_NAME="test", GIT_COMMITTER_NAME="test",
               GIT_AUTHOR_EMAIL="test@example.invalid", GIT_COMMITTER_EMAIL="test@example.invalid")


class ReadsTheOutput(unittest.TestCase):
    def read(self, line):
        return tool.warning_in(line, "/r/Sources")

    def test_plain_and_with_a_terminals_codes_and_link(self):
        want = ("Sources/M/A.swift", 66, 92, "reference to 'self' in code")
        self.assertEqual(self.read("/r/Sources/M/A.swift:66:92: warning: reference to 'self' in code\n"), want)
        self.assertEqual(self.read("/r/Sources/M/A.swift:66:92: warning: reference to 'self' in code [#Captures]\n"), want)
        self.assertEqual(self.read(
            "/r/Sources/M/A.swift:66:92: \x1b[1;33mwarning: \x1b[1;39mreference to 'self' in code\x1b[0;0m "
            "[#\x1b]8;;https://docs.swift.org/captures\x1b\\Captures\x1b]8;;\x1b\\]\n"), want)

    def test_only_this_packages_sources(self):
        for line in ("/r/.build/checkouts/Core/Sources/A.swift:1:1: warning: x", "/r/Tests/A.swift:1:1: warning: x",
                     "/r/Sources/M/A.swift:1:1: error: x", "/r/Sources/M/A.swift:1:1: note: x", "warning: x",
                     " 3 |     `- warning: x"):
            self.assertIsNone(self.read(line), line)


class WithABuild(unittest.TestCase):
    """The build is `sh -c "cat out; exit N"`; `swift` is a stub on PATH that tells a version."""

    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = os.path.realpath(folder.name)
        for name in ("Sources/M", "Scripts", "bin"):
            os.makedirs(os.path.join(self.root, name))
        self.write("Sources/M/A.swift", "let a = 1\n")
        self.git("init", "-q")
        self.compiler("9.1")
        self.warns(("A", 1, "old"), ("A", 5, "old"), ("A", 7, "other"))
        self.assertRun(0, "--update", says="updated: 3")

    def write(self, name, text):
        with open(os.path.join(self.root, name), "w", encoding="utf-8") as f:
            f.write(text)

    def git(self, *args):
        subprocess.run(["git", *args], cwd=self.root, check=True, env=dict(os.environ, **GIT_ENV), capture_output=True)

    def commit(self):
        self.git("add", "-A")
        self.git("commit", "-qm", "x")

    def compiler(self, version):
        self.write("bin/swift", "#!/bin/sh\necho 'swift-driver version: 1 Apple Swift version %s (x)'\n" % version)
        os.chmod(os.path.join(self.root, "bin/swift"), 0o755)

    def warns(self, *warnings):
        self.write("out", "".join("%s/Sources/M/%s.swift:%d:1: warning: %s\n" % (self.root, file, line, text)
                                  for file, line, text in warnings))

    def run_tool(self, *args, build=True, build_status=0, actions="false"):
        command = ["--", "sh", "-c", "cat out; exit %d" % build_status] if build else []
        env = dict(os.environ, PATH=os.path.join(self.root, "bin") + os.pathsep + os.environ["PATH"], GITHUB_ACTIONS=actions)
        return subprocess.run([sys.executable, "-B", SCRIPT, *args, *command], cwd=self.root, env=env,
                              capture_output=True, text=True)

    def assertRun(self, status, *args, says="", **kwargs):
        run = self.run_tool(*args, **kwargs)
        self.assertEqual(run.returncode, status, run.stdout + run.stderr)
        self.assertIn(says, run.stdout + run.stderr)

    def test_todays_pass_on_other_lines_and_told_twice(self):
        self.warns(("A", 2, "old"), ("A", 9, "old"), ("A", 9, "old"), ("A", 7, "other"))
        self.assertRun(0, says="nothing new (3 listed)")

    def test_a_new_one_fails_and_is_named(self):
        self.warns(("A", 1, "old"), ("A", 5, "old"), ("A", 7, "other"), ("B", 4, "fresh"))
        self.assertRun(3, says="new: Sources/M/B.swift:4:1: fresh")
        self.assertRun(3, says="::error file=Sources/M/B.swift,line=4", actions="true")

    def test_one_more_of_a_listed_one_fails(self):
        self.warns(("A", 1, "old"), ("A", 5, "old"), ("A", 6, "old"), ("A", 7, "other"))
        self.assertRun(3, says="new: Sources/M/A.swift:6:1: old")

    def test_a_build_that_tells_fewer_fails_until_the_list_is_lowered(self):
        self.warns(("A", 1, "old"))
        self.assertRun(3, says="listed 2 times, told 1")
        self.assertRun(0, "--update", says="updated: 1")
        self.assertRun(0)

    def test_update_takes_a_renamed_file_and_refuses_more(self):
        self.warns(("A", 1, "old"), ("B", 5, "old"), ("B", 7, "other"))
        self.assertRun(3)
        self.assertRun(0, "--update")
        self.assertRun(0)
        self.warns(("A", 1, "old"), ("B", 5, "old"), ("B", 7, "other"), ("B", 8, "fresh"))
        self.assertRun(1, "--update", says="only lowers")

    def test_another_compiler(self):
        self.commit()
        self.compiler("9.2")
        self.assertRun(0)
        self.warns(("A", 1, "old"))
        self.assertRun(0, says="this is Swift version 9.2")
        self.warns(*[("A", line, "told since 9.2") for line in range(1, 6)])
        self.assertRun(3, says="made with Swift version 9.1")
        self.assertRun(1, "--update", says="only lowers")
        self.warns(("A", 1, "old"), ("A", 2, "old"))
        self.assertRun(0, "--update", says="updated: 2")
        self.assertRun(0, "--base", "HEAD", build=False)

    def test_a_longer_list_fails_whatever_compiler_it_names(self):
        self.commit()
        path = os.path.join(self.root, tool.LIST)
        with open(path, encoding="utf-8") as f:
            listed = f.read().replace("9.1", "9.2")
        self.write(tool.LIST, listed + "1\tSources/M/B.swift\tfresh\n")
        self.assertRun(1, "--base", "HEAD", build=False, says="Sources/M/B.swift: fresh")

    def test_the_list_may_not_be_longer_than_the_bases(self):
        self.commit()
        self.assertRun(0, "--base", "HEAD", build=False)
        with open(os.path.join(self.root, tool.LIST), "a", encoding="utf-8") as f:
            f.write("1\tSources/M/B.swift\tfresh\n")
        self.assertRun(1, "--base", "HEAD", build=False, says="Sources/M/B.swift: fresh")

    def test_a_fixed_one_pays_for_no_other(self):
        self.commit()
        self.warns(("A", 1, "old"), ("A", 5, "old"), ("A", 7, "fresh"))
        self.assertRun(1, "--update", says="fresh (1, was 0)")
        path = os.path.join(self.root, tool.LIST)
        with open(path, encoding="utf-8") as f:
            listed = f.read()
        self.write(tool.LIST, listed.replace("\tother", "\tfresh"))
        self.assertRun(1, "--base", "HEAD", build=False, says="Sources/M/A.swift: fresh")
        for count in (0, -1):
            self.write(tool.LIST, listed + "%d\tSources/M/B.swift\tother\n" % count)
            self.assertRun(1, "--base", "HEAD", build=False, says="a count under 1")
            self.assertRun(1, says="a count under 1")

    def test_the_same_warning_fixed_in_one_file_pays_for_none_in_another(self):
        self.commit()
        self.warns(("A", 1, "old"), ("A", 7, "other"), ("B", 5, "old"))
        self.assertRun(0, "--update")
        self.assertRun(1, "--base", "HEAD", build=False, says="Sources/M/B.swift: old (1, was 0)")

    def test_a_renamed_file_keeps_its_own(self):
        self.commit()
        self.git("mv", "Sources/M/A.swift", "Sources/M/B.swift")
        self.warns(("B", 1, "old"), ("B", 5, "old"), ("B", 7, "other"))
        self.assertRun(0, "--update")
        self.assertRun(0, "--base", "HEAD", build=False)

    def test_in_ci_a_fixed_one_leaves_the_list_whatever_compiler_it_names(self):
        self.compiler("9.2")
        self.warns(("A", 1, "old"))
        self.assertRun(0)
        self.assertRun(3, says="listed 2 times, told 1", actions="true")

    def test_the_list_stays_when_it_is_empty(self):
        self.warns()
        self.assertRun(0, "--update", says="updated: 0")
        self.assertRun(0)
        self.commit()
        os.remove(os.path.join(self.root, tool.LIST))
        self.assertRun(3, says="no Scripts/compiler-warnings.txt")
        self.assertRun(3, "--base", "HEAD", build=False, says="no Scripts/compiler-warnings.txt")

    def test_a_base_without_a_list(self):
        os.rename(os.path.join(self.root, tool.LIST), os.path.join(self.root, "kept"))
        self.commit()
        os.rename(os.path.join(self.root, "kept"), os.path.join(self.root, tool.LIST))
        self.assertRun(0, "--base", "HEAD", build=False)

    def test_a_build_that_fails_keeps_its_status(self):
        self.assertRun(7, build_status=7)

    def test_the_sources_are_touched_so_that_they_compile_again(self):
        path = os.path.join(self.root, "Sources/M/A.swift")
        os.utime(path, (1, 1))
        self.assertRun(0)
        self.assertGreater(os.path.getmtime(path), 1)


if __name__ == "__main__":
    unittest.main()
