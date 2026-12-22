#!/usr/bin/env python3
"""Three habits that make Swift hard to read, in the shipped code (Sources/), against today's debt: a file may not get
more of one than Scripts/style-debt.txt says, so new code does without and old code is fixed as it is touched.

  Scripts/check-style.py                 the check, exit 1 on a new one (part of `make lint`), or when a file has fewer
                                         than listed: the list is lowered in the same change, or they could come back
  Scripts/check-style.py --base COMMIT   and the list has no more of any habit than COMMIT's (CI: the PR's base)
  Scripts/check-style.py --update        lower the list to today's (part of `make lint-baseline`); it takes moved code
                                         too, and refuses when there is more of a habit in all
  Scripts/check-style.py --all           every one, the listed ones too

The habits:
  line_over_140          a line over 140 characters. Not one inside a multi-line string, nor one with a string of 100
                         characters or more in it: `tr` needs its texts whole, so such a line can't always be broken.
  chained_ternary        a `? :` directly in a branch of another: use `switch`, `if` or a function. Each one past the
                         chain's first counts. (One inside a call's arguments isn't directly in the branch.)
  four_values_assigned   `(a, b, c, d) = (…)`, with `let` or `var` too: four or more variables set in one line: one
                         line each, or a type. (Not a tuple that a function returned: that is SwiftLint's large_tuple.)

It is a script of its own, not SwiftLint rules: the size of SwiftLint's baseline can only go down (the core's
Scripts/check-ratchet.sh), so a new rule there would have to be met everywhere at once. The code is read with
check-no-comments.py's lexer, so what is in a string is never taken for code."""
import collections
import importlib.util
import os
import re
import subprocess
import sys

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import debt_list  # noqa: E402

spec = importlib.util.spec_from_file_location("check_no_comments", os.path.join(HERE, "check-no-comments.py"))
swift = importlib.util.module_from_spec(spec)
spec.loader.exec_module(swift)

LIST = "Scripts/style-debt.txt"
KEY = "habits"
ABOUT = ["The hard-to-read habits in Sources/ today, per file (Scripts/check-style.py says which they are). It only gets",
         "shorter: `make lint-baseline` lowers it after a fix. COUNT<tab>PATH<tab>HABIT"]
LINE_LIMIT, LONG_STRING, VALUES = 140, 100, 4
HABITS = {
    "line_over_140": "a line over 140 characters: break it",
    "chained_ternary": "a `? :` in a branch of another: use switch, if or a function",
    "four_values_assigned": "four or more variables set in one line: one line each, or a type",
}
OPENERS, CLOSERS = "([{", ")]}"
CONTINUES_AFTER = set("([{,?:=+-*/%<>&|^~.")
CONTINUES_BEFORE = re.compile(r"[?:.=+*/%<>&|^]|-\s|as[?!\s]|is\s|in\s")


def code_only(src):
    """`src` with its comments blanked and its strings' text replaced by a letter (an interpolation's code and brackets
    stay), each character where it was, and which characters are string text."""
    comments, mask = swift.lex(src)
    text = ["s" if mask[i] == 1 and c != "\n" else c for i, c in enumerate(src)]
    for start, end, _ in comments:
        for i in range(start, end):
            if src[i] != "\n":
                text[i] = " "
    return "".join(text), mask


def long_lines(src, mask):
    start = 0
    for line in src.split("\n"):
        end = start + len(line)
        if len(line) > LINE_LIMIT:
            strings = [len(run) for run in "".join("s" if m == 1 else " " for m in mask[start:end]).split()]
            in_multiline = mask[start] and start > 0 and mask[start - 1]
            if not in_multiline and max(strings, default=0) < LONG_STRING:
                yield start + LINE_LIMIT
        start = end + 1


def ends_statement(code, i):
    """Whether the line break at `i` ends a statement: neither side of it says that the expression goes on."""
    before, after = code[:i].rstrip()[-1:], code[i:i + 2000].lstrip()
    return not (before in CONTINUES_AFTER or CONTINUES_BEFORE.match(after))


def chained_ternaries(code):
    """Each ternary `?` met while another's branch is still open. A bracket opens a level of its own; parentheses that
    are only around a branch (`a ? (b ? c : d) : e`) stay in it."""
    levels, last = [False], ""
    for i, c in enumerate(code):
        if c in OPENERS:
            levels.append(levels[-1] and c == "(" and last in "?:")
        elif c in CLOSERS:
            if len(levels) > 1:
                levels.pop()
        elif c in ",;" or (c == "\n" and levels[-1] and ends_statement(code, i)):
            levels[-1] = False
        elif c == "?" and code[i - 1:i].isspace() and code[i + 1:i + 2].isspace():
            if levels[-1]:
                yield i
            levels[-1] = True
        if not c.isspace():
            last = c


def closing(code, i):
    depth = 0
    for k in range(i, len(code)):
        depth += (code[k] in OPENERS) - (code[k] in CLOSERS)
        if depth == 0:
            return k
    return None


def values_in(code, start, end):
    depth = values = 0
    for c in code[start + 1:end]:
        depth += (c in OPENERS) - (c in CLOSERS)
        values += c == "," and depth == 0
    return values + 1


def wide_assignments(code):
    for m in re.finditer(r"(?:^|[;{]|\bin\b)[ \t]*(?:(?:let|var)[ \t]+)?(\()", code, re.MULTILINE):
        end = closing(code, m.start(1))
        if end and re.match(r"\s*=\s*\(", code[end + 1:end + 200]) and values_in(code, m.start(1), end) >= VALUES:
            yield m.start(1)


def habits_in(src):
    """[(line number, habit)] in the order of the lines."""
    code, mask = code_only(src)
    found = [(i, "line_over_140") for i in long_lines(src, mask)]
    found += [(i, "chained_ternary") for i in chained_ternaries(code)]
    found += [(i, "four_values_assigned") for i in wide_assignments(code)]
    return sorted((src.count("\n", 0, i) + 1, habit) for i, habit in found)


def scan(folder="Sources"):
    """{(path, habit): [line numbers]} for the Swift files git tracks or would, and those that couldn't be read."""
    out = subprocess.run(["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard", "--", folder],
                         check=True, capture_output=True).stdout.decode("utf-8")
    found, unread = collections.defaultdict(list), []
    for path in sorted(p for p in set(out.split("\0")) if p.endswith(".swift") and os.path.isfile(p)):
        with open(path, encoding="utf-8") as f:
            src = f.read()
        try:
            for line, habit in habits_in(src):
                found[(path, habit)].append(line)
        except swift.LexError as e:
            unread.append("%s: %s" % (path, e))
    return found, unread


def say(text):
    print("check-style: " + text, file=sys.stderr)


def update(counts):
    listed = debt_list.read(LIST, KEY)
    known = listed.made_with.split(", ")
    up = {h: (n, debt_list.totals(listed.counts)[h]) for h, n in debt_list.totals(counts).items() if h in known}
    up = {h: v for h, v in up.items() if v[0] > v[1]}
    if up:
        for habit, (now, was) in sorted(up.items()):
            say("%s: %d in all, %d listed. Fix the new ones first: --update only lowers." % (habit, now, was))
        return 1
    debt_list.write(LIST, ABOUT, KEY, debt_list.Debt(", ".join(HABITS), counts))
    print("check-style: %s updated: %d" % (LIST, sum(counts.values())))
    return 0


def against_base(base):
    """The list against the base's, habit by habit: one the base didn't know yet may be listed as it is."""
    was = debt_list.at_commit(base, LIST, KEY)
    if was is None:
        return 0
    now, before = debt_list.totals(debt_list.read(LIST, KEY).counts), debt_list.totals(was.counts)
    up = [h for h in sorted(now) if h in was.made_with.split(", ") and now[h] > before[h]]
    for habit in up:
        say("%s lists more %s than %s: %d, was %d. Fix them instead." % (LIST, habit, base, now[habit], before[habit]))
    return 1 if up else 0


def check(found, counts):
    listed = debt_list.read(LIST, KEY).counts
    new = debt_list.more(counts, listed)
    for (path, habit), (now, was) in new.items():
        say("%s: %d %s, %d listed: %s" % (path, now, habit, was, HABITS[habit]))
        print("\n".join("  %s:%d" % (path, line) for line in found[(path, habit)]), file=sys.stderr)
    if new:
        say("fix the new ones. Only moved the code to another file? make lint-baseline")
        return 1
    if debt_list.more(listed, counts):
        say("there are fewer now; keep it so with make lint-baseline, and commit %s" % LIST)
        return 1
    print("check-style: nothing new (%d listed)" % sum(listed.values()))
    return 0


def main(argv):
    if argv not in ([], ["--update"], ["--all"]) and not (len(argv) == 2 and argv[0] == "--base"):
        print(__doc__, file=sys.stderr)
        return 2
    found, unread = scan()
    for problem in unread:
        say("not read: " + problem)
    if unread:
        return 1
    counts = collections.Counter({k: len(lines) for k, lines in found.items()})
    if argv == ["--all"]:
        for (path, habit), lines in sorted(found.items()):
            print("\n".join("%s:%d: %s" % (path, line, habit) for line in lines))
        return 0
    if argv == ["--update"]:
        return update(counts)
    status = check(found, counts)
    return (against_base(argv[1]) or status) if argv else status


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
