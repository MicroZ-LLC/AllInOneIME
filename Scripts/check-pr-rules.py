#!/usr/bin/env python3
from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from dataclasses import dataclass, field
from typing import Dict, List, NamedTuple, Optional, Set, Tuple
from xml.parsers import expat

IDENT = r"[A-Za-z_][A-Za-z0-9_]*"
NAME = re.compile(
    rf"^{IDENT}(\.{IDENT})*(/{IDENT})*(\([A-Za-z0-9_:]*\))?$"
)
REPO = re.compile(r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$")
BASE_REF = re.compile(r"^[A-Za-z0-9._/-]+$")
SHA = re.compile(r"^[0-9a-fA-F]{7,64}$")
FIELD_LINE = re.compile(
    r"^(bug fix|reproduction tests?|follow-up of|why the last fix (?:didn't|did not) hold)\s*:\s*(.*)$",
    re.IGNORECASE,
)
FOLLOW_UP_FORMS = [
    re.compile(r"^#([0-9]{1,9})$"),
    re.compile(r"^([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)#([0-9]{1,9})$"),
    re.compile(r"^https://github\.com/([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)/pull/([0-9]{1,9})$"),
]
EMPTY_WHY = {"none", "n/a", "-", "…", "...", "tbd"}
OWNER_LABEL = "owner-design-ok"
NEEDS_LABEL = "needs-manual-verification"
VERIFIED_LABEL = "manually-verified"
MAX_LINKS = 20
RERUN = (
    "Then re-run the job follow-up-check (GitHub runs repro-check and the gate again after it): "
    "it reads the PR's body and labels as they are then."
)
CRASH_HINT = (
    " A bug that crashes is reproduced with an exit test (`#expect(processExitsWith: .failure)`), "
    "so that the run itself doesn't crash."
)
MANIFEST_NOTE = (
    " The PR changes Package.swift: the base's manifest is used, so a new test target, dependency or resource "
    "isn't there."
)
LOGIN = re.compile(r"^[A-Za-z0-9-]+(\[bot\])?$")
MAINLINE = "mainline"
RELEASE_BRANCH = re.compile(r"^release-[0-9]+\.[0-9]+\.[0-9]+$")
SAFE_KEEP = re.compile(r"[^A-Za-z0-9 _.,:/()#'-]")
CREDENTIAL_NAMES = {
    "AWS_ACCESS_KEY_ID",
    "AWS_SECRET_ACCESS_KEY",
    "AWS_SESSION_TOKEN",
    "AWS_PROFILE",
    "GH_TOKEN",
    "GITHUB_TOKEN",
}
CREDENTIAL_PATTERNS = [re.compile(r"_API_KEY$"), re.compile(r"^ALLINONEIME_.*_LIVE$")]
TYPE_DECLARATION = re.compile(r"\b(?:struct|class|enum|actor|extension)\s+`?([A-Za-z_][A-Za-z0-9_.]*)`?")
FUNC_DECLARATION = re.compile(r"\bfunc\s+`?([A-Za-z_][A-Za-z0-9_]*)`?")


FIELD_TITLES = {
    "bug fix": "Bug fix",
    "reproduction test": "Reproduction test",
    "follow-up of": "Follow-up of",
    "why": "Why the last fix didn't hold",
}


class Ref(NamedTuple):
    repo: Optional[str]
    number: int


@dataclass
class Fields:
    bug_fix: Optional[str] = None
    reproduction_tests: List[str] = field(default_factory=list)
    follow_up_of: Optional[Ref] = None
    follow_up_present: bool = False
    follow_up_errors: List[str] = field(default_factory=list)
    why: str = ""
    errors: List[str] = field(default_factory=list)
    names_valid: bool = True


@dataclass
class Pr:
    body: str = ""
    labels: List[str] = field(default_factory=list)
    draft: bool = False
    base: str = ""
    head_sha: str = ""
    state: str = "open"
    merged: bool = False
    label_events: List[Tuple[str, str]] = field(default_factory=list)


class ReadError(Exception):
    pass


class Failure(Exception):
    def __init__(self, message: str, detail: Optional[List[str]] = None) -> None:
        super().__init__(message)
        self.message = message
        self.detail = detail or []


def safe(text: str) -> str:
    return SAFE_KEEP.sub("", text)


def neutral(line: str) -> str:
    printable = "".join(c for c in line if c.isprintable() or c == "\t")
    return printable.replace("::", ": :").replace("##[", "# #[")


def show_error(message: str, detail: Optional[List[str]] = None) -> None:
    print("::error::" + message)
    for line in detail or []:
        print("    | " + neutral(line))


def valid_name(name: str) -> bool:
    return NAME.match(name) is not None


def split_names(text: str) -> List[str]:
    cleaned = text.replace("`", "")
    names = [part for part in re.split(r"[,;\s]+", cleaned) if part]
    if len(names) == 1 and names[0].lower() == "none":
        return []
    return names


def strip_comments(line: str, in_comment: bool) -> Tuple[str, bool]:
    kept = []
    rest = line
    while rest:
        if in_comment:
            end = rest.find("-->")
            if end < 0:
                return "".join(kept), True
            rest = rest[end + 3:]
            in_comment = False
        else:
            start = rest.find("<!--")
            if start < 0:
                kept.append(rest)
                break
            kept.append(rest[:start])
            rest = rest[start + 4:]
            in_comment = True
    return "".join(kept), in_comment


def fence_marker(line: str) -> Optional[str]:
    match = re.match(r"^ {0,3}(`{3,}|~{3,})", line)
    return match.group(1) if match else None


def closes_fence(line: str, opening: str) -> bool:
    marker = fence_marker(line)
    return marker is not None and marker[0] == opening[0] and len(marker) >= len(opening)


def is_indented(line: str) -> bool:
    return line.startswith("\t") or line.startswith("    ")


def clean_line(line: str) -> str:
    text = line.replace("’", "'").strip()
    text = re.sub(r"^[-*+]\s+", "", text)
    text = text.replace("**", "")
    if text.startswith("__"):
        text = re.sub(r"__(?=\s*:)", "", text[2:], count=1)
        text = re.sub(r":(\s*)__(?=\s|$)", r":\1", text, count=1)
        text = re.sub(r"__$", "", text)
    return re.sub(r"[ \t]+", " ", text).strip()


def effective_lines(body: str) -> List[Optional[str]]:
    lines: List[Optional[str]] = []
    fence: Optional[str] = None
    in_comment = False
    for raw in body.replace("\r\n", "\n").replace("\r", "\n").split("\n"):
        if fence is not None:
            if closes_fence(raw, fence):
                fence = None
            lines.append(None)
            continue
        text, in_comment = strip_comments(raw, in_comment)
        opening = fence_marker(text)
        if opening is not None:
            fence = opening
            lines.append(None)
        elif is_indented(text) or text.lstrip().startswith(">"):
            lines.append(None)
        else:
            lines.append(clean_line(text))
    return lines


def parse_follow_up(value: str) -> Optional[Ref]:
    text = value.strip()
    if text.endswith("."):
        text = text[:-1].strip()
    for index, form in enumerate(FOLLOW_UP_FORMS):
        match = form.match(text)
        if not match:
            continue
        repo = None if index == 0 else match.group(1)
        number = int(match.group(match.lastindex))
        if number > 0 and (repo is None or valid_repo(repo)):
            return Ref(repo, number)
    return None


def valid_repo(repo: str) -> bool:
    return REPO.match(repo) is not None and all(part not in (".", "..") for part in repo.split("/"))


REPRODUCTION = "reproduction test"


def field_key(name: str) -> str:
    lowered = name.lower()
    if lowered == "bug fix":
        return "bug fix"
    if lowered.startswith("reproduction"):
        return "reproduction test"
    if lowered == "follow-up of":
        return "follow-up of"
    return "why"


def collect_field_lines(lines: List[Optional[str]]) -> List[Tuple[str, str, List[str]]]:
    found: List[Tuple[str, str, List[str]]] = []
    for index, text in enumerate(lines):
        match = FIELD_LINE.match(text) if text else None
        if not match:
            continue
        key = field_key(match.group(1))
        more: List[str] = []
        if key == "why":
            more = continuation(lines, index + 1)
        found.append((key, match.group(2).strip(), more))
    return found


def continuation(lines: List[Optional[str]], start: int) -> List[str]:
    more: List[str] = []
    for text in lines[start:]:
        if not text or FIELD_LINE.match(text):
            break
        more.append(text)
    return more


def why_text(first: str, more: List[str]) -> str:
    text = "\n".join([part for part in [first] + more if part]).strip()
    lowered = text.lower()
    return "" if lowered in EMPTY_WHY or lowered.rstrip(".") in EMPTY_WHY else text


def parse_fields(body: Optional[str]) -> Fields:
    result = Fields()
    found = collect_field_lines(effective_lines(body or ""))
    counts: Dict[str, int] = {}
    for key, _, _ in found:
        counts[key] = counts.get(key, 0) + 1
    duplicated = {key for key, count in counts.items() if count > 1}
    for key, value, more in found:
        if key not in duplicated and key != REPRODUCTION:
            apply_field(result, key, value, more)
    if result.bug_fix != "yes":
        duplicated.discard(REPRODUCTION)
    else:
        for key, value, more in found:
            if key == REPRODUCTION and key not in duplicated:
                apply_field(result, key, value, more)
    for key in sorted(duplicated):
        message = (
            f"The PR body has the '{FIELD_TITLES[key]}:' field more than once: keep one line for it, "
            "and delete the others."
        )
        result.errors.append(message)
        if key == "follow-up of":
            result.follow_up_errors.append(message)
    check_required(result, counts, duplicated)
    return result


def apply_field(result: Fields, key: str, value: str, more: List[str]) -> None:
    if key == "bug fix":
        apply_bug_fix(result, value)
    elif key == "reproduction test":
        apply_reproduction(result, value)
    elif key == "follow-up of":
        apply_follow_up(result, value)
    else:
        result.why = why_text(value, more)


def apply_bug_fix(result: Fields, value: str) -> None:
    text = value.strip().lower()
    if text.endswith("."):
        text = text[:-1].strip()
    if text in ("yes", "no"):
        result.bug_fix = text
    else:
        result.errors.append("'Bug fix:' must be exactly `yes` or `no` (write `Bug fix: yes` or `Bug fix: no`).")


def apply_reproduction(result: Fields, value: str) -> None:
    names = split_names(value)
    result.reproduction_tests = [name for name in names if valid_name(name)]
    if len(result.reproduction_tests) != len(names):
        result.names_valid = False
        result.errors.append(
            "'Reproduction test:' holds a name that isn't a test name: write `Suite`, `func`, `Suite/func` "
            "or `Module.Suite/func(_:)`, separated by commas, or `none`."
        )


def apply_follow_up(result: Fields, value: str) -> None:
    result.follow_up_present = True
    if value.strip().rstrip(".").strip().lower() == "none":
        return
    ref = parse_follow_up(value)
    if ref is None:
        message = (
            "'Follow-up of:' must be `none`, `#N`, `OWNER/REPO#N` or a pull request's URL "
            "(https://github.com/OWNER/REPO/pull/N), one only."
        )
        result.errors.append(message)
        result.follow_up_errors.append(message)
    result.follow_up_of = ref


def check_required(result: Fields, counts: Dict[str, int], duplicated: Set[str]) -> None:
    if "bug fix" not in counts:
        result.errors.append("The PR body has no 'Bug fix:' line: add `Bug fix: yes` or `Bug fix: no`.")
    if "follow-up of" not in counts:
        result.errors.append(
            "The PR body has no 'Follow-up of:' line: add `Follow-up of: none`, or `Follow-up of: #N` "
            "when it fixes what a merged PR was meant to fix."
        )
        result.follow_up_present = False
    needs_test = result.bug_fix == "yes" and "reproduction test" not in duplicated
    if needs_test and not result.reproduction_tests and "reproduction test" in counts:
        result.errors.append(
            "'Bug fix: yes' needs a reproduction test: write `Reproduction test: Suite/testName`, "
            "a test the PR adds that fails on the base and passes on this PR."
        )
    elif needs_test and "reproduction test" not in counts:
        result.errors.append(
            "'Bug fix: yes' needs a 'Reproduction test:' line: write `Reproduction test: Suite/testName`, "
            "a test the PR adds that fails on the base and passes on this PR."
        )


def resolve(ref: Ref, default_repo: str) -> Tuple[str, int]:
    return (ref.repo or default_repo, ref.number)


def label_of(repo: str, number: Optional[int], current_repo: str) -> str:
    if number is None:
        return "this PR"
    return f"#{number}" if repo == current_repo else f"{repo}#{number}"


class FixtureReader:
    def __init__(self, folder: str) -> None:
        self.folder = folder

    def read(self, repo: str, number: int) -> Optional[Pr]:
        path = os.path.join(self.folder, repo, f"{number}.json")
        if not os.path.isfile(path):
            return None
        try:
            with open(path, encoding="utf-8") as handle:
                return pr_from_json(json.load(handle))
        except (OSError, ValueError, AttributeError):
            raise ReadError(f"couldn't read {repo}#{number}")

    def open_with_head(self, repo: str, sha: str) -> List[int]:
        folder = os.path.join(self.folder, repo)
        numbers = []
        for name in sorted(os.listdir(folder)) if os.path.isdir(folder) else []:
            stem = name[:-5] if name.endswith(".json") else ""
            pr = self.read(repo, int(stem)) if stem.isdigit() else None
            if pr and pr.state == "open" and pr.head_sha == sha:
                numbers.append(int(stem))
        return numbers

    def labeler(self, repo: str, number: int, pr: Pr, label: str) -> Optional[str]:
        return last_labeler(pr.label_events, label)

    def role(self, repo: str, login: str) -> Optional[str]:
        path = os.path.join(self.folder, repo, "roles.json")
        if not os.path.isfile(path):
            return None
        try:
            with open(path, encoding="utf-8") as handle:
                roles = json.load(handle)
        except (OSError, ValueError):
            raise ReadError(f"couldn't read the roles of {repo}")
        role = roles.get(login) if isinstance(roles, dict) else None
        return role if isinstance(role, str) else None


class GhReader:
    def run(self, path: str, extra: List[str]) -> Optional[str]:
        done = subprocess.run(
            ["gh", "api", *extra, path], stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, errors="replace"
        )
        if done.returncode == 0:
            return done.stdout
        if "HTTP 404" in done.stderr or "Not Found" in done.stderr:
            return None
        raise ValueError(path)

    def api(self, path: str):
        out = self.run(path, [])
        return None if out is None else json.loads(out)

    def read(self, repo: str, number: int) -> Optional[Pr]:
        try:
            data = self.api(f"repos/{repo}/pulls/{number}")
        except (ValueError, OSError):
            raise ReadError(f"couldn't read {repo}#{number}")
        return None if data is None else pr_from_gh(data)

    def open_with_head(self, repo: str, sha: str) -> List[int]:
        try:
            data = self.api(f"repos/{repo}/commits/{sha}/pulls")
        except (ValueError, OSError):
            raise ReadError(f"couldn't list the pull requests of {sha[:12]} in {repo}")
        return [
            item["number"]
            for item in data or []
            if item.get("state") == "open"
            and (item.get("head") or {}).get("sha") == sha
            and ((item.get("base") or {}).get("repo") or {}).get("full_name") == repo
        ]

    def labeler(self, repo: str, number: int, pr: Pr, label: str) -> Optional[str]:
        jq = '.[] | select(.event == "labeled") | "\\(.label.name)\\t\\(.actor.login)"'
        try:
            out = self.run(f"repos/{repo}/issues/{number}/events", ["--paginate", "--jq", jq])
        except (ValueError, OSError):
            raise ReadError(f"couldn't read the events of {repo}#{number}")
        events = [tuple(line.split("\t", 1)) for line in (out or "").splitlines() if "\t" in line]
        return last_labeler(events, label)

    def role(self, repo: str, login: str) -> Optional[str]:
        if not LOGIN.match(login):
            return None
        try:
            out = self.run(f"repos/{repo}/collaborators/{login}/permission", ["--jq", ".role_name"])
        except (ValueError, OSError):
            raise ReadError(f"couldn't read the role of {safe(login)} in {repo}")
        return out.strip() if out else None


def last_labeler(events, label: str) -> Optional[str]:
    logins = [login for name, login in events if name.lower() == label.lower()]
    return logins[-1] if logins else None


def label_names(raw) -> List[str]:
    names = []
    for item in raw or []:
        name = item.get("name") if isinstance(item, dict) else item
        if isinstance(name, str):
            names.append(name)
    return names


def pr_from_json(data) -> Pr:
    return Pr(
        body=data.get("body") or "",
        labels=label_names(data.get("labels")),
        draft=bool(data.get("draft", False)),
        base=data.get("base") or "",
        head_sha=data.get("head_sha") or "",
        state=data.get("state") or "open",
        merged=data.get("merged") is True,
        label_events=events_from_json(data.get("label_events")),
    )


def events_from_json(raw) -> List[Tuple[str, str]]:
    events = []
    for item in raw or []:
        if isinstance(item, dict) and item.get("event") == "labeled":
            events.append((str(item.get("label")), str(item.get("actor"))))
    return events


def pr_from_gh(data) -> Pr:
    return Pr(
        body=data.get("body") or "",
        labels=label_names(data.get("labels")),
        draft=bool(data.get("draft", False)),
        base=(data.get("base") or {}).get("ref") or "",
        head_sha=(data.get("head") or {}).get("sha") or "",
        state=data.get("state") or "open",
        merged=data.get("merged") is True,
    )


def read_linked(reader, repo: str, number: int) -> Optional[Pr]:
    return reader.read(repo, number)


def walk_chain(reader, repo: str, number: Optional[int], first: Optional[Ref]) -> Tuple[List[str], List[str]]:
    seen = {(repo, number)} if number is not None else set()
    names = [label_of(repo, number, repo)]
    errors: List[str] = []
    ref = first
    here = repo
    links = 0
    while ref is not None:
        target = resolve(ref, here)
        shown = label_of(target[0], target[1], repo)
        if target in seen:
            errors.append(
                f"The follow-up chain loops back to {shown}: fix the 'Follow-up of:' line so it names the PR "
                "whose fix this one follows, not one already in the chain."
            )
            break
        if links >= MAX_LINKS:
            errors.append(
                f"The follow-up chain is longer than {MAX_LINKS} links: stop and ask the owner; "
                "check the 'Follow-up of:' line."
            )
            break
        linked = read_linked(reader, target[0], target[1])
        if linked is None:
            errors.append(
                f"{shown} isn't a pull request: fix the 'Follow-up of:' line to name the PR whose fix this one follows."
            )
            break
        if not linked.merged:
            errors.append(
                f"{shown} isn't merged: a follow-up follows a merged PR. Fix the 'Follow-up of:' line, "
                "or wait until that PR is merged."
            )
            break
        seen.add(target)
        names.append(shown)
        links += 1
        fields = parse_fields(linked.body)
        if fields.follow_up_errors:
            errors.append(
                f"{shown} has a 'Follow-up of:' line that can't be read, so the chain can't be followed: "
                "fix that PR's line, or ask the owner. " + fields.follow_up_errors[0]
            )
            break
        ref = fields.follow_up_of
        here = target[0]
    return names, errors


def has_label(labels: List[str], wanted: str) -> bool:
    return wanted.lower() in [label.lower() for label in labels]


def owner_label_problem(
    reader, repo: str, number: Optional[int], pr: Pr, labels: List[str], trusted: bool, label: str = OWNER_LABEL
) -> Optional[str]:
    if not has_label(labels, label):
        return None
    if trusted:
        return ""
    try:
        login = reader.labeler(repo, number, pr, label) if number is not None else None
        role = reader.role(repo, login) if login else None
    except ReadError as error:
        return f"couldn't tell who added the label `{label}` ({error}), so it doesn't count."
    if role == "admin":
        return ""
    who = login if login and LOGIN.match(login) else "someone"
    return (
        f"the label `{label}` was added by {who}, who is not an admin of the repository: only the owner "
        "(an admin) adds it."
    )


def manual_verification_errors(reader, repo: str, first: Optional[Ref]) -> List[str]:
    if first is None:
        return []
    target = resolve(first, repo)
    try:
        linked = reader.read(target[0], target[1])
    except ReadError:
        linked = None
    shown = label_of(target[0], target[1], repo)
    if linked is None:
        return [
            f"Couldn't read {shown} to see if it needs the owner's hands-on check, so the check can't pass: "
            "run the job again."
        ]
    if not has_label(linked.labels, NEEDS_LABEL):
        return []
    if not has_label(linked.labels, VERIFIED_LABEL):
        return [
            f"{shown} needs the owner's hands-on check first: it is labelled {NEEDS_LABEL}. Ask the owner to try it "
            f"by hand and add the label `{VERIFIED_LABEL}` (only the owner adds it)."
        ]
    problem = owner_label_problem(reader, target[0], target[1], linked, linked.labels, False, VERIFIED_LABEL)
    if problem:
        return [f"{shown} needs the owner's hands-on check first: {problem}"]
    return []


def chain_rule_errors(depth: int, names: List[str], why: str, labels: List[str],
                      owner_problem: Optional[str] = None) -> List[str]:
    errors = []
    path = " -> ".join(names)
    if depth >= 2 and not why:
        errors.append(
            f"This PR is follow-up {depth} in a chain ({path}): add a line `Why the last fix didn't hold: ...` "
            "saying why the previous fix didn't hold."
        )
    if depth >= 3 and not has_label(labels, OWNER_LABEL):
        errors.append(
            f"This PR is follow-up {depth} in a chain ({path}): the work stops until the owner has looked at the "
            f"design. Ask the owner to look, and to add the label `{OWNER_LABEL}` (only the owner adds it)."
        )
    elif depth >= 3 and owner_problem:
        errors.append(f"This PR is follow-up {depth} in a chain ({path}): {owner_problem} Ask the owner to look at the design and add it.")
    return errors


def write_output(path: Optional[str], values: List[Tuple[str, str]]) -> None:
    if not path:
        return
    with open(path, "a", encoding="utf-8") as handle:
        for key, value in values:
            handle.write(f"{key}={value}\n")


def output_values(fields: Fields, number: Optional[int], pr: Pr) -> List[Tuple[str, str]]:
    runs = fields.bug_fix == "yes" and bool(fields.reproduction_tests) and fields.names_valid
    values = [("repro", "true" if runs else "false"), ("tests", " ".join(fields.reproduction_tests))]
    if number is not None:
        values.append(("pr", str(number)))
    if pr.base and BASE_REF.match(pr.base):
        values.append(("base", pr.base))
    values.append(("draft", "true" if pr.draft else "false"))
    return values


def report_errors(errors: List[str]) -> None:
    for message in errors:
        show_error(f"{message} {RERUN}")


def find_current(args, reader) -> Tuple[Optional[Pr], Optional[int]]:
    if args.body_file:
        try:
            with open(args.body_file, encoding="utf-8", errors="replace") as handle:
                body = handle.read()
        except OSError:
            raise Failure("couldn't read the body file.")
        return Pr(body=body), args.pr
    number = args.pr if args.pr is not None else find_by_sha(args, reader)
    if number is None:
        return None, None
    try:
        pr = reader.read(args.repo, number)
    except ReadError as error:
        raise Failure(f"{error}.")
    if pr is None:
        raise Failure(f"{args.repo}#{number} isn't a pull request.")
    return pr, number


def find_by_sha(args, reader) -> Optional[int]:
    try:
        numbers = reader.open_with_head(args.repo, args.sha)
    except ReadError as error:
        raise Failure(f"{error}.")
    if len(numbers) > 1:
        listed = ", ".join(f"#{number}" for number in numbers)
        raise Failure(f"More than one open pull request has this commit as its head ({listed}).")
    return numbers[0] if numbers else None


def mainline_branch(name: str) -> bool:
    return name == MAINLINE or RELEASE_BRANCH.match(name) is not None


def nothing_to_check(args) -> int:
    write_output(args.output, [("repro", "false")])
    if args.branch is not None and not mainline_branch(args.branch):
        show_error("No open pull request has this commit as its head: open the PR, then run this again.")
        return 1
    print("No open pull request has this commit as its head: nothing to check.")
    return 0


def follow_up_command(args) -> int:
    reader = FixtureReader(args.fixtures) if args.fixtures else GhReader()
    try:
        pr, number = find_current(args, reader)
    except Failure as failure:
        write_output(args.output, [("repro", "false")])
        show_error(f"{failure.message} {RERUN}")
        return 1
    if pr is None:
        return nothing_to_check(args)
    fields = parse_fields(pr.body)
    labels = pr.labels if args.labels is None else [item for item in args.labels.split(",") if item]
    write_output(args.output, output_values(fields, number, pr))
    return check_chain(args, reader, fields, (number, pr), labels)


def check_chain(args, reader, fields: Fields, current: Tuple[Optional[int], Pr], labels: List[str]) -> int:
    number, pr = current
    errors = list(fields.errors)
    try:
        names, chain_errors = walk_chain(reader, args.repo, number, fields.follow_up_of)
    except ReadError as error:
        names, chain_errors = [label_of(args.repo, number, args.repo)], [f"{error}"]
    depth = len(names) - 1
    problem = None
    if depth >= 3:
        problem = owner_label_problem(reader, args.repo, number, pr, labels, args.labels is not None)
    errors += chain_errors + chain_rule_errors(depth, names, fields.why, labels, problem)
    errors += manual_verification_errors(reader, args.repo, fields.follow_up_of)
    print(f"Follow-up {depth}: {' -> '.join(names)}." if depth else "Not a follow-up.")
    if errors:
        report_errors(errors)
        print(f"The PR rules found {len(errors)} problem(s) in this PR.")
        return 1
    print("The PR rules hold for this PR.")
    return 0


class Case(NamedTuple):
    classname: str
    name: str
    status: str

    @property
    def types(self) -> List[str]:
        return self.classname.split(".")[1:]

    @property
    def base(self) -> str:
        return self.name.split("(")[0]

    @property
    def key(self) -> Tuple[str, str]:
        return (self.classname, self.name)

    @property
    def ident(self) -> str:
        module = self.classname.split(".")[0]
        return module + "." + "/".join(self.types + [self.name])


def entry_parts(name: str) -> List[str]:
    base = re.sub(r"\([^)]*\)$", "", name)
    pieces = base.split("/")
    first = pieces[0].split(".")
    if len(first) > 1:
        first = first[1:]
    return first + pieces[1:]


def ends_with(types: List[str], tail: List[str]) -> bool:
    return len(types) >= len(tail) and types[len(types) - len(tail):] == tail


class Spec(NamedTuple):
    parts: List[str]
    module: Optional[str]
    signature: Optional[str]


def entry_spec(name: str) -> Spec:
    pieces = name.split("/")
    first = pieces[0].split(".")
    module = first[0] if len(first) > 1 else None
    signature = None
    found = re.search(r"\([^)]*\)$", pieces[-1])
    if found:
        signature = found.group(0)
    return Spec(entry_parts(name), module, signature)


def spec_matches(case: Case, spec: Spec) -> bool:
    if not case_matches(case, spec.parts):
        return False
    if spec.module is not None and case.classname.split(".")[0] != spec.module:
        return False
    if spec.signature is not None:
        written = case.name[len(case.base):]
        return written == spec.signature or (written == "" and spec.signature == "()")
    return True


def case_matches(case: Case, parts: List[str]) -> bool:
    if len(parts) == 1:
        return case.base == parts[0] or parts[0] in case.types
    head, last = parts[:-1], parts[-1]
    return (case.base == last and ends_with(case.types, head)) or ends_with(case.types, parts)


def git(args: List[str], cwd: Optional[str] = None) -> "subprocess.CompletedProcess[str]":
    return subprocess.run(
        ["git", *args], cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace"
    )


def git_ok(args: List[str], what: str, cwd: Optional[str] = None) -> str:
    done = git(args, cwd)
    if done.returncode != 0:
        raise Failure(f"{what} failed.", done.stdout.splitlines()[-40:])
    return done.stdout


def require_names(text: str) -> List[str]:
    names = split_names(text)
    if not names:
        raise Failure("Bug fix: yes, but no reproduction test is named: write `Reproduction test: Suite/testName`.")
    bad = [name for name in names if not valid_name(name)]
    if bad:
        raise Failure(
            "A reproduction test name isn't a test name: write `Suite`, `func`, `Suite/func` or "
            "`Module.Suite/func(_:)`."
        )
    return names


def changed_test_files(base: str, head: str) -> List[str]:
    arguments = ["diff", "--name-only", "-z", "--no-renames", "--diff-filter=AM", base, head, "--", "Tests"]
    out = git_ok(arguments, "git diff")
    files = [path for path in out.split("\0") if path.endswith(".swift")]
    if not files:
        raise Failure("Bug fix: yes, but the PR adds or changes no test under Tests/.")
    return files


Declared = Dict[str, Tuple[Set[str], Set[str]]]


def declarations(files: List[str], head: str) -> Declared:
    found: Declared = {}
    for path in files:
        text = git_ok(["show", f"{head}:{path}"], "git show")
        types: Set[str] = set()
        for match in TYPE_DECLARATION.findall(text):
            types.update([match, match.split(".")[-1]])
        found[path] = (types, set(FUNC_DECLARATION.findall(text)))
    return found


def module_of(path: str) -> Optional[str]:
    parts = path.split("/")
    return parts[1] if len(parts) > 2 and parts[0] == "Tests" else None


def declared_by_module(found: Declared) -> Dict[str, Tuple[Set[str], Set[str]]]:
    modules: Dict[str, Tuple[Set[str], Set[str]]] = {}
    for path, (types, funcs) in found.items():
        module = module_of(path)
        if module is not None:
            have = modules.setdefault(module, (set(), set()))
            have[0].update(types)
            have[1].update(funcs)
    return modules


def declared_in(found: Declared) -> Tuple[Set[str], Set[str]]:
    types: Set[str] = set()
    funcs: Set[str] = set()
    for file_types, file_funcs in found.values():
        types |= file_types
        funcs |= file_funcs
    return types, funcs


def files_declaring(names: List[str], found: Declared) -> List[str]:
    lasts = {entry_parts(name)[-1] for name in names}
    return sorted(path for path, (types, funcs) in found.items() if lasts & (types | funcs))


def check_declared(names: List[str], types: Set[str], funcs: Set[str]) -> None:
    for name in names:
        parts = entry_parts(name)
        last_known = parts[-1] in types or parts[-1] in funcs
        if not (last_known and all(part in types for part in parts[:-1])):
            raise Failure(f"'{name}' isn't a test the PR adds or changes.")


WORKTREE_MARKER = "check-pr-rules-made"


def registered_worktrees() -> List[str]:
    out = git_ok(["worktree", "list", "--porcelain"], "git worktree list")
    return [os.path.realpath(line[9:]) for line in out.splitlines() if line.startswith("worktree ")]


def worktree_marker(path: str) -> str:
    out = git(["-C", path, "rev-parse", "--absolute-git-dir"])
    if out.returncode != 0:
        return ""
    return os.path.join(out.stdout.strip(), WORKTREE_MARKER)


def is_own_worktree(path: str) -> bool:
    real = os.path.realpath(path)
    listed = registered_worktrees()
    if real not in listed[1:]:
        return False
    marker = worktree_marker(path)
    return bool(marker) and os.path.isfile(marker)


def prepare_worktree(path: str, base: str, head: str) -> None:
    if os.path.lexists(path):
        if not is_own_worktree(path):
            raise Failure(
                "The worktree path exists and this tool didn't make it: refusing to touch it. "
                "Give a path that doesn't exist, or none."
            )
        git_ok(["-C", path, "checkout", "-f", "--detach", base], "git checkout in the worktree")
        git_ok(["-C", path, "clean", "-ffdx"], "git clean in the worktree")
    else:
        os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
        git(["worktree", "prune"])
        git_ok(["worktree", "add", "--detach", path, base], "git worktree add")
        marker = worktree_marker(path)
        if not marker:
            raise Failure("git worktree add made a path that isn't a worktree.")
        with open(marker, "w", encoding="utf-8") as handle:
            handle.write("made by check-pr-rules.py\n")
    git_ok(["-C", path, "restore", f"--source={head}", "--worktree", "--", "Tests"], "git restore of the PR's Tests")


def offline_env() -> Dict[str, str]:
    env = {
        key: value
        for key, value in os.environ.items()
        if key not in CREDENTIAL_NAMES and key != "ALLINONEIME_TEST_BINARY" and not any(pattern.search(key) for pattern in CREDENTIAL_PATTERNS)
    }
    env["AWS_CONFIG_FILE"] = "/nonexistent/aws-config"
    env["AWS_SHARED_CREDENTIALS_FILE"] = "/nonexistent/aws-credentials"
    env["SWIFT_DEBUG_CONCURRENCY_ENABLE_COOPERATIVE_QUEUES"] = "0"
    return env


def run_command(command: List[str], env: Optional[Dict[str, str]], cwd: Optional[str] = None):
    try:
        return subprocess.run(
            command, env=env, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace"
        )
    except OSError:
        raise Failure(f"couldn't run {safe(command[0])}.")


def parse_xunit(path: str) -> List[Case]:
    cases: List[Case] = []
    stack: List[List[str]] = []

    def refuse(*_args) -> None:
        raise Failure("A results file declares a DOCTYPE or an entity: refusing it.")

    def start(tag: str, attrs: Dict[str, str]) -> None:
        if tag == "testcase":
            stack.append([attrs.get("classname", ""), attrs.get("name", ""), "passed"])
        elif stack and tag in ("failure", "error"):
            stack[-1][2] = "failed"
        elif stack and tag == "skipped" and stack[-1][2] == "passed":
            stack[-1][2] = "skipped"

    def end(tag: str) -> None:
        if tag == "testcase" and stack:
            cases.append(Case(*stack.pop()))

    parser = expat.ParserCreate()
    parser.StartDoctypeDeclHandler = refuse
    parser.EntityDeclHandler = refuse
    parser.StartElementHandler = start
    parser.EndElementHandler = end
    try:
        with open(path, "rb") as handle:
            parser.Parse(handle.read(), True)
    except expat.ExpatError:
        raise Failure("A results file isn't well-formed XML." + CRASH_HINT)
    return cases


def read_results(folder: str) -> Optional[List[Case]]:
    cases: List[Case] = []
    found = False
    for name in ("results-swift-testing.xml", "results.xml"):
        path = os.path.join(folder, name)
        if os.path.isfile(path):
            found = True
            cases += parse_xunit(path)
    return cases if found else None


def swift_test(swift: str, work: str, scratch: str, extra: List[str], env: Dict[str, str]) -> None:
    run_command([swift, "test", "--skip-build", "--package-path", work, "--scratch-path", scratch, *extra], env)


def in_changed_files(case: Case, modules: Dict[str, Tuple[Set[str], Set[str]]]) -> bool:
    found = modules.get(case.classname.split(".")[0])
    if found is None:
        return False
    types, funcs = found
    if case.types:
        return case.types[-1] in types
    return case.base in funcs


def merge_cases(cases: List[Case]) -> Dict[Tuple[str, str], Case]:
    merged: Dict[Tuple[str, str], Case] = {}
    for case in cases:
        current = merged.get(case.key)
        if current is None or case.status == "failed" or (current.status == "passed" and case.status == "skipped"):
            merged[case.key] = case
    return merged


def entry_status(spec: Spec, cases: Dict[Tuple[str, str], Case], failed_twice: Set[Tuple[str, str]],
                 failed_once: Set[Tuple[str, str]]) -> str:
    matched = [case for case in cases.values() if spec_matches(case, spec)]
    if any(case.key in failed_twice for case in matched):
        return "failed"
    if any(case.key in failed_once for case in matched):
        return "failed once only (flaky on the base, not counted)"
    for status in ("passed", "skipped"):
        if any(case.status == status for case in matched):
            return status
    return "didn't run"


def entry_report(names: List[str], cases, failed_twice, failed_once) -> List[str]:
    return [f"{name}: {entry_status(entry_spec(name), cases, failed_twice, failed_once)}" for name in names]


def exact_filter(failed: List[Case]) -> str:
    return "|".join("^" + re.sub(r"[][\\.*^$+?(){}|]", r"\\\g<0>", case.ident) for case in failed)


def scratch_dirs(args) -> Tuple[str, str, List[str]]:
    made: List[str] = []

    def place(given: Optional[str], leaf: str) -> str:
        if given:
            return os.path.abspath(given)
        folder = tempfile.mkdtemp(prefix="pr-rules-")
        made.append(folder)
        return os.path.join(folder, leaf)

    return place(args.worktree, "worktree"), place(args.scratch_path, "build"), made


def remove_temporary(work: str, made: List[str]) -> None:
    if any(work.startswith(folder + os.sep) for folder in made):
        git(["worktree", "remove", "--force", work])
        git(["worktree", "prune"])
    for folder in made:
        shutil.rmtree(folder, ignore_errors=True)


@dataclass
class Run:
    swift: str
    work: str
    scratch: str
    env: Dict[str, str]
    results: str
    merge_base: str
    head: str
    prepare: Optional[str]

    @property
    def short(self) -> str:
        return self.merge_base[:10]

    @property
    def short_head(self) -> str:
        return self.head[:10]

    def folder(self, name: str) -> str:
        path = os.path.join(self.results, name)
        os.makedirs(path)
        return path


def run_prepare(run: Run) -> None:
    if run.prepare:
        done = run_command(["sh", "-c", run.prepare], None, run.work)
        if done.returncode != 0:
            raise Failure("The prepare command failed.", done.stdout.splitlines()[-40:])


def build_tests(run: Run):
    return run_command(
        [run.swift, "build", "--build-tests", "--package-path", run.work, "--scratch-path", run.scratch], run.env
    )


def product_name(run: Run) -> Optional[str]:
    here = os.path.dirname(os.path.abspath(__file__))
    for folder in (run.work, os.getcwd(), os.path.join(here, "..")):
        try:
            with open(os.path.join(folder, "Makefile"), errors="replace") as handle:
                found = re.search(rf"^APP_NAME\s*:?=\s*({IDENT})\s*$", handle.read(), re.M)
        except OSError:
            continue
        if found:
            return found.group(1)
    return None


def build_product(run: Run) -> None:
    product = product_name(run)
    run.env.pop("ALLINONEIME_TEST_BINARY", None)
    if product is None:
        return
    where = ["--package-path", run.work, "--scratch-path", run.scratch]
    built = run_command([run.swift, "build", "--product", product, *where], run.env)
    if built.returncode != 0:
        raise Failure(f"The input method ({product}) doesn't build here.", built.stdout.splitlines()[-40:])
    shown = run_command([run.swift, "build", "--show-bin-path", *where], run.env)
    lines = shown.stdout.strip().splitlines()
    if shown.returncode != 0 or not lines:
        raise Failure("swift build --show-bin-path failed.", shown.stdout.splitlines()[-40:])
    run.env["ALLINONEIME_TEST_BINARY"] = os.path.abspath(os.path.join(lines[-1].strip(), product))


def manifest_changed(run: Run) -> bool:
    return git(["diff", "--quiet", run.merge_base, run.head, "--", "Package.swift"]).returncode != 0


def build_with_only(run: Run, files: List[str]):
    git_ok(["-C", run.work, "checkout", "-f", "--", "Tests"], "git checkout of the base's Tests")
    git_ok(["-C", run.work, "clean", "-ffdx", "--", "Tests"], "git clean of the base's Tests")
    restore = ["-C", run.work, "restore", f"--source={run.head}", "--worktree", "--", *files]
    git_ok(restore, "git restore of the named tests' files")
    return build_tests(run)


def build_on_base(run: Run, found: Declared, names: List[str]) -> None:
    if build_tests(run).returncode == 0:
        return
    files = files_declaring(names, found)
    second = build_with_only(run, files)
    if second.returncode != 0:
        note = MANIFEST_NOTE if manifest_changed(run) else ""
        raise Failure(
            f"The PR's tests don't build on the base ({run.short}): a reproduction test is written against the "
            f"code before the fix.{note}",
            second.stdout.splitlines()[-40:],
        )
    print(
        f"Built with only the files of the named tests ({', '.join(safe(path) for path in files)}): "
        "the PR's other test changes don't build on the base."
    )


def first_filter(names: List[str]) -> str:
    parts = sorted({part for name in names for part in entry_parts(name)})
    return "|".join(f"(^|[./]){re.escape(part)}([/(.]|$)" for part in parts)


def run_named(run: Run, names: List[str]) -> List[Case]:
    folder = run.folder("first")
    extra = ["--filter", first_filter(names), "--xunit-output", os.path.join(folder, "results.xml")]
    swift_test(run.swift, run.work, run.scratch, extra, run.env)
    cases = read_results(folder)
    if cases is None:
        raise Failure("The run on the base ended without results (a crash?)." + CRASH_HINT)
    return cases


def run_exact(run: Run, wanted: List[Case], name: str) -> Dict[Tuple[str, str], Case]:
    folder = run.folder(name)
    extra = ["--no-parallel", "--filter", exact_filter(wanted), "--xunit-output", os.path.join(folder, "results.xml")]
    swift_test(run.swift, run.work, run.scratch, extra, run.env)
    keys = {case.key for case in wanted}
    return {key: case for key, case in merge_cases(read_results(folder) or []).items() if key in keys}


def confirm(run: Run, failed: List[Case]) -> List[Case]:
    again = run_exact(run, failed, "second")
    return [case for case in failed if case.key in again and again[case.key].status == "failed"]


def reproduce_on_base(run: Run, names: List[str], found: Declared) -> List[Case]:
    modules = declared_by_module(found)
    ran = merge_cases(run_named(run, names))
    cases = {key: case for key, case in ran.items() if in_changed_files(case, modules)}
    named = [case for case in cases.values() if any(spec_matches(case, entry_spec(name)) for name in names)]
    failed = [case for case in named if case.status == "failed"]
    twice = confirm(run, failed) if failed else []
    if not twice:
        once = {case.key for case in failed}
        raise Failure(
            f"None of the reproduction tests fails on the base ({run.short}).",
            entry_report(names, cases, set(), once),
        )
    return twice


def move_to_head(run: Run) -> None:
    git_ok(["-C", run.work, "checkout", "-f", "--detach", run.head], "git checkout of the head in the worktree")
    git_ok(["-C", run.work, "clean", "-ffdx"], "git clean in the worktree")
    run_prepare(run)
    built = build_tests(run)
    if built.returncode != 0:
        raise Failure("The PR doesn't build at its head here.", built.stdout.splitlines()[-40:])
    build_product(run)


def head_status(case: Case, on_head: Dict[Tuple[str, str], Case]) -> str:
    found = on_head.get(case.key)
    return found.status if found else "didn't run"


def pass_on_head(run: Run, twice: List[Case]) -> List[Case]:
    move_to_head(run)
    on_head = run_exact(run, twice, "third")
    passing = [case for case in twice if case.key in on_head and on_head[case.key].status == "passed"]
    if not passing:
        report = [f"{safe(case.ident)}: {head_status(case, on_head)}" for case in twice]
        raise Failure("The reproduction tests don't pass on the head here.", report)
    return passing


def reproduce(args) -> int:
    names = require_names(args.tests)
    head = git_ok(["rev-parse", "--verify", args.head + "^{commit}"], "git rev-parse").strip()
    merge_base = git_ok(["merge-base", args.base, head], "git merge-base").strip()
    found = declarations(changed_test_files(merge_base, head), head)
    check_declared(names, *declared_in(found))
    work, scratch, made = scratch_dirs(args)
    results = tempfile.mkdtemp(prefix="pr-rules-results-")
    made.append(results)
    run = Run(args.swift, work, scratch, offline_env(), results, merge_base, head, args.prepare)
    try:
        return reproduce_in(run, names, found)
    finally:
        remove_temporary(work, made)


def reproduce_in(run: Run, names: List[str], found: Declared) -> int:
    prepare_worktree(run.work, run.merge_base, run.head)
    run_prepare(run)
    build_on_base(run, found, names)
    build_product(run)
    twice = reproduce_on_base(run, names, found)
    passing = pass_on_head(run, twice)
    ids = ", ".join(safe(case.ident) for case in passing)
    print(
        f"Reproduced: {len(passing)} of the named tests fail on the base ({run.short}, twice) and pass on the head "
        f"({run.short_head}): {ids}."
    )
    return 0


def repro_command(args) -> int:
    try:
        return reproduce(args)
    except Failure as failure:
        show_error(failure.message, failure.detail)
        return 1


def repo_argument(text: str) -> str:
    if not valid_repo(text):
        raise argparse.ArgumentTypeError("not OWNER/REPO")
    return text


def number_argument(text: str) -> int:
    if not re.fullmatch(r"[0-9]{1,9}", text) or int(text) == 0:
        raise argparse.ArgumentTypeError("not a pull request number")
    return int(text)


def branch_argument(text: str) -> str:
    if not BASE_REF.match(text):
        raise argparse.ArgumentTypeError("not a branch name")
    return text


def sha_argument(text: str) -> str:
    if not SHA.match(text):
        raise argparse.ArgumentTypeError("not a commit sha")
    return text.lower()


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(prog="check-pr-rules.py")
    sub = parser.add_subparsers(dest="command", required=True)
    follow = sub.add_parser("follow-up")
    follow.add_argument("--repo", required=True, type=repo_argument)
    follow.add_argument("--pr", type=number_argument)
    follow.add_argument("--sha", type=sha_argument)
    follow.add_argument("--body-file")
    follow.add_argument("--labels")
    follow.add_argument("--fixtures")
    follow.add_argument("--output")
    follow.add_argument("--branch", type=branch_argument)
    repro = sub.add_parser("repro")
    repro.add_argument("--base", required=True)
    repro.add_argument("--tests", required=True)
    repro.add_argument("--head", default="HEAD")
    repro.add_argument("--worktree")
    repro.add_argument("--scratch-path")
    repro.add_argument("--prepare")
    repro.add_argument("--swift", default="swift")
    return parser


def usage_problem(parser: argparse.ArgumentParser, args) -> Optional[str]:
    if args.command != "follow-up":
        return None
    if args.body_file and args.sha:
        return "--body-file and --sha can't be given together"
    if not (args.body_file or args.sha or args.pr is not None):
        return "one of --pr, --sha or --body-file is needed"
    if args.sha and args.pr is not None:
        return "--pr and --sha can't be given together"
    return None


def main(argv: Optional[List[str]] = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    problem = usage_problem(parser, args)
    if problem:
        parser.error(problem)
    return follow_up_command(args) if args.command == "follow-up" else repro_command(args)


if __name__ == "__main__":
    sys.exit(main())
