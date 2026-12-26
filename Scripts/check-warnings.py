#!/usr/bin/env python3
"""Builds everything that ships and holds its compiler warnings (those in Sources/) to today's: one that isn't in
Scripts/compiler-warnings.txt fails, so new code compiles clean and old warnings go as the code is touched.

  Scripts/check-warnings.py -- COMMAND…            run COMMAND (`swift build`, every target but the tests: part of
                                                  `make test-mac`), then the check. Exits with COMMAND's status when it
                                                   fails, with 3 on a new warning, or when some are gone:
                                                   the list is lowered in the same change
  Scripts/check-warnings.py --update -- COMMAND…   lower the list to today's (`make warnings-baseline`). It takes a renamed
                                                   file too, and refuses when there are more of any in all
  Scripts/check-warnings.py --base COMMIT          no build: no file has more of a warning in the list than in COMMIT's,
                                                   where a renamed file (git diff -M) keeps its own. Code moved to
                                                   another file leaves its warnings behind: they are fixed (CI: the
                                                   PR's base; part of `make lint`)

An incremental build tells a file's warnings only when it compiles it: CI keeps .build between runs, and a run that
compiled nothing told none (2026-12-21), so a second run would have let a new warning through. The Swift files in
Sources/ are therefore touched first: they compile again, the packages' code doesn't.

A warning is its file and text, without its line. Another compiler tells other warnings, so the list names the one that
made it (`swift --version`): elsewhere one that is gone fails only with that compiler, in CI
always. The list grows with no compiler: the warnings a new Xcode adds are fixed in the change that moves to it."""
import collections
import os
import re
import subprocess
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import debt_list  # noqa: E402

LIST = "Scripts/compiler-warnings.txt"
KEY = "compiler"
ABOUT = ["The compiler's warnings in Sources/ today, per file (Scripts/check-warnings.py). It only gets shorter:",
         "`make warnings-baseline`, on the Mac mini's Xcode, lowers it after a fix. COUNT<tab>PATH<tab>WARNING"]
CHANGED = 3
TERMINAL_CODES = re.compile(r"\x1b\]8;;.*?(?:\x1b\\|\x07)|\x1b\[[0-9;]*m")
WARNING = re.compile(r"^(/.+?\.swift):(\d+):(\d+): warning: (.*?)(?: \[#\w+\])?$")


def warning_in(line, sources):
    """(path from the root, line, column, text) of the warning a line of the build's output tells, if in `sources`."""
    m = WARNING.match(TERMINAL_CODES.sub("", line).strip())
    if not m or not m[1].startswith(sources + os.sep):
        return None
    return os.path.relpath(m[1], os.path.dirname(sources)), int(m[2]), int(m[3]), m[4]


def build(command, sources):
    """`command`'s status and its warnings, each once (a file compiled for two targets tells its own twice). What it
    prints is passed on as it comes."""
    warnings = set()
    with subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8",
                          errors="replace") as process:
        for line in process.stdout:
            sys.stdout.write(line)
            sys.stdout.flush()
            warning = warning_in(line, sources)
            if warning:
                warnings.add(warning)
    return process.returncode, warnings


def touch_sources(sources):
    for folder, _, files in os.walk(sources):
        for name in files:
            if name.endswith(".swift"):
                os.utime(os.path.join(folder, name))


def compiler():
    out = subprocess.run(["swift", "--version"], capture_output=True, text=True).stdout
    m = re.search(r"Swift version [^\n]*", out)
    return m[0].strip() if m else "unknown"


def say(text):
    print("check-warnings: " + text, file=sys.stderr)


def in_ci():
    return os.environ.get("GITHUB_ACTIONS") == "true"


def raised(now, before):
    """The warnings `now` has more of than `before` in all files together: {text: (new count, old count)}."""
    def by_text(debt):
        counts = collections.Counter()
        for (_, text), n in debt.counts.items():
            counts[text] += n
        return counts
    return debt_list.more(by_text(now), by_text(before))


def missing():
    say("no %s here: it stays, empty when there are no warnings (make warnings-baseline)" % LIST)
    return CHANGED


def against_base(base):
    if not os.path.exists(LIST):
        return missing()
    was = debt_list.at_commit(base, LIST, KEY)
    now = debt_list.read(LIST, KEY)
    renamed = debt_list.renamed_since(base)
    up = was and debt_list.more(now.counts, collections.Counter(
        {(renamed.get(path, path), text): n for (path, text), n in was.counts.items()}))
    if up:
        say("%s lists warnings that %s's lacks. Fix them instead." % (LIST, base))
        for (path, text), (n, m) in up.items():
            say("  %s: %s (%d, was %d)" % (path, text, n, m))
        return 1
    print("check-warnings: the list isn't longer (%d listed)" % sum(now.counts.values()))
    return 0


def update(now, listed):
    up = os.path.exists(LIST) and raised(now, listed)
    if up:
        say("new warnings. Fix them first: --update only lowers.")
        for text, (n, m) in up.items():
            say("  %s (%d, was %d)" % (text, n, m))
        return 1
    debt_list.write(LIST, ABOUT, KEY, now)
    print("check-warnings: %s updated: %d" % (LIST, sum(now.counts.values())))
    return 0


def check(warnings, now, listed):
    new = debt_list.more(now.counts, listed.counts)
    if now.made_with != listed.made_with:
        say("the list was made with %s; this is %s" % (listed.made_with or "no compiler", now.made_with))
    for path, line, column, text in sorted(warnings):
        if (path, text) not in new:
            continue
        say("new: %s:%d:%d: %s" % (path, line, column, text))
        if in_ci():
            print("::error file=%s,line=%d,col=%d::New compiler warning: %s" % (path, line, column, text))
    if new:
        say("fix the new warnings (where a file has the same one more than once, each is named). Only renamed the file? "
            "make warnings-baseline")
        return CHANGED
    gone = debt_list.more(listed.counts, now.counts)
    if gone and (now.made_with == listed.made_with or in_ci()):
        for (path, text), (was, n) in gone.items():
            say("listed %d times, told %d: %s: %s" % (was, n, path, text))
        say("lower %s to that in the same change (make warnings-baseline), or they could come back" % LIST)
        return CHANGED
    print("check-warnings: nothing new (%d listed)" % sum(listed.counts.values()))
    return 0


def main(argv):
    if len(argv) == 2 and argv[0] == "--base":
        return against_base(argv[1])
    updating = argv[:1] == ["--update"]
    rest = argv[1:] if updating else argv
    if rest[:1] != ["--"] or len(rest) < 2:
        print(__doc__, file=sys.stderr)
        return 2
    if not updating and not os.path.exists(LIST):
        return missing()
    sources = os.path.join(os.getcwd(), "Sources")
    touch_sources(sources)
    status, warnings = build(rest[1:], sources)
    if status != 0:
        return status
    counts = collections.Counter((path, text) for path, _, _, text in warnings)
    now, listed = debt_list.Debt(compiler(), counts), debt_list.read(LIST, KEY)
    return update(now, listed) if updating else check(warnings, now, listed)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
