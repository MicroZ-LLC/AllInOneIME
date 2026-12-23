#!/usr/bin/env python3
# The changelog, one fragment per change. CHANGELOG.md and CHANGELOG.zh-CN.md are the release notes, and when every
# change wrote its lines into their unreleased section, parallel PRs collided there more than anywhere else. So a change
# a user would notice adds one file of its own instead, changes/<slug>.md (the slug unique to its branch: the
# pipeline's issue-N, or a branch's name after its version, 0.7.5/caps-lock's changes/caps-lock.md):
#
#   ---
#   section: Fixed
#   ---
#
#   ## en
#
#   - What the user sees and does, as the changelog's entries say it.
#
#   ## zh-CN
#
#   - 同一条，用中文。
#
# section is Added, Changed or Fixed. guide: (docs/guide/README.md) names the user guide's pages this change updates, as
# commands/reply, features/voice-input, or says none; a fragment new since REF needs it, and each page named has to have
# changed too, in English (docs/guide/) and Chinese (docs/zh-CN/guide/). Both languages have the same entries, each a `- ` list item (a long one may go on
# in lines indented by two spaces). A release writes the fragments into both changelogs, after the entries their
# unreleased section already has (from before fragments), oldest commit first, and removes them. changes/README.md is
# the guide, not a fragment. Python 3.9 (macOS's), nothing to install.
#
#   Scripts/changelog.py check [--base REF]        the fragments are well formed; with REF (make lint's LINT_BASE, CI's:
#                                                  the PR's base), also that neither changelog's unreleased section
#                                                  changed since this branch left REF (their merge base), and that the
#                                                  new fragments say which pages of the user guide they changed
#   Scripts/changelog.py preview                   what `release` would print: the next release's notes, unreleased
#                                                  entries and fragments together; it changes nothing
#   Scripts/changelog.py release X.Y.Z YYYY-MM-DD --summary-en TEXT --summary-zh TEXT
#                                                  dates the unreleased section X.Y.Z in both changelogs (adding one
#                                                  if there is none) with the fragments in it, git rm's the fragments,
#                                                  and prints the GitHub release's notes (Markdown, on stdout)
#
# The summary, a sentence or two in each language (preview shows it when given), is the section's first line, **New:** …
# and **新功能：** …: the release pipeline (MicroZ-LLC/AllInOneIME-release) puts it in the update manifest, so it is what
# the update window says. It is plain text there, and refused here as the pipeline would refuse it (its pins.json's
# `summary` and scripts/relcore/changelog.py's summary_problems; keep them alike).

from __future__ import annotations

import argparse
import datetime as dt
import math
import re
import subprocess
import sys
import unicodedata
from pathlib import Path
from typing import NamedTuple

ROOT = Path(__file__).resolve().parent.parent
FRAGMENTS = "changes"
GUIDE = "README.md"
PAGES = ("docs/guide", "docs/zh-CN/guide")  # the user guide on the website, in each language
PAGE = re.compile(r"[a-z0-9-]+(?:/[a-z0-9-]+)*")
SLUG = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]*\.md")
SECTIONS = ("Added", "Changed", "Fixed")
# Where a new subsection goes among a version's: in this order, and before any other (Development, Upgrading).
ORDER = ("Added", "Changed", "Removed", "Fixed")


class Language(NamedTuple):
    key: str  # the fragment's heading for it: ## en
    path: str
    unreleased: re.Pattern
    released: str
    names: dict
    summary: str  # what its summary line starts with


LANGUAGES = (
    Language("en", "CHANGELOG.md", re.compile(r"## (\d+(?:\.\d+)+) \(unreleased\)"), "## {} ({})",
             {"Added": "Added", "Changed": "Changed", "Removed": "Removed", "Fixed": "Fixed"}, "**New:** "),
    Language("zh-CN", "CHANGELOG.zh-CN.md", re.compile(r"## (\d+(?:\.\d+)+)（未发布）"), "## {}（{}）",
             {"Added": "新增", "Changed": "变更", "Removed": "移除", "Fixed": "修复"}, "**新功能：** "),
)

SUMMARY_LENGTH = (10, 300)  # characters
SUMMARY_MARKUP = "`*_[]<>|\\"
DOMAIN = re.compile(r"(?i)\b[a-z0-9-]+\.(com|net|org|io|cn|app|dev|ai)\b")


class Problem(Exception):
    """What stops the command, said for whoever runs it (several lines when there is more than one)."""


class Fragment(NamedTuple):
    name: str  # changes/<slug>.md
    section: str
    entries: dict  # a language's key → its entries, each a "- " item, its indented lines after "\n"
    guide: list | None = None  # the user guide's pages it changed, [] for none, None where it doesn't say


class Version(NamedTuple):
    """A version in a changelog: the text before its first subsection, and each subsection's title and lines."""
    preamble: list
    subsections: list  # [title, lines]


def git(root: Path, *args: str, check: bool = True) -> str:
    result = subprocess.run(["git", *args], cwd=root, text=True, capture_output=True)
    if check and result.returncode:
        raise Problem(f"git {' '.join(args)}: {result.stderr.strip()}")
    return result.stdout if result.returncode == 0 else ""


# MARK: fragments

def parse(name: str, text: str) -> Fragment:
    lines = text.split("\n")
    fences = [i for i, line in enumerate(lines) if line.rstrip() == "---"]
    if not fences or fences[0] != 0 or len(fences) < 2:
        raise Problem(f"{name}: starts with its front matter: a line ---, section: Added, Changed or Fixed, a line ---")
    end = fences[1]
    fields = {}
    for line in filter(str.strip, lines[1:end]):
        key, colon, value = line.partition(":")
        if not colon or key.strip() not in ("section", "guide"):
            raise Problem(f"{name}: the front matter has section: and guide:, not {line.strip()!r}")
        fields[key.strip()] = value.strip()
    section = fields.get("section")
    if section not in SECTIONS:
        raise Problem(f"{name}: section is Added, Changed or Fixed, not {section!r}")
    guide = None
    if "guide" in fields:
        guide = [] if fields["guide"] == "none" else [page.strip() for page in fields["guide"].split(",")]
        if not all(PAGE.fullmatch(page) and page != "none" for page in guide):
            raise Problem(f"{name}: guide is none, or the pages changed (commands/reply, features/voice-input), not "
                          f"{fields['guide']!r}")

    keys = [language.key for language in LANGUAGES]
    entries: dict = {}
    current, blank = None, False
    for number, line in enumerate(lines[end + 1:], end + 2):
        line = line.rstrip()
        if line.startswith("## "):
            current = line[3:].strip()
            if current not in keys or current in entries:
                raise Problem(f"{name}:{number}: the headings are ## en, then ## zh-CN, once each, not {line!r}")
            entries[current] = []
        elif not line:
            blank = True
            continue
        elif current is None:
            raise Problem(f"{name}:{number}: nothing goes between the front matter and ## en: {line!r}")
        elif line.startswith("- ") and line[2:].strip():
            entries[current].append(line)
        elif line[:1] in (" ", "\t") and entries[current]:
            entries[current][-1] += ("\n\n" if blank else "\n") + line
        else:
            raise Problem(f"{name}:{number}: under ## {current} go only `- ` list items (a long one may go on in "
                          f"indented lines), not {line!r}")
        blank = False
    if list(entries) != keys:
        raise Problem(f"{name}: has ## en, then ## zh-CN, each with its entries")
    for key, items in entries.items():
        if not items:
            raise Problem(f"{name}: ## {key} has no `- ` entry")
    if len(entries["en"]) != len(entries["zh-CN"]):
        raise Problem(f"{name}: ## en has {len(entries['en'])} entries and ## zh-CN {len(entries['zh-CN'])}: "
                      f"each entry is in both languages")
    return Fragment(name, section, entries, guide)


def committed(root: Path) -> dict:
    """When each path under changes/ was last added, by its commit (Unix time): the order the fragments came in."""
    log = git(root, "log", "--no-renames", "--diff-filter=A", "--format=%x00%ct", "--name-only", "--", FRAGMENTS,
              check=False)
    when: dict = {}
    stamp = None
    for line in log.split("\n"):
        if line.startswith("\0"):
            stamp = int(line[1:])
        elif line and stamp is not None:
            when.setdefault(line, stamp)  # newest first: a slug used again in an earlier release keeps today's
    return when


def fragments(root: Path) -> tuple:
    """The fragments, in the order they were committed (uncommitted ones last), and what's wrong with any."""
    folder = root / FRAGMENTS
    if not folder.is_dir():
        return [], []
    found, problems = [], []
    for path in sorted(folder.iterdir()):
        name = f"{FRAGMENTS}/{path.name}"
        if path.name == GUIDE or path.name.startswith("."):  # .DS_Store
            continue
        if not path.is_file() or not SLUG.fullmatch(path.name):
            problems.append(f"{name}: {FRAGMENTS}/ holds only fragments, <slug>.md (letters, digits, . _ -)")
            continue
        try:
            found.append(parse(name, path.read_text(encoding="utf-8-sig")))
        except (Problem, UnicodeDecodeError) as error:
            problems.append(str(error) if isinstance(error, Problem) else f"{name}: not UTF-8 text")
    when = committed(root) if found else {}
    found.sort(key=lambda fragment: (when.get(fragment.name, math.inf), fragment.name))
    return found, problems


# MARK: the changelogs

def split(text: str, language: Language) -> tuple:
    """A changelog's lines before its unreleased section, that section (its version and lines, or None), and the rest.
    Without one, the rest starts at the newest version."""
    lines = text.split("\n")
    for start, line in enumerate(lines):
        if match := language.unreleased.fullmatch(line):
            end = next((i for i in range(start + 1, len(lines)) if lines[i].startswith("## ")), len(lines))
            return lines[:start], (match.group(1), lines[start + 1:end]), lines[end:]
    top = next((i for i, line in enumerate(lines) if line.startswith("## ")), len(lines))
    return lines[:top], None, lines[top:]


def trimmed(lines: list) -> list:
    start = next((i for i, line in enumerate(lines) if line.strip()), len(lines))
    end = next((i for i in range(len(lines), start, -1) if lines[i - 1].strip()), start)
    return lines[start:end]


def version(lines: list) -> Version:
    preamble, subsections = [], []
    for line in lines:
        if line.startswith("### "):
            subsections.append([line[4:].strip(), []])
        elif subsections:
            subsections[-1][1].append(line)
        else:
            preamble.append(line)
    return Version(trimmed(preamble), [[title, trimmed(body)] for title, body in subsections])


def rank(title: str, language: Language) -> int:
    return next((i for i, name in enumerate(ORDER) if language.names[name] == title), len(ORDER))


def with_fragments(entries: Version, language: Language, found: list) -> Version:
    """The version's entries with the fragments' after them, each in its subsection (added where missing). A list whose
    entries stand apart (a blank line between them) gets the new ones apart too."""
    subsections = [[title, list(body)] for title, body in entries.subsections]
    for section in SECTIONS:
        items = [item for fragment in found if fragment.section == section for item in fragment.entries[language.key]]
        if not items:
            continue
        title = language.names[section]
        existing = next((subsection for subsection in subsections if subsection[0] == title), None)
        if existing is None:
            at = next((i for i, (other, _) in enumerate(subsections) if rank(other, language) > ORDER.index(section)),
                      len(subsections))
            subsections.insert(at, [title, []])
            existing = subsections[at]
        body = existing[1]
        apart = any(not line.strip() and after.startswith("- ") for line, after in zip(body, body[1:]))
        for item in items:
            body += ([""] if body and apart else []) + item.split("\n")
    return Version(entries.preamble, subsections)


def rendered(entries: Version, heading: str, level: str) -> list:
    lines = ([heading, ""] if heading else []) + (entries.preamble + [""] if entries.preamble else [])
    for title, body in entries.subsections:
        lines += [f"{level} {title}", ""] + body + [""]
    return lines


def assembled(root: Path, found: list) -> list:
    """For each language: the parts of its changelog split() finds, and the next release's entries."""
    result = []
    for language in LANGUAGES:
        path = root / language.path
        if not path.is_file():
            raise Problem(f"{language.path}: not found")
        before, section, after = split(path.read_text(encoding="utf-8"), language)
        entries = version(section[1]) if section else Version([], [])
        result.append((language, (before, section, after), with_fragments(entries, language, found)))
    return result


def notes(versions: list) -> str:
    """The GitHub release's notes, as earlier releases have them: English, ---, Chinese, a version's summary and its
    subsections as ## headings. The disk image's line at the end is written at release time."""
    parts = ["\n".join(rendered(entries, "", "##")).strip() for entries in versions]
    return "\n\n---\n\n".join(parts) + "\n"


# MARK: the summary

def summary_problems(text: str) -> list:
    """Why the release pipeline would refuse this summary, as its summary_problems says it."""
    problems = []
    least, most = SUMMARY_LENGTH
    if not least <= len(text) <= most:
        problems.append(f"is {len(text)} characters long, not {least} to {most}")
    if unicodedata.normalize("NFC", text) != text:
        problems.append("isn't in Unicode's composed form (NFC)")
    if text != text.strip(" "):
        problems.append("starts or ends with a space")
    for character in text:
        category = unicodedata.category(character)
        if category[0] == "C" or category in ("Zl", "Zp") or (category == "Zs" and character != " "):
            problems.append(f"has a line break, or a control, invisible or special space character "
                            f"(U+{ord(character):04X})")
            break
    if markup := sorted(set(text) & set(SUMMARY_MARKUP)):
        problems.append(f"has {' '.join(markup)}: it is plain text, without Markdown")
    if "://" in text or "www." in text.lower() or DOMAIN.search(text):
        problems.append("has a web address or a domain name")
    return problems


def with_summaries(versions: list, summaries: dict) -> list:
    """The versions' entries (in LANGUAGES' order), each with its language's summary, if any, as its first line."""
    problems, result = [], []
    for language, entries in zip(LANGUAGES, versions):
        text = summaries.get(language.key)
        if text is not None:
            problems += [f"the summary ({language.key}) {problem}" for problem in summary_problems(text)]
            entries = entries._replace(preamble=[language.summary + text] + ([""] + entries.preamble
                                                                             if entries.preamble else []))
        result.append(entries)
    if problems:
        raise Problem("\n".join(problems))
    return result


# MARK: the user guide

def page_problems(root: Path, fork: str) -> list:
    """A page in one language only; and a command's page added or removed without the core's pin, which is what adds or
    removes a command (then UserGuidePagesTests compares the pages with the commands)."""
    english, chinese = ({path.relative_to(root / folder).as_posix() for path in (root / folder).rglob("*.md")}
                        - {GUIDE} for folder in PAGES)
    problems = [f"{folder}/{page}: the other language has this page, this one doesn't"
                for folder, gone in zip(PAGES, (chinese - english, english - chinese)) for page in sorted(gone)]
    was = {line[len(PAGES[0]) + 1:] for line in git(root, "ls-tree", "-r", "--name-only", fork, "--", PAGES[0]).split("\n")
           if line.startswith(f"{PAGES[0]}/commands/")}
    differs = was ^ {page for page in english if page.startswith("commands/")}
    if was and differs and not git(root, "diff", "--name-only", fork, "--", "Package.swift").strip():
        problems.append(f"{PAGES[0]}: {', '.join(sorted(differs))}: a command's page comes and goes with the command, in "
                        f"the pull request that pins the core with it (Package.swift)")
    return problems


def guide_problems(root: Path, fork: str, found: list) -> list:
    """What the fragments new since `fork` leave unsaid or undone about the user guide."""
    before = set(git(root, "ls-tree", "-r", "--name-only", fork, "--", FRAGMENTS).split("\n"))
    changed = set(git(root, "diff", "--name-only", "--no-renames", fork, "--", *PAGES).split("\n"))
    changed |= set(git(root, "ls-files", "--others", "--exclude-standard", "--", *PAGES).split("\n"))
    problems = page_problems(root, fork)
    for fragment in found:
        if fragment.name in before:
            continue
        if fragment.guide is None:
            problems.append(f"{fragment.name}: say in its front matter what this change does to the user guide: guide: "
                            f"commands/reply (the pages you updated, in {PAGES[0]}/ and {PAGES[1]}/), or guide: none "
                            f"when no step, key or name in it changes")
            continue
        missing = [f"{folder}/{page}.md" for page in fragment.guide for folder in PAGES
                   if f"{folder}/{page}.md" not in changed or not (root / folder / f"{page}.md").is_file()]
        if missing:
            problems.append(f"{fragment.name}: its guide: names pages this change doesn't touch: {', '.join(missing)}")
    return problems


# MARK: commands

def check(root: Path, base: str | None) -> str:
    found, problems = fragments(root)
    said = f"{len(found)} fragment{'' if len(found) == 1 else 's'}, well formed"
    if base:
        fork = git(root, "merge-base", base, "HEAD", check=False).strip()
        if not fork:
            raise Problem(f"no commit {base} to compare the changelogs with")
        for language in LANGUAGES:
            was = git(root, "show", f"{fork}:{language.path}", check=False)
            path = root / language.path
            if not was or not path.is_file():
                continue
            before, now = split(was, language)[1], split(path.read_text(encoding="utf-8"), language)[1]
            # None now: released, the section dated (`release`).
            if now is not None and trimmed(now[1]) != (trimmed(before[1]) if before else []):
                problems.append(f"{language.path}: its unreleased section ({now[0]}) was edited since {base}: write "
                                f"the entry in a fragment instead, {FRAGMENTS}/<slug>.md ({FRAGMENTS}/{GUIDE} says "
                                f"how), and leave the changelogs to the release")
        problems += guide_problems(root, fork, found)
        said += f", and neither changelog's unreleased section edited since {base}"
    if problems:
        raise Problem("\n".join(problems))
    return said


def preview(root: Path, summaries: dict) -> str:
    found, problems = fragments(root)
    if problems:
        raise Problem("\n".join(problems))
    versions = [entries for _, _, entries in assembled(root, found)]
    summarized = with_summaries(versions, summaries)
    if not any(entries.subsections for entries in versions):
        return ""
    return notes(summarized)


def release(root: Path, number: str, date: str, summaries: dict) -> tuple:
    """The release notes, and how many fragments went into them."""
    if not re.fullmatch(r"\d+(?:\.\d+)+", number):
        raise Problem(f"the version is X.Y.Z, not {number!r}")
    try:
        if not re.fullmatch(r"\d{4}-\d{2}-\d{2}", date):
            raise ValueError
        dt.date.fromisoformat(date)
    except ValueError:
        raise Problem(f"the date is YYYY-MM-DD, not {date!r}") from None
    found, problems = fragments(root)
    if problems:
        raise Problem("\n".join(problems))
    if git(root, "status", "--porcelain", "--untracked-files=all", "--", FRAGMENTS).strip():
        raise Problem(f"{FRAGMENTS}/ has changes not committed: commit them (or remove them) first, so that the "
                      "release is what was committed")
    every = assembled(root, found)
    for language, (before, section, after), entries in every:
        if section and section[0] != number:
            raise Problem(f"{language.path}: its unreleased section is {section[0]}'s, not {number}'s")
        dated = language.released.format(number, "\0").split("\0")[0]  # "## 0.7.5 (", up to the date
        if any(line.startswith(dated) for line in before + after):
            raise Problem(f"{language.path}: {number} was released already")
        if not entries.subsections:
            raise Problem(f"{language.path}: nothing to release: no unreleased entries and no fragments")
    versions = with_summaries([entries for _, _, entries in every], summaries)
    for (language, (before, _, after), _), entries in zip(every, versions):
        lines = before + rendered(entries, language.released.format(number, date), "###") + after
        (root / language.path).write_text("\n".join(lines).rstrip("\n") + "\n", encoding="utf-8")
    if found:
        git(root, "rm", "-q", "--", *[fragment.name for fragment in found])
    return notes(versions), len(found)


def main(argv: list | None = None, root: Path = ROOT) -> int:
    parser = argparse.ArgumentParser(prog="Scripts/changelog.py", description="The changelog's fragments (changes/).")
    commands = parser.add_subparsers(dest="command", required=True)
    checking = commands.add_parser("check", help="the fragments are well formed, and the changelogs not edited")
    checking.add_argument("--base", help="the commit or branch whose unreleased sections this change may not edit")
    previewing = commands.add_parser("preview",
                                     help="the next release's notes, from the unreleased entries and the fragments")
    releasing = commands.add_parser("release", help="the fragments into both changelogs, dated; prints the notes")
    releasing.add_argument("version", help="X.Y.Z")
    releasing.add_argument("date", help="YYYY-MM-DD")
    for command in (previewing, releasing):
        for name, which in (("en", "English"), ("zh", "Chinese")):
            command.add_argument(f"--summary-{name}", metavar="TEXT", required=command is releasing,
                                 help=f"what is new, a sentence or two in {which}: the update window's text")
    arguments = parser.parse_args(argv)
    if arguments.command != "check":
        summaries = {"en": arguments.summary_en, "zh-CN": arguments.summary_zh}
    try:
        if arguments.command == "check":
            print(f"changelog: {check(root, arguments.base)}")
        elif arguments.command == "preview":
            text = preview(root, summaries)
            sys.stdout.write(text)
            if not text:
                print("changelog: nothing to release yet: no unreleased entries and no fragments", file=sys.stderr)
        else:
            text, count = release(root, arguments.version, arguments.date, summaries)
            sys.stdout.write(text)
            print(f"changelog: {arguments.version} ({arguments.date}) written into both changelogs, with "
                  f"{count} fragment{'' if count == 1 else 's'} (removed with git rm); the release notes went to "
                  "stdout", file=sys.stderr)
    except Problem as problem:
        for line in str(problem).split("\n"):
            print(f"changelog: {line}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
