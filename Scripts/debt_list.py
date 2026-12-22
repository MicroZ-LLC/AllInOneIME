"""A list of today's debt that only gets shorter, shared by check-style.py and check-warnings.py: how many times each
problem is in each file, one "COUNT<tab>PATH<tab>PROBLEM" a line, under comment lines (`#`) and one `# KEY: VALUE` line of
what it was made with. Line numbers aren't in it: code above a problem may move it."""
import collections
import os
import subprocess

Debt = collections.namedtuple("Debt", "made_with counts")


def parse(text, key):
    made_with, counts = "", collections.Counter()
    for line in text.splitlines():
        if line.startswith("# %s: " % key):
            made_with = line.split(": ", 1)[1].strip()
        if line.startswith("#") or not line.strip():
            continue
        count, path, problem = line.split("\t", 2)
        counts[(path, problem)] += int(count)
    return Debt(made_with, counts)


def read(path, key):
    if not os.path.exists(path):
        return Debt("", collections.Counter())
    with open(path, encoding="utf-8") as f:
        return parse(f.read(), key)


def write(path, about, key, debt):
    rows = ["%d\t%s\t%s" % (n, file, problem) for (file, problem), n in sorted(debt.counts.items()) if n > 0]
    head = ["# " + line for line in about] + ["# %s: %s" % (key, debt.made_with)]
    with open(path, "w", encoding="utf-8") as f:
        f.write("\n".join(head + rows) + "\n")


def at_commit(commit, path, key):
    """The list as `commit` has it, or None where it has none. A commit that isn't there is an error."""
    subprocess.run(["git", "rev-parse", "--verify", "--quiet", commit + "^{commit}"], check=True, stdout=subprocess.DEVNULL)
    shown = subprocess.run(["git", "show", "%s:./%s" % (commit, path)], capture_output=True, text=True, encoding="utf-8")
    return parse(shown.stdout, key) if shown.returncode == 0 else None


def more(new, old):
    """What `new` has more of than `old`, per file: {(path, problem): (new count, old count)}."""
    return {k: (n, old[k]) for k, n in sorted(new.items()) if n > old[k]}


def totals(counts):
    """Per problem, whatever the file: code moved to another file takes its debt with it."""
    total = collections.Counter()
    for (_, problem), n in counts.items():
        total[problem] += n
    return total
