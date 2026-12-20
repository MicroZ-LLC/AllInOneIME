#!/usr/bin/env python3
"""Strip comments from Swift source files.

Usage (from a repository's root):
  check-no-comments.py --check [PATH...]   report each comment as file:line (exit 1 if any)
  check-no-comments.py --fix [PATH...]     remove them (also the default without --check)
  check-no-comments.py --self-test         the lexer's own tests
With no PATH: every *.swift that git tracks. --lint-baseline FILE: SwiftLint's baseline (default
.swiftlint.baseline.json, if present).

A small Swift lexer (not regular expressions): string literals ("...", multi-line \"\"\"...\"\"\", raw #"..."#
with any number of #, escapes, nested \\( ) interpolation that can hold strings and comments), regex literals
(#/.../# and, conservatively, bare /.../), nested /* */ block comments, // line comments, a #! first line.

Removed: // and /// line comments, /* */ and /** */ block comments.
Kept (tool directives, read by machines):
- the `// swift-tools-version` first line of a Package.swift (SwiftPM);
- `// swiftlint:` directives (SwiftLint);
- a comment that is all an empty statement block holds (`} catch { // why }`): SwiftLint's no_empty_block counts
  it as the block's content;
- a comment on a line that SwiftLint's baseline (.swiftlint.baseline.json) lists: the baseline matches a violation
  by its line's text, comment included.

Lines left holding only whitespace by a removal are dropped, trailing whitespace left by a removal is trimmed,
runs of blank lines that a removal created are collapsed into one (none at the start or the end of a file).
Nothing else changes. A file whose lexing does not end in plain code (an unterminated literal or comment) is left
untouched and reported. Deterministic, and idempotent: a second run changes nothing.
"""
import bisect
import json
import os
import re
import subprocess
import sys

KEEP_LINE_PATTERNS = [
    # SwiftLint reads these (`// swiftlint:disable[:next|:this|:previous] rule`, `// swiftlint:enable ...`).
    re.compile(r"^//\s*swiftlint:"),
]
# SwiftPM reads the first line of a Package.swift.
TOOLS_VERSION = re.compile(r"^//\s*swift-tools-version\s*:", re.IGNORECASE)

SKIP_DIRS = {".build", ".git", ".swiftpm", "build", "ThirdParty", "Vendor", "vendor", "Carthage", "Pods"}

PREFIX_CHARS = set("([{,;:=!&|^~?+-*%<>")
PREFIX_KEYWORDS = {"return", "case", "in", "try", "await", "throw", "where", "if", "guard", "while", "else", "yield"}


class LexError(Exception):
    pass


def _ident_before(src, i):
    j = i
    while j > 0 and (src[j - 1].isalnum() or src[j - 1] == "_"):
        j -= 1
    return src[j:i]


def _bare_regex_end(src, i, prev_sig_end):
    """If the / at src[i] starts a bare regex literal, return the index just after its closing /; else None.

    Conservative: a regex only in prefix position (after an opening bracket, a comma, an operator character, a
    keyword such as return, or at the start of a line), not followed by whitespace, closed by an unescaped / on
    the same line that is not preceded by whitespace."""
    n = len(src)
    if i + 1 >= n or src[i + 1] in " \t\n\r/*=":
        return None
    # previous significant character
    j = prev_sig_end
    if j > 0:
        c = src[j - 1]
        if c.isalnum() or c == "_":
            if _ident_before(src, j) not in PREFIX_KEYWORDS:
                return None
        elif c not in PREFIX_CHARS:
            return None
        # directly attached to an operator character: an operator such as `*/` or `+/`, not a regex
        if c in PREFIX_CHARS - set("([{,;:") and j == i:
            return None
    k = i + 1
    in_class = 0
    while k < n and src[k] != "\n":
        c = src[k]
        if c == "\\":
            k += 2
            continue
        if c == "[":
            in_class += 1
        elif c == "]" and in_class:
            in_class -= 1
        elif c == "/" and not in_class:
            if src[k - 1] in " \t":
                return None
            return k + 1
        k += 1
    return None


def lex(src):
    """Return a list of (start, end, kind) comment spans and a per-character string-content mask.

    kind is 'line' or 'block'. Raises LexError when the file does not end in plain code."""
    n = len(src)
    comments = []
    in_string = bytearray(n)  # 1 where the character is part of a string or regex literal
    # stack of frames: ('code', paren_depth) or ('string', hashes, multiline)
    stack = [["code", 0]]
    i = 0
    prev_sig_end = 0  # index just after the last non-whitespace code character
    if src.startswith("#!"):
        nl = src.find("\n")
        i = n if nl < 0 else nl
        for k in range(i):
            in_string[k] = 1
    while i < n:
        frame = stack[-1]
        c = src[i]
        if frame[0] == "code":
            if c == "/" and src.startswith("//", i):
                j = src.find("\n", i)
                j = n if j < 0 else j
                comments.append((i, j, "line"))
                i = j
                continue
            if c == "/" and src.startswith("/*", i):
                depth = 0
                j = i
                while j < n:
                    if src.startswith("/*", j):
                        depth += 1
                        j += 2
                    elif src.startswith("*/", j):
                        depth -= 1
                        j += 2
                        if depth == 0:
                            break
                    else:
                        j += 1
                if depth != 0:
                    raise LexError("unterminated block comment at offset %d" % i)
                comments.append((i, j, "block"))
                i = j
                continue
            if c == "#" or c == '"':
                h = 0
                j = i
                while j < n and src[j] == "#":
                    h += 1
                    j += 1
                if j < n and src[j] == '"':
                    # a multi-line string's """ ends its line; #""""# is a one-line raw string holding ""
                    multiline = src.startswith('"""', j) and re.match(r'[ \t]*(\r?\n|$)', src[j + 3:j + 200]) is not None
                    start = i
                    i = j + (3 if multiline else 1)
                    for k in range(start, i):
                        in_string[k] = 1
                    stack.append(["string", h, multiline])
                    continue
                if h > 0 and j < n and src[j] == "/":
                    # extended regex literal #/.../#
                    close = "/" + "#" * h
                    end = src.find(close, j + 1)
                    if end < 0:
                        raise LexError("unterminated regex literal at offset %d" % i)
                    end += len(close)
                    for k in range(i, end):
                        in_string[k] = 1
                    i = end
                    prev_sig_end = i
                    continue
                if h > 0:
                    i = j
                    prev_sig_end = i
                    continue
            if c == "/":
                end = _bare_regex_end(src, i, prev_sig_end)
                if end is not None:
                    for k in range(i, end):
                        in_string[k] = 1
                    i = end
                    prev_sig_end = i
                    continue
            if c == "(":
                frame[1] += 1
            elif c == ")":
                if len(stack) > 1 and frame[1] == 0:
                    # end of an interpolation
                    stack.pop()
                    in_string[i] = 1
                    i += 1
                    continue
                frame[1] -= 1
            if not c.isspace():
                prev_sig_end = i + 1
            i += 1
            continue
        # string frame
        _, h, multiline = frame
        hashes = "#" * h
        in_string[i] = 1
        if c == "\\" and src.startswith(hashes, i + 1):
            j = i + 1 + h
            for k in range(i, min(j + 1, n)):
                in_string[k] = 1
            if j < n and src[j] == "(":
                stack.append(["code", 0])
                i = j + 1
                continue
            i = j + 1
            continue
        if c == '"':
            close = ('"""' if multiline else '"') + hashes
            if src.startswith(close, i):
                for k in range(i, i + len(close)):
                    in_string[k] = 1
                i += len(close)
                stack.pop()
                prev_sig_end = i
                continue
        if c == "\n" and not multiline:
            raise LexError("newline in a single-line string at offset %d" % i)
        i += 1
    if len(stack) != 1:
        raise LexError("unterminated string literal or interpolation")
    return comments, in_string


def _line_starts(src):
    starts = [0]
    for m in re.finditer("\n", src):
        starts.append(m.end())
    return starts


def _kept(src, start, end, kind):
    """The reason a comment is kept, or None."""
    text = src[start:end]
    if kind == "line":
        for p in KEEP_LINE_PATTERNS:
            if p.match(text):
                return "swiftlint directive"
        if start == 0 and TOOLS_VERSION.match(text):
            return "swift-tools-version"
    return None


def _empty_statement_blocks(src, comments, mask):
    """Comments that are all a statement block holds (`catch { // why }`): SwiftLint's no_empty_block counts a
    comment as the block's content, so without it the block is a new violation. Function, initializer and closure
    bodies are not checked by the repositories' .swiftlint.yml (disabled_block_types), so not kept."""
    in_comment = bytearray(len(src))
    for s, e, _ in comments:
        in_comment[s:e] = b"\x01" * (e - s)
    keep = set()
    opens = []
    for i, ch in enumerate(src):
        if mask[i] or in_comment[i]:
            continue
        if ch == "{":
            opens.append(i)
        elif ch == "}" and opens:
            o = opens.pop()
            inner = range(o + 1, i)
            if not any(in_comment[k] for k in inner):
                continue
            if not all(in_comment[k] or src[k].isspace() for k in inner):
                continue
            head = src[src.rfind("\n", 0, o) + 1:o].strip()
            if STATEMENT_BLOCK_HEAD.search(head) or STATEMENT_BLOCK_START.match(head):
                keep.update(c for c in comments if o < c[0] < i)
    return keep


STATEMENT_BLOCK_HEAD = re.compile(r"(^|[\s}])(catch|else|do|repeat|defer)\b[^{}]*$")
STATEMENT_BLOCK_START = re.compile(r"^(\}\s*)?(else\s+)?(if|guard|for|while|switch)\b")


def find_comments(src, baselined_lines=frozenset()):
    """The comments to remove (start, end, kind), those kept (start, end, kind, reason), and the string mask.

    baselined_lines: the text (stripped) of this file's lines that SwiftLint's baseline lists: a baselined violation
    is matched by its line's text, so a comment on such a line stays (else the violation is new again)."""
    comments, mask = lex(src)
    statement_blocks = _empty_statement_blocks(src, comments, mask)
    removed, kept = [], []
    for c in comments:
        reason = _kept(src, *c)
        if reason is None and c in statement_blocks:
            reason = "only content of an empty statement block (no_empty_block)"
        if reason is None and baselined_lines and "\n" not in src[c[0]:c[1]]:
            line_start = src.rfind("\n", 0, c[0]) + 1
            line_end = src.find("\n", c[1])
            line = src[line_start:len(src) if line_end < 0 else line_end].strip()
            if line in baselined_lines and src[line_start:c[0]].strip():
                reason = "on a line SwiftLint's baseline lists by its text"
        if reason is None:
            removed.append(c)
        else:
            kept.append(c + (reason,))
    return removed, kept, mask


def strip(src, baselined_lines=frozenset()):
    removed, _, mask = find_comments(src, baselined_lines)
    if not removed:
        return src
    n = len(src)
    drop = bytearray(n)
    for start, end, kind in removed:
        a, b = start, end
        if kind == "block" and "\n" not in src[start:end]:
            # one-line block comment in the middle of code: remove one adjoining run of spaces too
            left = src[a - 1] if a > 0 else "\n"
            right = src[b] if b < n else "\n"
            if left in " \t" and right in " \t":
                while b < n and src[b] in " \t":
                    b += 1
            elif left in "([" and right in " \t":
                while b < n and src[b] in " \t":
                    b += 1
            elif left in " \t" and right in ")],;":
                while a > 0 and src[a - 1] in " \t" and not mask[a - 1]:
                    a -= 1
        for k in range(a, b):
            if src[k] != "\n":  # line structure stays; empty lines are dropped below
                drop[k] = 1
    lines = src.split("\n")
    out = []  # (text, status): status 'same', 'changed', 'dropped'
    pos = 0
    for line in lines:
        end = pos + len(line)
        if any(drop[pos:end]):
            kept_idx = [k for k in range(pos, end) if not drop[k]]
            text = "".join(src[k] for k in kept_idx)
            if text.strip() == "" and not any(mask[k] for k in kept_idx):
                out.append((None, "dropped"))
            else:
                # trim trailing whitespace that is code, not string content, left by a removal at the end
                while kept_idx and src[kept_idx[-1]] in " \t" and not mask[kept_idx[-1]] \
                        and any(drop[kept_idx[-1]:end]):
                    kept_idx.pop()
                text = "".join(src[k] for k in kept_idx)
                out.append((text, "changed"))
        else:
            out.append((line, "same"))
        pos = end + 1
    # A trailing newline makes a last empty element: keep it apart.
    trailing_newline = src.endswith("\n")
    if trailing_newline:
        out.pop()
    result = []
    i = 0
    m = len(out)
    while i < m:
        text, status = out[i]
        if status == "dropped" or (status == "same" and text.strip() == "" and _run_has_drop(out, i)):
            j = i
            blanks = 0
            has_drop = False
            while j < m and (out[j][1] == "dropped" or (out[j][1] == "same" and out[j][0].strip() == "")):
                if out[j][1] == "dropped":
                    has_drop = True
                else:
                    blanks += 1
                j += 1
            at_start = not result
            at_end = j == m
            if not has_drop:
                result.extend(out[k][0] for k in range(i, j))
            elif blanks and not at_start and not at_end:
                result.append("")
            i = j
            continue
        result.append(text)
        i += 1
    text = "\n".join(result)
    if trailing_newline and result:
        text += "\n"
    return text


def _run_has_drop(out, i):
    j = i
    while j < len(out) and (out[j][1] == "dropped" or (out[j][1] == "same" and out[j][0].strip() == "")):
        if out[j][1] == "dropped":
            return True
        j += 1
    return False


def tracked_swift_files():
    out = subprocess.run(["git", "ls-files", "-z", "--", "*.swift"], check=True, capture_output=True).stdout
    return sorted(p for p in out.decode("utf-8").split("\0") if p)


def swift_files(paths):
    for p in paths:
        if os.path.isfile(p):
            if p.endswith(".swift"):
                yield p
            continue
        for root, dirs, files in os.walk(p):
            dirs[:] = sorted(d for d in dirs if d not in SKIP_DIRS)
            for f in sorted(files):
                if f.endswith(".swift"):
                    yield os.path.join(root, f)


def load_baseline(path):
    """SwiftLint's baseline: {file path relative to the baseline's folder: {line text, stripped}}."""
    lines = {}
    if not path or not os.path.isfile(path):
        return lines, None
    with open(path, encoding="utf-8") as f:
        for entry in json.load(f):
            name = entry["violation"]["location"]["file"]
            lines.setdefault(os.path.normpath(name), set()).add(entry["text"].strip())
    return lines, os.path.dirname(os.path.abspath(path))


def main(argv):
    if argv[:1] == ["--self-test"]:
        return self_test()
    args = list(argv)
    baseline_path = ".swiftlint.baseline.json"
    if "--lint-baseline" in args:
        k = args.index("--lint-baseline")
        baseline_path = args[k + 1]
        del args[k:k + 2]
    check = "--check" in args
    listing = "--list" in args
    unknown = [a for a in args if a.startswith("--") and a not in ("--check", "--fix", "--list")]
    if unknown or ("--check" in args and "--fix" in args):
        print(__doc__, file=sys.stderr)
        return 2
    paths = [a for a in args if not a.startswith("--")]
    files = list(swift_files(paths)) if paths else tracked_swift_files()
    baseline, baseline_dir = load_baseline(baseline_path)
    total_files = changed = remaining = lines_removed = 0
    errors = []
    kept_count = {}
    for path in files:
        total_files += 1
        with open(path, encoding="utf-8", newline="") as f:
            src = f.read()
        rel = os.path.normpath(os.path.relpath(os.path.abspath(path), baseline_dir)) if baseline_dir else path
        baselined = frozenset(baseline.get(rel, ()))
        try:
            removed, kept, _ = find_comments(src, baselined)
        except LexError as e:
            errors.append("%s: %s" % (path, e))
            continue
        for kept_comment in kept:
            kept_count[kept_comment[3]] = kept_count.get(kept_comment[3], 0) + 1
        if check:
            remaining += len(removed)
            if removed:
                starts = _line_starts(src)
                for s, e, _ in removed:
                    line = bisect.bisect_right(starts, s)
                    print("%s:%d: %s" % (path, line, src[s:e].split("\n")[0][:80]))
            continue
        new = strip(src, baselined)
        if new != src:
            changed += 1
            lines_removed += src.count("\n") - new.count("\n")
            with open(path, "w", encoding="utf-8", newline="") as f:
                f.write(new)
            if listing:
                print(path)
    for e in errors:
        print("not lexed, left as is: " + e, file=sys.stderr)
    kept_text = "; ".join("%s: %d" % kv for kv in sorted(kept_count.items()))
    if check:
        print("check-no-comments: %d Swift files, %d comments%s, kept: %s, not lexed: %d" % (
            total_files, remaining, " (remove them: code is the source of truth)" if remaining else "",
            kept_text or "none", len(errors)), file=sys.stderr if remaining or errors else sys.stdout)
        return 1 if remaining or errors else 0
    print("files %d, changed %d, lines removed %d, kept: %s, not lexed: %d" % (
        total_files, changed, lines_removed, kept_text or "none", len(errors)))
    return 1 if errors else 0


# ---------------------------------------------------------------------------------------------------------------
# Self-test: tricky snippets in, expected text out.

CASES = [
    ("line comment alone and at end of line",
     "let a = 1 // one\n// alone\nlet b = 2\n",
     "let a = 1\nlet b = 2\n"),
    ("doc comments and block comments",
     "/// Doc.\n/** Block\n doc */\nstruct S {\n    /* inline */ let x = 1\n}\n",
     "struct S {\n    let x = 1\n}\n"),
    ("nested block comment",
     "a /* x /* y */ z */ b\n",
     "a b\n"),
    ("comment markers inside strings and URLs",
     'let u = "https://example.com/*x*/" // c\nlet s = "a // b"\n',
     'let u = "https://example.com/*x*/"\nlet s = "a // b"\n'),
    ("escaped quote and backslash",
     'let s = "a\\"// no" // yes\nlet t = "\\\\" // yes\n',
     'let s = "a\\"// no"\nlet t = "\\\\"\n'),
    ("nested interpolation with strings and a block comment",
     'let s = "x\\(f("y // z", g(")")) /* c */)// w" // c\n',
     'let s = "x\\(f("y // z", g(")")))// w"\n'),
    ("multi-line string keeps its comment-like lines",
     'let s = """\n    // not a comment\n    /* nor this */\n    \\(a /* gone */)\n    """ // gone\n',
     'let s = """\n    // not a comment\n    /* nor this */\n    \\(a)\n    """\n'),
    ("raw strings with hashes",
     'let r = #"a"b\\"// c"# // x\nlet q = ##"x"#y // z"## // w\nlet i = #"\\#(v) /* k */"#\n',
     'let r = #"a"b\\"// c"#\nlet q = ##"x"#y // z"##\nlet i = #"\\#(v) /* k */"#\n'),
    ("raw multi-line string",
     'let s = #"""\n  """ // inside\n  "# //\n  """# // gone\n',
     'let s = #"""\n  """ // inside\n  "# //\n  """#\n'),
    ("regex literals",
     'let r = #/a"b//c/#  // x\nlet b = try /[/"]+\\//.wholeMatch(in: s) // y\nlet d = a / b / c // z\n',
     'let r = #/a"b//c/#\nlet b = try /[/"]+\\//.wholeMatch(in: s)\nlet d = a / b / c\n'),
    ("directives kept",
     "// swift-tools-version: 6.0\n// header\nimport P\n// swiftlint:disable:next force_cast\nlet x = y as! Z // swiftlint:disable:this force_cast\n",
     "// swift-tools-version: 6.0\nimport P\n// swiftlint:disable:next force_cast\nlet x = y as! Z // swiftlint:disable:this force_cast\n"),
    ("blank lines: created runs collapse, existing ones stay, none at start or end",
     "// header\n\nimport A\n\n\nlet a = 1\n\n// c\n\nlet b = 2\n// c\nlet c = 3\n\n// end\n",
     "import A\n\n\nlet a = 1\n\nlet b = 2\nlet c = 3\n"),
    ("block comment spanning lines after code",
     "let a = 1 /* x\n y */\nlet b = 2\n",
     "let a = 1\nlet b = 2\n"),
    ("inline block comment before a closing bracket",
     "f(a, b /* why */)\nf(/* label */ x)\n",
     "f(a, b)\nf(x)\n"),
    ("shebang kept",
     "#!/usr/bin/swift\n// c\nprint(1)\n",
     "#!/usr/bin/swift\nprint(1)\n"),
    ("division and operators are not regexes",
     "let x = a/b // c\nlet y = (a) / 2 /* d */\nx /= 2 // e\n",
     "let x = a/b\nlet y = (a) / 2\nx /= 2\n"),
    ("raw string holding quotes is one line",
     'let a = [#""x""#, #""""#] // c\nlet b = 1 // d\n',
     'let a = [#""x""#, #""""#]\nlet b = 1\n'),
    ("no trailing newline",
     "let a = 1 // c",
     "let a = 1"),
    ("a comment that is all an empty statement block holds stays; one in a closure goes",
     "do {\n    try f()\n} catch {\n    // why it is empty\n}\nlet g = { /* nothing */ }\n",
     "do {\n    try f()\n} catch {\n    // why it is empty\n}\nlet g = { }\n"),
    ("a comment on a line SwiftLint's baseline lists by its text stays",
     "let a = b! // checked\nlet c = d! // checked too\n",
     "let a = b! // checked\nlet c = d!\n",
     frozenset({"let a = b! // checked"})),
]


def self_test():
    failures = 0
    for case in CASES:
        name, src, want = case[:3]
        baselined = case[3] if len(case) > 3 else frozenset()
        got = strip(src, baselined)
        again = strip(got, baselined)
        if got != want:
            failures += 1
            print("FAIL %s\n  want %r\n  got  %r" % (name, want, got))
        elif again != got:
            failures += 1
            print("FAIL (not idempotent) %s\n  %r" % (name, again))
        else:
            print("ok   %s" % name)
    try:
        lex('let s = "abc\n')
        failures += 1
        print("FAIL unterminated string not detected")
    except LexError:
        print("ok   unterminated string detected")
    removed, _, _ = find_comments("let url = \"https://a.b/c\" // c\n")
    if len(removed) != 1:
        failures += 1
        print("FAIL detector: one comment expected, found %d" % len(removed))
    else:
        print("ok   detector finds the comment after a URL string")
    print("%d cases, %d failures" % (len(CASES) + 2, failures))
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
