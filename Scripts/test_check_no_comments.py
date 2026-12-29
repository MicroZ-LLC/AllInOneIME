#!/usr/bin/env python3
"""Tests for Scripts/check-no-comments.py, offline: its lexer on tricky Swift, and --check and --fix on a small git
repository. Run by `make lint`: python3 -B Scripts/test_check_no_comments.py"""
import importlib.util
import os
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(HERE, "check-no-comments.py")
spec = importlib.util.spec_from_file_location("check_no_comments", SCRIPT)
tool = importlib.util.module_from_spec(spec)
spec.loader.exec_module(tool)


def comments(src):
    removed, _, _ = tool.find_comments(src)
    return [src[s:e] for s, e, _ in removed]


class Lexer(unittest.TestCase):
    def test_strings_holding_comment_markers_are_code(self):
        self.assertEqual(comments('let s = "a // b /* c */"\n'), [])
        self.assertEqual(comments('let u = URL(string: "https://example.com/a")!\n'), [])
        self.assertEqual(comments('let s = "a\\"// b"\n'), [])

    def test_interpolation(self):
        src = 'let s = "x\\(f("y // z", g(")")) /* c */)// w"\n'
        self.assertEqual(comments(src), ["/* c */"])

    def test_raw_strings(self):
        self.assertEqual(comments('let r = #"a"b\\"// c"#\nlet q = ##"x"#y // z"##\n'), [])
        self.assertEqual(comments('let a = [#""x""#, #""""#] // c\n'), ["// c"])

    def test_multiline_strings(self):
        src = 'let s = """\n    // not a comment\n    /* nor this */\n    """ // one\n'
        self.assertEqual(comments(src), ["// one"])
        src = 'let s = #"""\n  """ // inside\n  """# // two\n'
        self.assertEqual(comments(src), ["// two"])

    def test_nested_block_comments(self):
        self.assertEqual(comments("a /* x /* y */ z */ b\n"), ["/* x /* y */ z */"])
        self.assertEqual(tool.strip("a /* x /* y */ z */ b\n"), "a b\n")

    def test_regex_literals(self):
        self.assertEqual(comments('let r = #/a"b//c/#\nlet b = try /[/"]+\\//.wholeMatch(in: s)\n'), [])
        self.assertEqual(comments("let d = a / b / c // z\n"), ["// z"])

    def test_kept_directives(self):
        src = ("// swift-tools-version: 6.0\nimport P\n// swiftlint:disable:next force_cast\n"
               "let x = y as! Z // swiftlint:disable:this force_cast\n")
        self.assertEqual(comments(src), [])
        self.assertEqual(tool.strip(src), src)

    def test_only_tool_directives_are_kept(self):
        src = "do {\n    try f()\n} catch {\n    // why\n}\nlet a = b! // checked\n"
        self.assertEqual(comments(src), ["// why", "// checked"])

    def test_fix_drops_lines_and_trailing_space(self):
        src = "/// Doc.\nstruct S {\n\n    // a\n\n    let x = 1 // b\n}\n"
        self.assertEqual(tool.strip(src), "struct S {\n\n    let x = 1\n}\n")
        self.assertEqual(tool.strip(tool.strip(src)), tool.strip(src))

    def test_unterminated_string_is_an_error(self):
        with self.assertRaises(tool.LexError):
            tool.lex('let s = "abc\n')

    def test_self_test(self):
        with open(os.devnull, "w") as quiet:
            stdout, sys.stdout = sys.stdout, quiet
            try:
                self.assertEqual(tool.self_test(), 0)
            finally:
                sys.stdout = stdout


PROGRAM = '''enum Child {
    static let source = """
        // MARK: child
        import AppKit

        /// Doc.
        struct S {
            let a = "\\(1) // text" // gone
            let u = "https://example.com" /* gone */
            \\(inserted) // gone
            // swiftlint:disable:next force_cast
            let x = y as! Z
        }
        """
}
'''


class Embedded(unittest.TestCase):
    def comments(self, src):
        return [src[start:end] for start, end in tool.find_embedded(src)]

    def test_a_programs_comments_are_found(self):
        self.assertEqual(self.comments(PROGRAM), ["// MARK: child", "/// Doc.", "// gone", "/* gone */", "// gone"])

    def test_an_escaped_line_break_ends_a_comment(self):
        src = 'let s = """\n    import Foundation // a\\nprint(42) // b\n    let value:/* c */ Int = 1\n    """\n'
        self.assertEqual(self.comments(src), ["// a", "// b", "/* c */"])

    def test_an_escaped_quote_in_a_programs_string(self):
        for line in (r'let a = \"say \\\" // data\"', r'let a = \"\\\\\" + \"// data\"', 'let a = \\\n    \\"x // data\\"'):
            self.assertEqual(self.comments('let s = """\n    import Foundation\n    %s\n    """\n' % line), [], line)
        self.assertEqual(self.comments('let s = """\n    import Foundation\n    let a = \\"say \\\\\\" b\\" // c\n    """\n'), ["// c"])

    def test_a_raw_literal(self):
        src = 'let s = #"""\n    let a = "\\(b) // c" // \\#(d)\n    let r = "\\\\" // e\n    """#\n'
        self.assertEqual(self.comments(src), ["// \\#(d)", "// e"])

    def test_what_is_no_comment(self):
        for body in ("<https://fsf.org/>", "aws_session_token = IQoJb3\n    //////////wEXAMPLE", "case $1 in https://*) ;; esac",
                     "it isn't closed: /* a", 'let s = "a // b"', 'say \\"a // b\\"', "//cdn.example.com/image.png",
                     "a line\n    // another\n    /* and more */", "let us go // there"):
            self.assertEqual(self.comments('let s = """\n    %s\n    """\n' % body), [], body)


class CommandLine(unittest.TestCase):
    def run_in(self, repo, *args):
        return subprocess.run([sys.executable, "-B", SCRIPT, *args], cwd=repo, capture_output=True, text=True)

    def repo(self, files):
        folder = tempfile.mkdtemp()
        self.addCleanup(subprocess.run, ["rm", "-rf", folder])
        env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
        subprocess.run(["git", "init", "-q", folder], check=True, env=env)
        for name, text in files.items():
            path = os.path.join(folder, name)
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, "w") as f:
                f.write(text)
        subprocess.run(["git", "-C", folder, "add", "-A"], check=True, env=env)
        return folder

    def test_check_passes_on_directives_only(self):
        repo = self.repo({"Package.swift": "// swift-tools-version: 6.0\nimport PackageDescription\n",
                          "Sources/A.swift": 'let u = "http://x" // swiftlint:disable:this x\n'})
        result = self.run_in(repo, "--check")
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_check_fails_on_a_comment(self):
        repo = self.repo({"Sources/A.swift": "let a = 1\n// x\nlet b = 2\n"})
        result = self.run_in(repo, "--check")
        self.assertEqual(result.returncode, 1)
        self.assertIn("Sources/A.swift:2: // x", result.stdout)

    def test_a_program_in_a_literal_counts_in_tests_only(self):
        repo = self.repo({"Sources/A.swift": PROGRAM, "Tests/T/Child.swift": PROGRAM,
                          sorted(tool.EMBEDDED_DATA)[0]: PROGRAM})
        result = self.run_in(repo, "--check")
        self.assertEqual(result.returncode, 1)
        self.assertEqual([line.split(" ")[0] for line in result.stdout.splitlines()],
                         ["Tests/T/Child.swift:%d:" % line for line in (3, 6, 8, 9, 10)])

    def test_fix_never_changes_what_a_literal_holds(self):
        data = 'let a = """\n    import Foundation\n    // setup\\nprint(42)\n    """\nlet b = """\n    class notes\n    //cdn.example.org/image\n    """\n'
        repo = self.repo({"Tests/T/Child.swift": PROGRAM, "Tests/T/Data.swift": data + "// gone\n"})
        self.assertEqual(self.run_in(repo, "--fix").returncode, 0)
        for name, text in (("Child", PROGRAM), ("Data", data)):
            with open(os.path.join(repo, "Tests/T/%s.swift" % name)) as f:
                self.assertEqual(f.read(), text)

    def test_check_ignores_untracked_files(self):
        repo = self.repo({"Sources/A.swift": "let a = 1\n"})
        with open(os.path.join(repo, "Sources/B.swift"), "w") as f:
            f.write("// untracked\n")
        self.assertEqual(self.run_in(repo, "--check").returncode, 0)

    def test_fix_then_check(self):
        repo = self.repo({"Sources/A.swift": "/// Doc.\nlet a = 1 // one\n"})
        self.assertEqual(self.run_in(repo, "--fix").returncode, 0)
        with open(os.path.join(repo, "Sources/A.swift")) as f:
            self.assertEqual(f.read(), "let a = 1\n")
        self.assertEqual(self.run_in(repo, "--check").returncode, 0)


if __name__ == "__main__":
    unittest.main(verbosity=1)
