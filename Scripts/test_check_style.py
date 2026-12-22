#!/usr/bin/env python3
"""Tests for Scripts/check-style.py, offline: the habits it finds in Swift, and the check, --update and --base on a
small git repository. Run by `make lint`: python3 -B Scripts/test_check_style.py"""
import importlib.util
import os
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(HERE, "check-style.py")
spec = importlib.util.spec_from_file_location("check_style", SCRIPT)
tool = importlib.util.module_from_spec(spec)
spec.loader.exec_module(tool)

CHAIN = "let a = b ? 1 : c ? 2 : 3\n"
WIDE = "(a, b, c, d) = (1, 2, 3, 4)\n"
GIT_ENV = dict(GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_NOSYSTEM="1", GIT_AUTHOR_NAME="test", GIT_COMMITTER_NAME="test",
               GIT_AUTHOR_EMAIL="test@example.invalid", GIT_COMMITTER_EMAIL="test@example.invalid")


def lines(src, habit):
    return [line for line, found in tool.habits_in(src) if found == habit]


class ChainedTernary(unittest.TestCase):
    def found(self, src):
        return lines(src, "chained_ternary")

    def test_each_link_past_the_first_counts(self):
        self.assertEqual(self.found("let a = b ? 1 : 2\n"), [])
        self.assertEqual(self.found(CHAIN), [1])
        self.assertEqual(self.found("let a = b ? 1\n    : c ? 2\n    : d ? 3 : 4\n"), [2, 3])

    def test_in_the_first_branch_and_in_parentheses(self):
        self.assertEqual(self.found("let a = b ? c ? 1 : 2 : 3\n"), [1])
        self.assertEqual(self.found("let a = b ? (c ? 1 : 2) : 3\n"), [1])

    def test_two_apart_are_not_a_chain(self):
        for src in ("f(a ? 1 : 2, b ? 3 : 4)\n", "let x = a ? 1 : 2\nlet y = b ? 3 : 4\n", "x = a ? 1 : 2; y = b ? 3 : 4\n",
                    "let x = a ? f(b ? 1 : 2) : 3\n", "let x = a ? 1 : list.map { $0 ? 2 : 3 }.count\n"):
            self.assertEqual(self.found(src), [], src)

    def test_two_in_one_string_are_not_a_chain(self):
        self.assertEqual(self.found('let s = "\\(a ? "b" : "c"), \\(d ? "e" : "f")"\n'), [])
        self.assertEqual(self.found('let s = "\\(a ? "b" : c ? "d" : "e")"\n'), [1])

    def test_optionals_and_strings_are_not_ternaries(self):
        self.assertEqual(self.found("let a = b?.c ?? d?.e ?? (f as? G)\nlet s = \"x ? y : z ? 1 : 2\"\n"), [])


class FourValues(unittest.TestCase):
    def found(self, src):
        return lines(src, "four_values_assigned")

    def test_four_or_more(self):
        self.assertEqual(self.found("(a, b, c) = (1, 2, 3)\n"), [])
        self.assertEqual(self.found(WIDE), [1])
        self.assertEqual(self.found("init() { (self.a, b, c[0, 1], d) =\n    (1, 2, 3, 4) }\n"), [1])
        self.assertEqual(self.found("let " + WIDE + "x.map { v in (a, b, c, d) = (v, 1, 2, 3) }\n"), [1, 2])

    def test_not_a_comparison_a_call_or_a_returned_tuple(self):
        for src in ("(a, b, c, d) == (1, 2, 3, 4)\n", "f(a, b, c, d)\n", "let (a, b, c, d) = f()\n",
                    "(f(a, b, c, d), e) = (1, 2)\n"):
            self.assertEqual(self.found(src), [], src)


class LongLine(unittest.TestCase):
    def found(self, src):
        return lines(src, "line_over_140")

    def test_over_140(self):
        self.assertEqual(self.found("x" * 140 + "\n"), [])
        self.assertEqual(self.found("\n" + "x" * 141 + "\n"), [2])

    def test_not_for_a_string_that_cannot_be_broken(self):
        self.assertEqual(self.found('let text = tr("%s", "b") + %s\n' % ("s" * 120, "c" * 20)), [])
        self.assertEqual(self.found('let text = tr("%s", "%s")\n' % ("s" * 70, "s" * 70)), [1])
        self.assertEqual(self.found('let s = """\n%s\n"""\n' % ("w " * 80)), [])


class InARepository(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = folder.name
        os.makedirs(os.path.join(self.root, "Sources"))
        os.makedirs(os.path.join(self.root, "Scripts"))
        self.git("init", "-q")
        self.write("A.swift", CHAIN + WIDE)

    def git(self, *args):
        subprocess.run(["git", *args], cwd=self.root, check=True, env=dict(os.environ, **GIT_ENV), capture_output=True)

    def write(self, name, src):
        with open(os.path.join(self.root, "Sources", name), "w", encoding="utf-8") as f:
            f.write(src)

    def listed(self):
        with open(os.path.join(self.root, tool.LIST), encoding="utf-8") as f:
            return f.read()

    def run_tool(self, *args):
        return subprocess.run([sys.executable, "-B", SCRIPT, *args], cwd=self.root, capture_output=True, text=True)

    def commit(self):
        self.git("add", "-A")
        self.git("commit", "-qm", "x")

    def assertRun(self, status, *args, says=""):
        run = self.run_tool(*args)
        self.assertEqual(run.returncode, status, run.stdout + run.stderr)
        self.assertIn(says, run.stdout + run.stderr)

    def test_todays_debt_passes_and_a_new_one_fails(self):
        self.assertRun(1)
        self.assertRun(0, "--update")
        self.assertRun(0)
        self.write("B.swift", CHAIN)
        self.assertRun(1, says="Sources/B.swift:1")

    def test_a_fix_is_locked_in(self):
        self.assertRun(0, "--update")
        self.write("A.swift", WIDE)
        self.assertRun(1, says="fewer")
        self.assertRun(0, "--update")
        self.assertNotIn("\tchained_ternary", self.listed())
        self.assertRun(0)

    def test_update_takes_moved_code_and_refuses_new(self):
        self.assertRun(0, "--update")
        self.write("A.swift", WIDE)
        self.write("B.swift", CHAIN)
        self.assertRun(1)
        self.assertRun(0, "--update")
        self.assertRun(0)
        self.write("C.swift", CHAIN)
        self.assertRun(1, "--update", says="only lowers")

    def test_the_list_may_not_be_longer_than_the_bases(self):
        self.commit()
        self.assertRun(0, "--update")
        self.assertRun(0, "--base", "HEAD")
        self.commit()
        self.assertRun(0, "--base", "HEAD")
        self.write("B.swift", CHAIN)
        with open(os.path.join(self.root, tool.LIST), "a", encoding="utf-8") as f:
            f.write("1\tSources/B.swift\tchained_ternary\n")
        self.assertRun(0)
        self.assertRun(1, "--base", "HEAD", says="lists more chained_ternary")

    def test_a_base_that_is_not_there_is_an_error(self):
        self.commit()
        self.assertRun(0, "--update")
        self.assertNotEqual(self.run_tool("--base", "nowhere").returncode, 0)

    def test_a_file_that_cannot_be_read_fails(self):
        self.write("B.swift", 'let s = "never closed\n')
        self.assertRun(1, says="not read: Sources/B.swift")


if __name__ == "__main__":
    unittest.main()
