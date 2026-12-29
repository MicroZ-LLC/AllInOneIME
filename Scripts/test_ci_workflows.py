#!/usr/bin/env python3
# The CI workflows' structure (quality.yml, review.yml), read as text, and their shell steps run (bash) with stubs:
# the self-hosted jobs check out with Scripts/ci-checkout.sh (not actions/checkout), read from the base branch (never
# from the PR); mac-test and the reproduction check share one job and one checkout, mac-test's token only reads, the
# review is its own workflow again (pull_request and a validated workflow_dispatch, one concurrency group per PR),
# the repro steps need the checkout's success, the scope step and the gate fail on a missing or unknown scope, and the
# gate still needs what it needs. release-parts builds on GitHub's machine what the release pipeline does, when the apps'
# build changed, and can only warn. mac-test's test steps run under Scripts/mac-build-lock.sh, the reproduction check under
# the base's copy of it. The `trusted` step of both workflows (base allow-list, base SHA pinned through the API,
# the script read at that SHA, the bootstrap path when the base has no checkout script) runs here with a stub `gh`.
# Offline; no PyYAML.
#
#   python3 -B Scripts/test_ci_workflows.py

import os
import re
import shutil
import subprocess
import tempfile
import textwrap
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
WORKFLOWS = ROOT / ".github/workflows"
CHECKOUT = "Scripts/ci-checkout.sh"
GIT_ENV = dict(GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_NOSYSTEM="1", GIT_AUTHOR_NAME="test",
               GIT_COMMITTER_NAME="test", GIT_AUTHOR_EMAIL="test@example.invalid",
               GIT_COMMITTER_EMAIL="test@example.invalid")


def code(text):
    return "\n".join(re.sub(r"(^|\s)#.*$", "", line).rstrip() for line in text.splitlines())


def read(name):
    return code((WORKFLOWS / name).read_text())


def raw(name):
    return (WORKFLOWS / name).read_text()


def jobs(text):
    body = text.split("\njobs:\n", 1)[1]
    parts = re.split(r"(?m)^  ([A-Za-z0-9_-]+):\s*$", body)
    return {parts[i]: parts[i + 1] for i in range(1, len(parts), 2)}


def steps(job):
    body = job.split("\n    steps:\n", 1)[1] if "\n    steps:\n" in job else ""
    return ["      - " + s for s in re.split(r"(?m)^      - ", body)[1:]]


def trigger_section(text):
    return text.split("\njobs:\n", 1)[0]


def run_script(step):
    """The step's `run: |` script, dedented (from the raw text, comments kept)."""
    match = re.search(r"(?m)^        run: [|>][-+]?\n((?:          .*\n|[ \t]*\n)+)", step + "\n")
    if not match:
        match = re.search(r"(?m)^        run: (.+)\n", step + "\n")
        return match.group(1) if match else ""
    return textwrap.dedent(match.group(1))


def step_id(step):
    match = re.search(r"(?m)^(?:      - |        )id: *([\w-]+)", step)
    return match.group(1) if match else None


def step_if(step):
    match = re.search(r"(?m)^(?:      - |        )if: *(.*)$", step)
    return match.group(1).strip() if match else ""


def step_env(step):
    """The step's env map: name to the value as written."""
    match = re.search(r"(?m)^        env:\n((?:          .*\n)+)", step + "\n")
    found = {}
    for line in (match.group(1) if match else "").splitlines():
        item = re.match(r"          ([A-Za-z_][\w]*): *(.*)$", line)
        if item:
            found[item.group(1)] = item.group(2).strip().strip("\"'")
    return found


def step_uses(step):
    match = re.search(r"(?m)^(?:      - |        )uses: *(\S+)", step)
    return match.group(1) if match else None


def step_with(step):
    """The step's `with:` map: name to the value as written."""
    match = re.search(r"(?m)^        with:\n((?:          .*\n)+)", step + "\n")
    found = {}
    for line in (match.group(1) if match else "").splitlines():
        item = re.match(r"          ([A-Za-z_][\w-]*): *(.*)$", line)
        if item:
            found[item.group(1)] = item.group(2).strip().strip("\"'")
    return found


def condition(step):
    """The step's `if`, without the `${{ }}` wrapper."""
    text = step_if(step)
    match = re.fullmatch(r"\$\{\{(.*)\}\}", text)
    return (match.group(1) if match else text).strip()


def by_id(step_list, ident):
    found = [x for x in step_list if step_id(x) == ident]
    if len(found) != 1:
        raise AssertionError(f"expected one step with id {ident!r}, found {len(found)} (ids: {[step_id(x) for x in step_list]})")
    return found[0]


def job_permissions(job):
    match = re.search(r"(?m)^    permissions:(.*)\n((?:      .*\n)*)", job.split("\n    steps:\n", 1)[0] + "\n")
    if not match:
        return None
    inline = match.group(1).strip()
    if inline:
        return inline
    return {k: v for k, v in re.findall(r"(?m)^      ([\w-]+): *(\S+)", match.group(2))}


def bash(script, env, cwd=None, path=None):
    """A step's script as the runner runs it (bash -e), with `env` added to the environment and `path` first on PATH."""
    full = dict(os.environ)
    for name in list(full):
        if name.startswith(("GITHUB_", "RUNNER_", "GIT_")) or name in ("GH_TOKEN", "BASE", "PR"):
            full.pop(name)
    full.update(GIT_ENV)
    full.update(env)
    if path:
        full["PATH"] = f"{path}{os.pathsep}{full['PATH']}"
    return subprocess.run(["bash", "-e", "-c", script], cwd=cwd, env=full, capture_output=True, text=True, timeout=60)


def ref_variable(step_text):
    """The shell variable whose value is the `ref` of the contents API call that reads the script (None if none)."""
    match = re.search(r"contents/[^\s\"']*\?ref=\$\{?([A-Za-z_]\w*)", step_text)
    return match.group(1) if match else None


SHA = "0123456789abcdef0123456789abcdef01234567"
TAG_SHA = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"  # what commits/<name> or a tag of that name answers
PUSHED = "fedcba9876543210fedcba9876543210fedcba98"
GOOD_BASES = ("mainline", "release-0.7.9", "release-1", "release-12.3")
BAD_BASES = ("release-preview", "release-preview/topic", "release-0.7.9/x", "release-", "-x", "release-1..2",
             "release-a", "mainline/x", "mainline2", "feature-x", "release-1.", "release-.1", "Release-1")
STUB_SCRIPT = "echo the-checkout-script-ran\n"

# A `gh` that logs its arguments and answers like the API: the branch's commit (STUB_SHA, only for git/ref/heads/<name>;
# commits/<name>, git/ref/tags/<name> and anything else answer a tag's, STUB_TAG_SHA), the listing of
# Scripts/ (STUB_LISTING, one name per line), the raw checkout script (STUB_SCRIPT). STUB_FAIL: fail every call whose
# arguments contain it.
STUB_GH = """#!/bin/sh
printf '%s\\n' "$*" >> "$STUB_CALLS"
[ "$1" = api ] || exit 98
if [ "$STUB_FAIL" = NOT-CONTENTS ]; then
  case "$*" in *contents/*) ;; *) echo "gh: HTTP 500" >&2; exit 1 ;; esac
elif [ -n "$STUB_FAIL" ]; then
  case "$*" in *"$STUB_FAIL"*) echo "gh: HTTP 500" >&2; exit 1 ;; esac
fi
case "$*" in
  *contents/Scripts/ci-checkout.sh*) printf '%s' "$STUB_SCRIPT" ;;
  *contents/Scripts\\?*|*contents/Scripts) printf '%s\\n' "$STUB_LISTING" ;;
  *git/ref/heads/*) printf '%s\\n' "$STUB_SHA" ;;
  *) printf '%s\\n' "$STUB_TAG_SHA" ;;
esac
"""


class TrustedMixin:
    """The `trusted` step, run with a stub gh. The class provides trusted_step(), events() and pins_to_base(event)."""

    def run_trusted(self, event="pull_request", base="mainline", sha=SHA, listing="Makefile\nci-checkout.sh\ntest-scope.sh",
                    script=STUB_SCRIPT, fail="", pushed=PUSHED):
        tmp = Path(tempfile.mkdtemp(prefix="ci-trusted."))
        self.addCleanup(shutil.rmtree, tmp, True)
        bin_dir = tmp / "bin"
        bin_dir.mkdir()
        (bin_dir / "gh").write_text(STUB_GH)
        (bin_dir / "gh").chmod(0o755)
        (tmp / "calls").write_text("")
        (tmp / "out").write_text("")
        (tmp / "runner").mkdir()
        env = dict(EVENT=event, CI_REPO="owner/name", BASE=base, PUSHED_SHA=pushed, GH_TOKEN="synthetic-token",
                   GITHUB_REPOSITORY="owner/name", GITHUB_EVENT_NAME=event, GITHUB_OUTPUT=str(tmp / "out"),
                   RUNNER_TEMP=str(tmp / "runner"), STUB_CALLS=str(tmp / "calls"), STUB_SHA=sha, STUB_LISTING=listing,
                   STUB_SCRIPT=script, STUB_FAIL=fail, STUB_TAG_SHA=TAG_SHA, PR_BASE="")
        ran = bash(run_script(self.trusted_step()), env, cwd=tmp, path=str(bin_dir))
        self.out = dict(line.split("=", 1) for line in (tmp / "out").read_text().splitlines() if "=" in line)
        self.script_path = tmp / "runner" / "ci-checkout.sh"
        return ran, (tmp / "calls").read_text().splitlines()

    def assert_no_branch_ref(self, calls, base):
        for call in calls:
            self.assertNotRegex(call, r"ref=" + re.escape(base) + r"(\s|&|$)", call)
            self.assertNotRegex(call, r"ref=refs/heads/" + re.escape(base) + r"(\s|&|$)", call)

    def test_the_trusted_step_reads_its_input_by_env_and_stops_on_errors(self):
        step = self.trusted_step()
        env = step_env(step)
        for name in ("EVENT", "CI_REPO", "BASE", "GH_TOKEN"):
            self.assertIn(name, env)
        self.assertIn("github.token", env["GH_TOKEN"])
        self.assertIn("github.event_name", env["EVENT"])
        self.assertIn("github.base_ref", env["BASE"])
        script = run_script(step)
        self.assertRegex(script, r"(?m)^set -euo pipefail$")
        self.assertNotIn("${{", script)
        self.assertNotRegex(step, r"continue-on-error: *true")

    def test_a_base_outside_the_allow_list_fails_before_any_gh_call(self):
        for event in self.events():
            for base in BAD_BASES:
                with self.subTest(event=event, base=base):
                    ran, calls = self.run_trusted(event=event, base=base)
                    self.assertNotEqual(ran.returncode, 0, ran.stdout + ran.stderr)
                    self.assertIn("::error::", ran.stdout + ran.stderr)
                    self.assertEqual(calls, [])
                    self.assertNotIn("script", self.out)

    def test_an_empty_base_of_a_pull_request_fails_before_any_gh_call(self):
        for event in self.events():
            with self.subTest(event=event):
                ran, calls = self.run_trusted(event=event, base="")
                self.assertNotEqual(ran.returncode, 0, ran.stdout + ran.stderr)
                self.assertEqual(calls, [])

    def test_a_base_with_shell_or_glob_characters_fails_before_any_gh_call(self):
        for base in ("mainline; echo x", "release-1 mainline", "release-*", "mainline\nrelease-1", "$(id)", "main*"):
            with self.subTest(base=base):
                ran, calls = self.run_trusted(base=base)
                self.assertNotEqual(ran.returncode, 0, ran.stdout + ran.stderr)
                self.assertEqual(calls, [])

    def test_a_base_in_the_allow_list_pins_its_sha_and_reads_the_script_at_that_sha(self):
        for event in self.events():
            for base in GOOD_BASES:
                with self.subTest(event=event, base=base):
                    ran, calls = self.run_trusted(event=event, base=base)
                    self.assertEqual(ran.returncode, 0, ran.stdout + ran.stderr)
                    self.assertEqual(self.out.get("sha"), SHA)
                    self.assertEqual(self.out.get("script"), "present")
                    self.assertTrue([c for c in calls if f"git/ref/heads/{base}" in c],
                                    f"the base was not resolved as a branch: {calls}")
                    self.assertEqual([c for c in calls if "commits/" in c or "git/ref/tags" in c], [])
                    self.assertNotIn(TAG_SHA, self.out.values())
                    reads = [c for c in calls if "contents/" in c]
                    self.assertEqual(len(reads), 2, calls)  # the listing, then the script
                    for call in reads:
                        self.assertIn(f"ref={SHA}", call)
                    self.assert_no_branch_ref(calls, base)
                    self.assertEqual(self.script_path.read_text(), STUB_SCRIPT)
                    self.assertIn("ci-checkout.sh", ran.stdout)

    def test_the_sha_comes_before_any_read_of_a_file(self):
        ran, calls = self.run_trusted()
        self.assertEqual(ran.returncode, 0, ran.stdout + ran.stderr)
        self.assertNotIn("contents/", calls[0])
        self.assertRegex(calls[0], r"git/ref/heads/mainline(\s|$)")
        self.assertIn("--jq .object.sha", calls[0])

    def test_an_answer_that_is_not_a_40_hex_sha_fails_and_reads_no_file(self):
        answers = {"short": "abc123", "39 chars": "a" * 39, "41 chars": "a" * 41, "uppercase": "A" * 40,
                   "not hex": "g" * 40, "empty": "", "null": "null", "a branch name": "mainline",
                   "two lines": SHA + "\n" + SHA, "text after it": SHA + " extra", "a message": "Not Found"}
        for label, answer in answers.items():
            with self.subTest(label):
                ran, calls = self.run_trusted(sha=answer)
                self.assertNotEqual(ran.returncode, 0, ran.stdout + ran.stderr)
                self.assertEqual([c for c in calls if "contents/" in c], [])
                self.assertNotIn("script", self.out)

    def test_a_failing_gh_call_fails_the_step_and_is_not_read_as_absent(self):
        for label, fail in (("the base's commit", "NOT-CONTENTS"), ("the listing", "contents/Scripts?"),
                            ("the script", "contents/Scripts/ci-checkout.sh")):
            for event in self.events():
                with self.subTest(label, event=event):
                    ran, calls = self.run_trusted(event=event, fail=fail)
                    self.assertNotEqual(ran.returncode, 0, ran.stdout + ran.stderr)
                    self.assertNotEqual(self.out.get("script"), "absent")
                    self.assertNotIn("script", self.out)

    def test_a_script_without_ci_checkout_sh_in_the_listing_is_absent_and_logs_the_bootstrap(self):
        for listing in ("Makefile\ntest-scope.sh", "ci-checkout.py\nMakefile", ""):
            for event in self.events():
                with self.subTest(listing=listing, event=event):
                    ran, calls = self.run_trusted(event=event, listing=listing)
                    self.assertEqual(ran.returncode, 0, ran.stdout + ran.stderr)
                    self.assertEqual(self.out.get("script"), "absent")
                    self.assertEqual(self.out.get("sha"), SHA)
                    self.assertIn("bootstrap", ran.stdout + ran.stderr)
                    self.assertEqual([c for c in calls if "contents/Scripts/ci-checkout.sh" in c], [])
                    self.assertFalse(self.script_path.exists())

    def test_an_empty_script_fails_the_step(self):
        ran, calls = self.run_trusted(script="")
        self.assertNotEqual(ran.returncode, 0, ran.stdout + ran.stderr)
        self.assertNotEqual(self.out.get("script"), "present")

    def test_the_base_branch_wins_over_a_tag_of_the_same_name(self):
        for event in self.events():
            with self.subTest(event=event):
                ran, calls = self.run_trusted(event=event, base="release-1")
                self.assertEqual(ran.returncode, 0, ran.stdout + ran.stderr)
                self.assertEqual(self.out["sha"], SHA)
                self.assertNotEqual(self.out["sha"], TAG_SHA)
                for call in [c for c in calls if "contents/" in c]:
                    self.assertIn(f"ref={SHA}", call)
                    self.assertNotIn(TAG_SHA, call)

    def test_the_token_is_not_printed(self):
        ran, calls = self.run_trusted()
        self.assertNotIn("synthetic-token", ran.stdout + ran.stderr)
        for call in calls:
            self.assertNotIn("synthetic-token", call)

    def test_the_script_is_read_at_a_variable_that_is_not_the_branch_name(self):
        step = code(self.trusted_step())
        variables = re.findall(r"contents/[^\s\"']*\?ref=\$\{?([A-Za-z_]\w*)", step)
        self.assertTrue(variables, "the script and the listing are not read at a ref")
        for variable in variables:
            self.assertNotIn(variable, ("BASE", "BASE_REF", "CI_REF", "SCRIPT_REF"))
        self.assertNotRegex(step, r"ref=\$\{?BASE\b")
        self.assertNotRegex(step, r"ref=(refs/heads/)?\$\{?BASE")
        self.assertNotIn("2>/dev/null ||", step)
        self.assertNotRegex(step, r"\|\|\s*(true|:)\b")


class QualityTests(TrustedMixin, unittest.TestCase):
    def setUp(self):
        self.text = read("quality.yml")
        self.jobs = jobs(self.text)
        self.raw_jobs = jobs(raw("quality.yml"))  # comments kept: for the steps' ids, conditions and env

    def self_hosted(self):
        return {name: body for name, body in self.jobs.items() if "self-hosted" in body}

    def mac_steps(self):
        return steps(self.raw_jobs["mac-test"])

    def trusted_step(self):
        return by_id(self.mac_steps(), "trusted")

    def events(self):
        return ["pull_request"]

    def test_self_hosted_jobs_use_actions_checkout_only_to_bootstrap(self):
        hosted = self.self_hosted()
        self.assertTrue(hosted)
        for name, body in hosted.items():
            self.assertEqual(len(re.findall(r"uses: *actions/checkout", body)), 1, name)
            self.assertEqual(step_uses(by_id(steps(self.raw_jobs[name]), "bootstrap")), "actions/checkout@v5", name)
            self.assertIn(CHECKOUT, body, name)

    def test_one_self_hosted_job_with_one_checkout_path_and_one_bootstrap(self):
        hosted = self.self_hosted()
        self.assertEqual(list(hosted), ["mac-test"])
        ids = [step_id(x) for x in self.mac_steps()]
        for ident in ("trusted", "checkout", "bootstrap", "bootstrap-clean"):
            self.assertEqual(ids.count(ident), 1, ident)
        self.assertEqual(ids.index("trusted") + 1, ids.index("checkout"))
        self.assertLess(ids.index("checkout"), ids.index("bootstrap"))
        self.assertLess(ids.index("bootstrap"), ids.index("bootstrap-clean"))
        self.assertEqual(len([x for x in self.mac_steps() if re.search(r"(?m)^\s*bash +\"?\$\{?(script|RUNNER_TEMP)", run_script(x))]), 1)
        self.assertIn("xcode-27", self.jobs["repro-check"])
        self.assertIn("xcode-27", self.jobs["update-test"])

    def test_the_checkout_runs_when_the_script_is_present_and_the_bootstrap_when_it_is_absent(self):
        self.assertEqual(condition(by_id(self.mac_steps(), "checkout")), "steps.trusted.outputs.script == 'present'")
        bootstrap = by_id(self.mac_steps(), "bootstrap")
        self.assertEqual(condition(bootstrap), "steps.trusted.outputs.script == 'absent'")
        self.assertEqual(step_uses(bootstrap), "actions/checkout@v5")
        with_ = step_with(bootstrap)
        self.assertEqual(with_.get("persist-credentials"), "false")
        self.assertEqual(with_.get("clean"), "false")
        self.assertEqual(with_.get("fetch-depth"), "0")
        self.assertNotIn("token", with_)
        self.assertNotIn("github.token", "".join(with_.values()))

    def test_bootstrap_clean_follows_a_successful_bootstrap_and_cleans_but_keeps_build(self):
        step = by_id(self.mac_steps(), "bootstrap-clean")
        self.assertEqual(condition(step), "steps.bootstrap.outcome == 'success'")
        self.assertIn("git clean -ffdx -e .build/", run_script(step))
        self.assertIsNone(step_uses(step))
        self.assertNotIn("TOKEN", step)

    def test_bootstrap_clean_removes_untracked_files_except_build(self):
        tmp = Path(tempfile.mkdtemp(prefix="ci-clean."))
        self.addCleanup(shutil.rmtree, tmp, True)
        run = lambda *a: subprocess.run(a, cwd=tmp, env=dict(os.environ, **GIT_ENV), check=True, capture_output=True)
        run("git", "init", "-q")
        (tmp / ".build").mkdir()
        (tmp / ".build" / "keep").write_text("k")
        (tmp / "stray").write_text("s")
        (tmp / "dir").mkdir()
        (tmp / "dir" / "stray").write_text("s")
        ran = bash(run_script(by_id(self.mac_steps(), "bootstrap-clean")), {}, cwd=tmp)
        self.assertEqual(ran.returncode, 0, ran.stderr)
        self.assertTrue((tmp / ".build" / "keep").exists())
        self.assertFalse((tmp / "stray").exists())
        self.assertFalse((tmp / "dir").exists())

    def test_trusted_reads_the_base_of_a_pr_or_a_manual_run(self):
        self.assertEqual(step_env(self.trusted_step()).get("BASE"), "${{ github.base_ref || inputs.base }}".strip("\"'"))

    def test_a_manual_runs_bad_base_fails_before_any_gh_call(self):
        for base in ("release-preview/topic", "-x", "release-preview", "release-0.7.9/x", "release-", "mainline2",
                     "release-1..2", "feature-x"):
            with self.subTest(base=base):
                ran, calls = self.run_trusted(event="workflow_dispatch", base=base)
                self.assertNotEqual(ran.returncode, 0, ran.stdout + ran.stderr)
                self.assertIn("::error::", ran.stdout + ran.stderr)
                self.assertEqual(calls, [])
                self.assertNotIn("script", self.out)

    def test_a_manual_runs_good_base_still_pins_the_pushed_sha_without_a_branch_lookup(self):
        for base in ("release-0.7.9", "mainline", ""):
            with self.subTest(base=base):
                ran, calls = self.run_trusted(event="workflow_dispatch", base=base)
                self.assertEqual(ran.returncode, 0, ran.stdout + ran.stderr)
                self.assertEqual(self.out.get("sha"), PUSHED)
                self.assertEqual(self.out.get("script"), "present")
                self.assertEqual([c for c in calls if "contents/" not in c], [])
                for call in calls:
                    self.assertIn(f"ref={PUSHED}", call)
                    self.assertNotIn("git/ref", call)

    def test_trusted_for_a_push_pins_the_pushed_sha_and_asks_the_api_about_no_branch(self):
        step = self.trusted_step()
        self.assertIn("github.sha", step_env(step).get("PUSHED_SHA", ""))
        for event in ("push", "workflow_dispatch"):
            for base in ("", "mainline"):
                with self.subTest(event=event, base=base):
                    ran, calls = self.run_trusted(event=event, base=base)
                    if event == "push" and base == "":
                        self.assertEqual(ran.returncode, 0, ran.stdout + ran.stderr)
                        self.assertEqual(self.out.get("sha"), PUSHED)
                        self.assertEqual(self.out.get("script"), "present")
                        reads = [c for c in calls if "contents/" in c]
                        self.assertEqual(len(reads), 2, calls)
                        for call in reads:
                            self.assertIn(f"ref={PUSHED}", call)
                        self.assertEqual([c for c in calls if "contents/" not in c], [])
                        self.assertEqual(self.script_path.read_text(), STUB_SCRIPT)
                    if ran.returncode == 0:
                        self.assertRegex(self.out.get("sha", ""), r"^[0-9a-f]{40}$")
                        for call in calls:
                            self.assertNotRegex(call, r"ref=(mainline|release-)")

    def test_trusted_for_a_push_without_the_script_is_absent(self):
        ran, calls = self.run_trusted(event="push", base="", listing="Makefile")
        self.assertEqual(ran.returncode, 0, ran.stdout + ran.stderr)
        self.assertEqual(self.out.get("script"), "absent")
        self.assertEqual(self.out.get("sha"), PUSHED)
        self.assertIn("bootstrap", ran.stdout + ran.stderr)

    def test_github_hosted_jobs_keep_actions_checkout(self):
        for name in ("lint", "changes", "follow-up-check"):
            self.assertIn("actions/checkout", self.jobs[name], name)

    def test_checkout_gets_the_token_ref_and_base_by_env_and_never_persists_it(self):
        mac = self.jobs["mac-test"]
        checkout = by_id(steps(mac), "checkout")
        for name in ("CI_REPO", "CI_REF", "CI_TOKEN"):
            self.assertIn(name, checkout)
        self.assertNotIn("git config", checkout)
        self.assertRegex(checkout, r"bash \"\$RUNNER_TEMP/ci-checkout\.sh\"")
        self.assertNotIn("gh api", checkout)
        self.assertNotIn("x-access-token", mac)
        self.assertNotIn("git submodule", mac)

    def test_make_test_mac_comes_after_the_checkout(self):
        mac = self.jobs["mac-test"]
        self.assertIn("make test-mac", mac)
        position = lambda needle: mac.index(needle)
        self.assertLess(position(CHECKOUT), position("make test-mac"))

    def test_repro_check_needs_follow_up_check_and_not_a_draft_and_runs_whatever_mac_test_says(self):
        job = self.jobs["repro-check"]
        condition = re.search(r"(?m)^    if:(.*)$", job).group(1)
        self.assertIn("!cancelled()", condition)
        self.assertIn("needs.follow-up-check.outputs.repro == 'true'", condition)
        self.assertIn("!github.event.pull_request.draft", condition)
        self.assertIn("needs.follow-up-check.outputs.draft != 'true'", condition)
        self.assertEqual(re.search(r"(?m)^    needs:(.*)$", job).group(1).strip(), "follow-up-check")

    def test_the_jobs_moved_to_github_only_read_and_keep_no_token(self):
        for name in ("update-test", "repro-check"):
            with self.subTest(job=name):
                job = self.raw_jobs[name]
                self.assertEqual(job_permissions(job), {"contents": "read"})
                self.assertNotIn("github.token", job)
                self.assertNotIn("secrets.", job)
                self.assertIn("persist-credentials: false", job)
                self.assertNotIn("continue-on-error", job)

    BASES = {"mainline": True, "release-0.8": True, "release-0.8.1": True, "release-experimental": False,
             "release-0.8.1/x": False, "release-": False, "main": False, "": False}

    def test_the_gate_fails_for_any_other_base_whatever_ran(self):
        """BASE is the pull request's (or a manual run's input), PR_BASE the pull request's that a manual run found."""
        self.assertRegex(self.text, r"(?m)^  BASE: \$\{\{ github\.base_ref \|\| inputs\.base \}\}")
        script = run_script(next(x for x in steps(self.raw_jobs["gate"])))
        docs_only = dict(MAC="skipped", NEEDS_MAC="false")
        for base, good in self.BASES.items():
            for given in (dict(BASE=base, PR_BASE=""), dict(BASE="", PR_BASE=base), dict(BASE=base, PR_BASE=base)):
                for scope in ({}, docs_only):
                    with self.subTest(given=given, scope=scope):
                        ran = bash(script, self.gate_env(**given, **scope))
                        self.assertEqual(ran.returncode == 0, good or base == "", ran.stdout + ran.stderr)

    def test_the_gate_fails_for_a_found_pull_request_whose_base_is_not_known(self):
        script = run_script(next(x for x in steps(self.raw_jobs["gate"])))
        for number, base, good in (("12", "", False), ("12", "release-0.8.1", True), ("", "", True)):
            with self.subTest(number=number, base=base):
                ran = bash(script, self.gate_env(PR_NUMBER=number, PR_BASE=base, MAC="skipped", NEEDS_MAC="false"))
                self.assertEqual(ran.returncode == 0, good, ran.stdout + ran.stderr)

    def test_the_gate_fails_when_the_pull_request_got_another_base_since(self):
        script = run_script(next(x for x in steps(self.raw_jobs["gate"])))
        for now, good in (("release-0.8.1", True), ("mainline", False)):
            with self.subTest(now=now):
                ran = bash(script, self.gate_env(BASE="release-0.8.1", PR_NUMBER="12", PR_BASE=now))
                self.assertEqual(ran.returncode == 0, good, ran.stdout + ran.stderr)

    def test_the_reproduction_fetches_the_dependencies_again_only_for_other_pins(self):
        for pin, moved, again in (("1", None, False), ("2", None, True), ("2", "2", True), ("1", "2", False)):
            with self.subTest(pin=pin, moved=moved):
                ran, log, _, _, _ = self.reproduction(head_pin=pin, moved_pin=moved)
                self.assertEqual(ran.returncode, 0, ran.stdout + ran.stderr)
                wanted = 'rm -rf "$ALLINONEIME_THIRDPARTY" && make deps' if again else "make deps"
                self.assertTrue(log.rstrip("\n").endswith(f"--prepare {wanted}"), log)

    def test_the_reproduction_refuses_another_base(self):
        ran, log, _, _, _ = self.reproduction(base_name="release-experimental")
        self.assertNotEqual(ran.returncode, 0)
        self.assertIsNone(log)

    def reproduction(self, status="0", checker="base checker", base_name="release-0.7.9", head_pin="1", moved_pin=None):
        """repro-check's step in a checkout whose head changed the checker: what python3 was run with, and on what."""
        tmp = Path(tempfile.mkdtemp(prefix="ci-repro."))
        self.addCleanup(shutil.rmtree, tmp, True)
        work, tools, runner = tmp / "work", tmp / "bin", tmp / "runner"
        for folder in (work / "Scripts", tools, runner):
            folder.mkdir(parents=True)

        def git(*args):
            return subprocess.run(["git", *args], cwd=work, env=dict(os.environ, **GIT_ENV), check=True,
                                  capture_output=True, text=True).stdout.strip()

        git("init", "-q")
        (work / "Scripts/check-pr-rules.py").write_text(checker)
        (work / "Makefile").write_text("PACK_VERSION := 1\n")
        git("add", "-A")
        git("commit", "-q", "-m", "base")
        base = git("rev-parse", "HEAD")
        git("update-ref", f"refs/remotes/origin/{base_name}", base)
        (work / "Scripts/check-pr-rules.py").write_text("the PR's checker")
        (work / "Makefile").write_text(f"PACK_VERSION := {head_pin}\n")
        git("commit", "-qam", "head")
        head = git("rev-parse", "HEAD")
        git("tag", f"origin/{base_name}", head)
        if moved_pin:
            git("checkout", "-q", "-b", "moved", base)
            (work / "Makefile").write_text(f"PACK_VERSION := {moved_pin}\n")
            git("commit", "-qam", "the base moved on")
            git("update-ref", f"refs/remotes/origin/{base_name}", "HEAD")
        (tools / "python3").write_text('#!/bin/sh\nprintf "%s\\n" "$*" > "$STUB_LOG"\nexit "$STUB_STATUS"\n')
        (tools / "python3").chmod(0o755)
        step, = [x for x in steps(self.raw_jobs["repro-check"]) if "repro --base" in x]
        ran = bash(run_script(step), dict(PR_BASE=base_name, HEAD_SHA=head, REPRO_TESTS="A/one, B/two",
                                          RUNNER_TEMP=str(runner), STUB_LOG=str(tmp / "log"), STUB_STATUS=status),
                   cwd=work, path=str(tools))
        log = (tmp / "log").read_text() if (tmp / "log").exists() else None
        return ran, log, base, head, runner

    def test_the_reproduction_runs_with_the_bases_checker_and_its_failure_fails_the_job(self):
        for status in ("0", "1"):
            with self.subTest(status=status):
                ran, log, base, head, runner = self.reproduction(status)
                self.assertEqual(ran.returncode == 0, status == "0", ran.stdout + ran.stderr)
                self.assertIn(f"-I -B {runner}/check-pr-rules.py repro --base {base} --head {head} --tests A/one, B/two ", log)
                self.assertEqual((runner / "check-pr-rules.py").read_text(), "base checker")

    def test_the_updaters_job_runs_make_update_test_and_its_failure_fails_the_job(self):
        step, = [x for x in steps(self.raw_jobs["update-test"]) if "make update-test" in x]
        for status in ("0", "2"):
            with self.subTest(status=status), tempfile.TemporaryDirectory(prefix="ci-update.") as folder:
                make, log = Path(folder, "make"), Path(folder, "log")
                make.write_text(STUB_MAKE)
                make.chmod(0o755)
                ran = bash(run_script(step), dict(STUB_LOG=str(log), STUB_STATUS=status, STUB_HELD="", TEST_SKIP=""),
                           cwd=folder, path=folder)
                self.assertEqual(ran.returncode, int(status), ran.stdout + ran.stderr)
                self.assertEqual(log.read_text().splitlines(), ["make update-test held=no skip="])

    def test_an_empty_checker_on_the_base_fails_the_reproduction(self):
        ran, log, _, _, _ = self.reproduction(checker="")
        self.assertNotEqual(ran.returncode, 0)
        self.assertIsNone(log)

    def test_mac_job_name_and_draft_rule_stay(self):
        mac = self.jobs["mac-test"]
        self.assertIn('name: "Quality gate: mac-test"', mac)
        self.assertIn("[self-hosted, macmini-ci]", mac)
        self.assertIn("!github.event.pull_request.draft", mac)
        self.assertIn("needs.changes.outputs.mac == 'true'", mac)

    def test_triggers_still_include_the_pr_events_the_gate_needs(self):
        head = trigger_section(self.text)
        for action in ("opened", "synchronize", "reopened", "ready_for_review"):
            self.assertIn(action, head)

    def test_the_gate_needs_lint_changes_follow_up_check_and_mac(self):
        gate = self.jobs["gate"]
        needs = re.search(r"(?m)^    needs:\s*\[(.*?)\]", gate)
        self.assertIsNotNone(needs)
        listed = [n.strip() for n in needs.group(1).split(",")]
        for name in ("lint", "changes", "follow-up-check", "mac-test", "update-test", "repro-check"):
            self.assertIn(name, listed)
        self.assertIn('name: Quality gate', gate)
        self.assertIn("always()", gate)
        for variable in ("LINT", "CHANGES", "FOLLOW_UP", "MAC", "UPDATE", "REPRO"):
            self.assertIn(variable, gate)
        self.assertIn("passed", gate)

    # R1, R4: mac-test no longer reviews, and its token only reads.
    def test_mac_test_has_a_read_only_token(self):
        mac = self.jobs["mac-test"]
        self.assertEqual(job_permissions(self.raw_jobs["mac-test"]), {"contents": "read"})
        for word in ("statuses", "pull-requests", "issues:", "write"):
            self.assertNotIn(word, mac.split("\n    steps:\n", 1)[0])

    def test_mac_test_runs_no_review(self):
        mac = self.jobs["mac-test"]
        for word in ("review.py", "REVIEW_STARTED", "review.rc", "review.log", "review-tree", "git worktree"):
            self.assertNotIn(word, mac)
        for step in steps(mac):
            self.assertNotRegex(step.split("\n", 1)[0].lower(), r"review", step.split("\n", 1)[0])
        self.assertNotRegex(mac, r"(?m)^\s*\)\s*>\s*/dev/null.*&\s*$")  # no background job

    def test_mac_test_names_no_pr_branch_token_write_scope_anywhere(self):
        self.assertNotRegex(self.jobs["mac-test"], r"(?m)^\s+(statuses|pull-requests):\s*write")

    # R4, R2: the checkout script is read from a ref the PR doesn't control, and nothing falls back to the workspace.
    def test_trusted_resolves_the_base_for_prs_and_pins_the_pushed_ref_for_pushes(self):
        step = self.trusted_step()
        env = step_env(step)
        self.assertIn("pull_request", run_script(step))
        for name in ("EVENT", "CI_REPO", "BASE", "PUSHED_SHA", "GH_TOKEN"):
            self.assertIn(name, env)
        for name, value in env.items():
            for forbidden in ("pull_request.head", "refs/pull", "/merge", "head.sha", "head.ref"):
                self.assertNotIn(forbidden, value, name)
        self.assertNotIn("CI_REF", env)

    def test_no_workspace_fallback_for_the_checkout_script(self):
        for name, text in (("quality.yml", self.text), ("review.yml", read("review.yml"))):
            job = jobs(text).get("mac-test") or jobs(text).get("review") or ""
            for step in steps(job):
                if CHECKOUT not in step and step_id(step) != "checkout":
                    continue
                self.assertNotRegex(step, r"\|\|\s*cp\b", name)
                self.assertNotRegex(step, r"\bcp\s+\S*Scripts/", name)
                self.assertNotRegex(step, r"2>\s*/dev/null\s*\|\|", name)
                self.assertNotRegex(step, r"(?m)\b(bash|sh|source)\s+\"?(\./)?Scripts/", name)
                self.assertNotRegex(step, r"(?m)^\s*\.?/?\.?/?Scripts/ci-checkout\.sh", name)
                self.assertNotRegex(step, r"(?m)^\s*\. +\"?(\./)?Scripts/", name)
            running = by_id(steps(jobs(raw(name))[next(k for k in jobs(raw(name)) if k in ("mac-test", "review"))]), "checkout")
            self.assertRegex(code(running), r"(?m)bash \"?\$\{?(script|RUNNER_TEMP)", name)  # the downloaded copy runs

    # R6: the scope step and the gate.
    def scope_step(self):
        step, = [x for x in steps(self.raw_jobs["changes"]) if step_id(x) == "scope"]
        return step

    def test_the_scope_step_pipes_with_pipefail(self):
        script = run_script(self.scope_step())
        self.assertIn("test-scope.sh", script)
        self.assertRegex(script, r"(?m)^\s*set\s+(-[a-z]*\s+)*-o\s+pipefail\b|^\s*set\s+-[a-z]*o\s+pipefail")
        self.assertLess(script.index("pipefail"), script.index("test-scope.sh"))

    def scope(self, scope_script, event="pull_request", ref_name="9/merge"):
        tmp = Path(tempfile.mkdtemp(prefix="ci-scope."))
        self.addCleanup(shutil.rmtree, tmp, True)
        repo = tmp / "repo"
        (repo / "Scripts").mkdir(parents=True)
        env = dict(GIT_ENV)
        run = lambda *args: subprocess.run(args, cwd=repo, env=dict(os.environ, **env), check=True,
                                           capture_output=True, text=True)
        run("git", "init", "-q", "-b", "work")
        (repo / "Scripts" / "test-scope.sh").write_text(scope_script)
        (repo / "Scripts" / "test-scope.sh").chmod(0o755)
        (repo / "a.txt").write_text("a\n")
        run("git", "add", "-A")
        run("git", "commit", "-q", "-m", "base")
        run("git", "update-ref", "refs/remotes/origin/mainline", "HEAD")
        (repo / "b.txt").write_text("b\n")
        run("git", "add", "-A")
        run("git", "commit", "-q", "-m", "change")
        (tmp / "runner").mkdir()
        output = tmp / "output"
        output.write_text("")
        ran = bash(run_script(self.scope_step()), dict(BASE="mainline" if event != "push" else "", GITHUB_EVENT_NAME=event,
                                                     GITHUB_REF_NAME=ref_name, GITHUB_OUTPUT=str(output),
                                                     RUNNER_TEMP=str(tmp / "runner")), cwd=repo)
        return ran, output.read_text()

    def test_the_scope_step_passes_a_valid_scope_through(self):
        for mac, update in (("true", "false"), ("false", "false"), ("true", "true"), ("false", "true")):
            with self.subTest(mac=mac, update=update):
                ran, output = self.scope(f"#!/bin/sh\ncat > /dev/null\nprintf 'mac={mac}\\nupdate={update}\\n'\n")
                self.assertEqual(ran.returncode, 0, ran.stderr)
                self.assertIn(f"mac={mac}", output.split())
                self.assertIn(f"update={update}", output.split())

    def test_the_scope_step_fails_when_test_scope_fails_or_prints_no_valid_scope(self):
        cases = {
            "exit 1, nothing printed": "#!/bin/sh\ncat > /dev/null\nexit 1\n",
            "exit 1 after a valid scope": "#!/bin/sh\ncat > /dev/null\nprintf 'mac=true\\nupdate=false\\n'\nexit 1\n",
            "mac=maybe": "#!/bin/sh\ncat > /dev/null\nprintf 'mac=maybe\\nupdate=false\\n'\n",
            "update=maybe": "#!/bin/sh\ncat > /dev/null\nprintf 'mac=true\\nupdate=maybe\\n'\n",
            "mac empty": "#!/bin/sh\ncat > /dev/null\nprintf 'mac=\\nupdate=false\\n'\n",
            "mac only": "#!/bin/sh\ncat > /dev/null\nprintf 'mac=true\\n'\n",
            "update only": "#!/bin/sh\ncat > /dev/null\nprintf 'update=false\\n'\n",
            "nothing": "#!/bin/sh\ncat > /dev/null\n",
            "TRUE": "#!/bin/sh\ncat > /dev/null\nprintf 'mac=TRUE\\nupdate=false\\n'\n",
        }
        for label, script in cases.items():
            with self.subTest(label):
                ran, _ = self.scope(script)
                self.assertNotEqual(ran.returncode, 0, ran.stdout + ran.stderr)

    def test_the_scope_step_for_a_push_still_runs_everything(self):
        failing = "#!/bin/sh\nexit 1\n"  # a push never asks test-scope.sh
        ran, output = self.scope(failing, event="push", ref_name="release-0.7.9")
        self.assertEqual(ran.returncode, 0, ran.stderr)
        self.assertEqual(output.split(), ["mac=true", "update=true"])
        ran, output = self.scope(failing, event="push", ref_name="mainline")
        self.assertEqual(output.split(), ["mac=true", "update=false"])

    def gate_env(self, **given):
        case = dict(FORK="false", CHANGES="success", LINT="success", MAC="success", NEEDS_MAC="true",
                    NEEDS_UPDATE="false", UPDATE="skipped", DRAFT="false", FOLLOW_UP="success", REPRO="skipped",
                    NEEDS_REPRO="false")
        case.update(given)
        return case

    def test_the_gate_fails_on_an_unknown_scope_and_passes_on_a_known_one(self):
        self.assertEqual(len(steps(self.jobs["gate"])), 1)
        script = run_script(next(x for x in steps(self.raw_jobs["gate"])))
        self.assertTrue(script)
        for given in ({}, {"NEEDS_UPDATE": "true", "UPDATE": "success"}, {"MAC": "skipped", "NEEDS_MAC": "false"}):
            with self.subTest(good=given):
                ran = bash(script, self.gate_env(**given))
                self.assertEqual(ran.returncode, 0, ran.stdout + ran.stderr)
        for name in ("NEEDS_MAC", "NEEDS_UPDATE"):
            for bad in ("", "maybe", "True", "1", "true false"):
                for given in ({}, {"MAC": "skipped"}):
                    with self.subTest(bad=name, value=bad, given=given):
                        ran = bash(script, self.gate_env(**{name: bad}, **given))
                        self.assertNotEqual(ran.returncode, 0, ran.stdout + ran.stderr)
        for given in ({"MAC": "failure"}, {"LINT": "failure"}, {"CHANGES": "failure"}, {"FOLLOW_UP": "failure"},
                      {"FORK": "true"}, {"MAC": "skipped"}, {"REPRO": "failure", "NEEDS_REPRO": "true"},
                      {"REPRO": "skipped", "NEEDS_REPRO": "true"}, {"UPDATE": "failure", "NEEDS_UPDATE": "true"},
                      {"UPDATE": "cancelled", "NEEDS_UPDATE": "true"}, {"UPDATE": "skipped", "NEEDS_UPDATE": "true"}):
            with self.subTest(bad=given):
                self.assertNotEqual(bash(script, self.gate_env(**given)).returncode, 0)

    def test_the_gate_fails_for_no_mac_tests_with_the_updaters_test_needed(self):
        """N3: what the updater's test covers always needs the Mac tests: a scope with mac=false and update=true is
        inconsistent, so the gate fails whatever the jobs' results say."""
        script = run_script(next(x for x in steps(self.raw_jobs["gate"])))
        for mac in ("skipped", "success"):
            with self.subTest(mac=mac):
                ran = bash(script, self.gate_env(MAC=mac, NEEDS_MAC="false", NEEDS_UPDATE="true"))
                self.assertNotEqual(ran.returncode, 0, ran.stdout + ran.stderr)
                self.assertIn("::error::", ran.stdout + ran.stderr)
        # the other combinations are as before
        for needs, update in (("true", "true"), ("true", "false"), ("false", "false")):
            with self.subTest(needs=needs, update=update):
                mac = "skipped" if needs == "false" else "success"
                ran = bash(script, self.gate_env(MAC=mac, NEEDS_MAC=needs, NEEDS_UPDATE=update,
                                                  UPDATE="success" if update == "true" else "skipped"))
                self.assertEqual(ran.returncode, 0, ran.stdout + ran.stderr)


class ReleasePartsTests(unittest.TestCase):
    """What the release pipeline builds, on its image and Xcode; it warns, and never turns the gate or the run red."""

    def setUp(self):
        self.jobs = jobs(read("quality.yml"))
        self.job = self.jobs["release-parts"]
        self.head = self.job.split("\n    steps:\n", 1)[0]
        self.steps = steps(jobs(raw("quality.yml"))["release-parts"])

    def test_it_runs_when_the_apps_build_changed_and_on_a_push_to_a_release_branch(self):
        self.assertRegex(self.head, r"(?m)^    needs: changes$")
        self.assertRegex(self.head, r"(?m)^    if: needs\.changes\.outputs\.update == 'true'$")

    def test_it_uses_the_pipelines_image_and_xcode(self):
        self.assertRegex(self.head, r"(?m)^    runs-on: xcode-27$")
        self.assertRegex(self.head, r"(?m)^      DEVELOPER_DIR: /Applications/Xcode_27\.1\.app/Contents/Developer$")

    def test_it_only_warns(self):
        self.assertRegex(self.head, r"(?m)^    continue-on-error: true$")
        self.assertNotIn("release-parts", self.jobs["gate"])
        self.assertEqual(step_if(self.steps[-1]), "failure()")
        self.assertIn("::warning::", run_script(self.steps[-1]))
        for name, job in self.jobs.items():
            if name != "release-parts":
                self.assertNotIn("continue-on-error", job, name)

    def test_its_steps_end_before_the_job_does(self):
        limit, = re.findall(r"(?m)^    timeout-minutes: (\d+)$", self.head)
        self.assertLess(sum(map(int, re.findall(r"(?m)^        timeout-minutes: (\d+)$", self.job))), int(limit))

    def test_it_only_reads_and_has_no_secret(self):
        self.assertEqual(job_permissions(jobs(raw("quality.yml"))["release-parts"]), {"contents": "read"})
        for word in ("secrets.", "TOKEN", "github.token"):
            self.assertNotIn(word, self.job)
        self.assertEqual(re.findall(r"uses: *(\S+)", self.job), ["actions/checkout@v5", "actions/upload-artifact@v4"])
        self.assertIn("persist-credentials: false", self.job)

    def test_it_keeps_the_symbols_of_a_build_in_the_pipelines_folder(self):
        script = run_script(next(step for step in self.steps if "GITHUB_ENV" in step))
        with tempfile.TemporaryDirectory() as work:
            checkout, env = Path(work) / "App/App", Path(work) / "env"
            checkout.mkdir(parents=True)
            (checkout / "Package.swift").write_text("app")
            ran = bash(f'cd "$GITHUB_WORKSPACE"\n{script}', dict(GITHUB_WORKSPACE=str(checkout), GITHUB_ENV=str(env)))
            self.assertEqual(ran.returncode, 0, ran.stderr)
            folder = Path(work) / "AllInOneIME-release/AllInOneIME-release/app"
            self.assertEqual(env.read_text(), f"APP_DIR={folder}\n")
            self.assertEqual((folder / "Package.swift").read_text(), "app")
        for command in ("swift package resolve", "make deps", "make release-parts"):
            step = next(step for step in self.steps if run_script(step).strip().startswith(command))
            self.assertIn("working-directory: ${{ env.APP_DIR }}", step)
        shown = next(step for step in self.steps if "Scripts/code-hashes.py" in run_script(step))
        self.assertIn('"$RUNNER_TEMP/parts"', run_script(shown))
        kept = next(step for step in self.steps if "upload-artifact" in step)
        self.assertIn("path: ${{ env.APP_DIR }}/build/AllInOneIME-*-symbols.zip", kept)
        self.assertIn("if-no-files-found: error", kept)
        self.assertIn("retention-days: 90", kept)

    def test_it_builds_the_parts_in_a_new_folder_and_checks_them(self):
        ran = [run_script(step).strip() for step in self.steps]
        order = ["swift package resolve --force-resolved-versions", "make deps",
                 'make release-parts PARTS_DIR="$RUNNER_TEMP/parts"',
                 'Scripts/check-release-parts.sh "$RUNNER_TEMP/parts"']
        self.assertEqual([script for script in ran if script in order], order)

    def test_an_image_without_that_xcode_fails(self):
        script = run_script(next(step for step in self.steps if "xcodebuild" in step))
        ran = bash(script, dict(DEVELOPER_DIR="/nonexistent/Developer"))
        self.assertNotEqual(ran.returncode, 0)
        self.assertIn("::error::", ran.stdout)


class ReviewTests(TrustedMixin, unittest.TestCase):
    def setUp(self):
        self.text = read("review.yml")
        self.raw = raw("review.yml")
        self.job = jobs(self.text)["review"]
        self.steps = steps(self.job)
        self.raw_steps = steps(jobs(self.raw)["review"])

    def trusted_step(self):
        return by_id(self.raw_steps, "trusted")

    def events(self):
        return ["pull_request", "workflow_dispatch"]

    def test_the_trusted_step_follows_the_validation_and_precedes_the_checkout(self):
        ids = [step_id(x) for x in self.raw_steps]
        self.assertEqual(ids[:2], ["validate", "trusted"])
        for ident in ("checkout", "bootstrap", "bootstrap-clean"):
            self.assertEqual(ids.count(ident), 1, ident)
        self.assertLess(ids.index("trusted"), ids.index("checkout"))
        self.assertLess(ids.index("checkout"), ids.index("bootstrap"))
        self.assertLess(ids.index("bootstrap"), ids.index("bootstrap-clean"))
        review = [i for i, x in enumerate(self.raw_steps) if "review.py" in x and "python3" in x]
        self.assertEqual(len(review), 1)
        self.assertLess(ids.index("bootstrap-clean"), review[0])
        self.assertEqual(step_if(self.trusted_step()), "")  # for both events

    def test_trusted_takes_the_base_of_a_manual_run_from_the_validation(self):
        base = step_env(self.trusted_step())["BASE"]
        self.assertIn("github.base_ref", base)
        self.assertIn("steps.validate.outputs.base", base)

    def test_the_checkout_runs_when_the_script_is_present_and_the_bootstrap_when_it_is_absent(self):
        self.assertEqual(condition(by_id(self.raw_steps, "checkout")), "steps.trusted.outputs.script == 'present'")
        bootstrap = by_id(self.raw_steps, "bootstrap")
        self.assertEqual(condition(bootstrap), "steps.trusted.outputs.script == 'absent'")
        self.assertEqual(step_uses(bootstrap), "actions/checkout@v5")
        with_ = step_with(bootstrap)
        self.assertEqual(with_.get("persist-credentials"), "false")
        self.assertEqual(with_.get("clean"), "false")
        self.assertEqual(with_.get("fetch-depth"), "0")
        self.assertNotIn("token", with_)
        # a manual run reviews the PR's head, as the checkout script does
        ref = with_.get("ref", "")
        self.assertRegex(ref, r"refs/pull/\{0\}/head")
        self.assertIn("inputs.pr", ref)
        self.assertNotIn("/merge", ref)

    def test_bootstrap_clean_follows_a_successful_bootstrap_and_keeps_build(self):
        step = by_id(self.raw_steps, "bootstrap-clean")
        self.assertEqual(condition(step), "steps.bootstrap.outcome == 'success'")
        self.assertIn("git clean -ffdx -e .build/", run_script(step))
        self.assertIsNone(step_uses(step))

    def test_actions_checkout_is_only_the_bootstrap(self):
        self.assertEqual([step_id(x) for x in self.raw_steps if re.search(r"uses: *actions/checkout", code(x))], ["bootstrap"])
        self.assertEqual(len(re.findall(r"uses: *actions/checkout", self.text)), 1)

    # R1: its own workflow, on the PR events and by hand, one concurrency group per PR.
    def test_triggers_are_the_pr_events_and_a_manual_dispatch(self):
        head = trigger_section(self.text)
        block = re.search(r"(?ms)^  pull_request:\n(.*?)(?=^  \S|\Z)", head)
        self.assertIsNotNone(block, "no pull_request trigger")
        types = re.search(r"types:\s*\[(.*?)\]", block.group(1))
        self.assertIsNotNone(types)
        self.assertEqual(sorted(t.strip(" \"'") for t in types.group(1).split(",")),
                         ["opened", "ready_for_review", "reopened", "synchronize"])
        branches = re.search(r"branches:\s*\[(.*?)\]", block.group(1))
        self.assertIsNotNone(branches)
        self.assertEqual(sorted(b.strip(" \"'") for b in branches.group(1).split(",")), ["mainline", "release-*"])
        self.assertRegex(head, r"(?m)^  workflow_dispatch:")
        self.assertRegex(head, r"(?ms)workflow_dispatch:\n\s+inputs:\n\s+pr:\n(\s+.*\n)*?\s+required: true")
        self.assertNotIn("pull_request_target", head)
        self.assertNotRegex(head, r"(?m)^  (push|schedule|issue_comment|workflow_run):")

    def test_one_concurrency_group_per_pr_for_both_triggers(self):
        group = re.search(r"(?m)^concurrency:\n(?:  .*\n)*?  group: (.*)$", self.text).group(1)
        self.assertIn("review-", group)
        self.assertIn("github.event.pull_request.number", group)
        self.assertIn("inputs.pr", group)
        self.assertIn("||", group)
        self.assertRegex(self.text, r"(?m)^  cancel-in-progress: true")

    def test_runs_on_the_mac_mini_and_uses_actions_checkout_only_to_bootstrap(self):
        self.assertIn("self-hosted", self.job)
        self.assertIn("macmini-light", self.job)
        self.assertNotIn("git submodule", self.text)
        self.assertEqual(len([x for x in self.steps if CHECKOUT in x]), 1)  # the trusted step reads it
        self.assertEqual(len([x for x in self.steps if re.search(r"(?m)^\s*bash +\"?\$\{?(script|RUNNER_TEMP)", run_script(x))]), 1)

    def test_the_job_keeps_the_same_repo_and_draft_rules_for_prs(self):
        condition = re.search(r"(?m)^    if: *(.*)$", self.job).group(1)
        self.assertIn("!github.event.pull_request.draft", condition)
        self.assertIn("github.event.pull_request.head.repo.full_name == github.repository", condition)
        self.assertIn("workflow_dispatch", condition)  # a dispatch has no PR in its event: step one validates it

    # R2: the scripts that run come from the base branch, pinned to the SHA the trusted step resolved.
    def test_the_scripts_are_read_at_the_pinned_base_sha(self):
        trusted = code(self.trusted_step())
        self.assertRegex(trusted, r"contents/Scripts/ci-checkout\.sh\?ref=\$\{?\w+")
        review = by_id(self.raw_steps, "checkout")
        self.assertNotIn("contents/", code(review))  # the checkout step runs what trusted downloaded
        env = step_env(review)
        self.assertEqual(env["CI_REF"].count("github.sha"), 1)

    def test_no_pr_code_runs_and_nothing_falls_back_to_the_workspace(self):
        for step in self.steps:
            self.assertNotRegex(step, r"\|\|\s*cp\b")
            self.assertNotRegex(step, r"(?m)\bcp\s+\S*(Scripts|\.github)/")
            self.assertNotRegex(step, r"(?m)\b(bash|sh|source)\s+\"?(\./)?(Scripts|\.github)/")
            self.assertNotRegex(step, r"(?m)\bpython3?\s+(-\w+\s+)*\"?(\./)?\.github/")
            self.assertNotRegex(step, r"(?m)^\s*(\./)?(Scripts|\.github)/\S+")
            self.assertNotRegex(step, r"(?m)\bmake\b")
        review = next(x for x in self.steps if "review.py" in x)
        self.assertRegex(review, r"git [^\n]*show \"\$\{?BASE_SHA\}?:\.github/review/review\.py\"")
        self.assertNotRegex(review, r"origin/\$")  # not the fetched branch, which can have moved
        self.assertNotRegex(review, r"contents/\.github/review/review\.py\?ref=\$\{?\w*[Bb][Aa][Ss][Ee]\b(?!_SHA)")
        self.assertRegex(review, r"python3 (-\w+ )*\"?\$\{?(script|RUNNER_TEMP)")
        self.assertNotRegex(review, r"2>\s*/dev/null\s*\|\|")

    def test_the_review_step_reads_the_pinned_sha_from_the_trusted_step(self):
        env = step_env(next(x for x in self.raw_steps if "review.py" in x and "python3" in x))
        self.assertIn("steps.trusted.outputs.sha", env.get("BASE_SHA", ""))

    def test_a_base_script_that_cannot_be_read_fails_the_step(self):
        """Fail closed: both scripts are fetched in a step that stops on an error (bash -e), with nothing after the read
        that hides its failure."""
        for step in self.steps:
            if CHECKOUT in step or "review.py" in step:
                self.assertNotRegex(step, r"continue-on-error: *true")
                self.assertNotRegex(step, r"(?m)^\s+shell:\s*(?!bash\b)")
                self.assertNotRegex(step, r"contents/[^\n]*\|\s*(true|:)\s*$")

    def run_review_step(self, sha_has_script=True):
        """The Review step's script in a small repo whose origin/mainline and pinned commit hold different review.py."""
        tmp = Path(tempfile.mkdtemp(prefix="ci-review-step."))
        self.addCleanup(shutil.rmtree, tmp, True)
        repo = tmp / "repo"
        repo.mkdir()
        run = lambda *a: subprocess.run(a, cwd=repo, env=dict(os.environ, **GIT_ENV), check=True, capture_output=True,
                                        text=True).stdout.strip()
        run("git", "init", "-q", "-b", "work")
        (repo / ".github/review").mkdir(parents=True)
        (repo / ".github/review/review.py").write_text("PINNED-SCRIPT\n")
        run("git", "add", "-A")
        run("git", "commit", "-q", "-m", "pinned")
        pinned = run("git", "rev-parse", "HEAD")
        (repo / ".github/review/review.py").write_text("ORIGIN-SCRIPT\n")
        run("git", "commit", "-q", "-am", "moved")
        run("git", "update-ref", "refs/remotes/origin/mainline", "HEAD")
        if not sha_has_script:
            run("git", "rm", "-q", ".github/review/review.py")
            run("git", "commit", "-q", "-m", "none")
            pinned = run("git", "rev-parse", "HEAD")
        bin_dir = tmp / "bin"
        bin_dir.mkdir()
        (bin_dir / "python3").write_text('#!/bin/sh\ncat "$1"\necho "args: $*"\n')
        (bin_dir / "python3").chmod(0o755)
        (tmp / "runner").mkdir()
        step = next(x for x in self.raw_steps if "review.py" in x and "python3" in x)
        env = {"RUNNER_TEMP": str(tmp / "runner"), "GH_TOKEN": "synthetic-token", "PR": "7", "BASE": "mainline",
               "REVIEW_BASE": "mainline", "BASE_SHA": pinned, "REVIEW_HEAD": SHA, "GITHUB_REPOSITORY": "owner/name"}
        for name in step_env(step):
            env.setdefault(name, "")
        return bash(run_script(step), env, cwd=repo, path=str(bin_dir))

    def test_the_review_step_runs_the_script_of_the_pinned_sha_not_the_fetched_branch(self):
        ran = self.run_review_step()
        self.assertEqual(ran.returncode, 0, ran.stdout + ran.stderr)
        self.assertIn("PINNED-SCRIPT", ran.stdout)
        self.assertNotIn("ORIGIN-SCRIPT", ran.stdout)
        self.assertIn("args:", ran.stdout)
        self.assertIn(" 7", ran.stdout)

    def test_a_pinned_sha_without_review_py_fails_the_review_step(self):
        ran = self.run_review_step(sha_has_script=False)
        self.assertNotEqual(ran.returncode, 0)
        self.assertNotIn("ORIGIN-SCRIPT", ran.stdout)
        self.assertNotIn("args:", ran.stdout)

    # The checkout starts from an empty .git; a manual run reviews the PR's head (a PR with conflicts has no merge
    # ref); the review gets the validated base.
    def test_the_checkout_starts_fresh_and_a_manual_run_takes_the_prs_head_ref(self):
        env = step_env(by_id(self.raw_steps, "checkout"))
        self.assertEqual(env.get("CI_FRESH"), "1")
        ref = env["CI_REF"]
        self.assertIn("github.sha", ref)
        self.assertIn("pull_request", ref)
        self.assertRegex(ref, r"refs/pull/\{0\}/head")
        self.assertIn("inputs.pr", ref)
        self.assertNotIn("/merge", ref)

    def test_the_review_step_passes_the_validated_base_to_review_py(self):
        review = next(x for x in self.raw_steps if "review.py" in x and "python3" in x)
        value = step_env(review).get("REVIEW_BASE", "")
        self.assertIn("github.base_ref", value)
        self.assertIn("steps.validate.outputs.base", value)
        self.assertIn("||", value)

    # N4: the head the event is about.
    def test_the_review_step_passes_the_events_head_to_review_py(self):
        review = next(x for x in self.raw_steps if "review.py" in x and "python3" in x)
        value = step_env(review).get("REVIEW_HEAD", "")
        self.assertIn("github.event.pull_request.head.sha", value)
        self.assertIn("steps.validate.outputs.head", value)
        self.assertIn("||", value)
        self.assertLess(value.index("github.event.pull_request.head.sha"), value.index("steps.validate.outputs.head"))

    # R3: a dispatch is validated first.
    def validate_step(self):
        found = [i for i, x in enumerate(self.steps) if "gh api" in x]
        self.assertTrue(found)
        return found[0]

    def test_the_dispatch_is_validated_before_anything_else(self):
        index = self.validate_step()
        self.assertEqual(index, 0, "the validation is not the first step")
        step = self.steps[0]
        checkout = next(i for i, x in enumerate(self.steps) if CHECKOUT in x)
        self.assertLess(0, checkout)
        self.assertNotIn(CHECKOUT, step)
        self.assertEqual(step_id(self.raw_steps[0]), "validate")
        condition = step_if(self.raw_steps[0])
        self.assertIn("workflow_dispatch", condition)
        for word in ("pulls/", "draft", "state", "full_name", "mainline", "release-"):
            self.assertIn(word, step)
        self.assertRegex(step, r"\*\[!0-9\]\*|\^\[1-9\]\[0-9\]\*\$|\[\[ .*=~ \^")
        self.assertIn("exit 1", step)
        env = step_env(self.raw_steps[0])
        self.assertTrue(any("inputs.pr" in v for v in env.values()), "the PR number reaches the script by env")
        self.assertNotIn("inputs.", run_script(self.raw_steps[0]))  # never inlined into the script

    def stub_gh(self, tmp):
        bin_dir = tmp / "bin"
        bin_dir.mkdir()
        (tmp / "calls").write_text("")
        stub = bin_dir / "gh"
        stub.write_text('''#!/bin/sh
printf '%s\\n' "$*" >> "$STUB_CALLS"
[ "${STUB_EXIT:-0}" = 0 ] || exit "$STUB_EXIT"
[ "$1" = api ] || exit 98
jq_expr=
prev=
for a in "$@"; do
  case $prev in --jq|-q) jq_expr=$a ;; esac
  case $a in --jq=*) jq_expr=${a#--jq=} ;; esac
  prev=$a
done
if [ -n "$jq_expr" ]; then printf '%s' "$STUB_JSON" | jq -r "$jq_expr"; else printf '%s\\n' "$STUB_JSON"; fi
''')
        stub.chmod(0o755)
        return str(bin_dir)

    def validate(self, pr, head="owner/name", draft=False, state="open", base="mainline", exit_code=0, event=None,
                 sha="0" * 40):
        tmp = Path(tempfile.mkdtemp(prefix="ci-validate."))
        self.addCleanup(shutil.rmtree, tmp, True)
        path = self.stub_gh(tmp)
        step = self.raw_steps[0]
        self.assertNotIn(CHECKOUT, step, "the first step is not a validation")
        self.assertIn("gh api", step)
        pull = {"number": 123, "state": state, "draft": draft, "base": {"ref": base},
                "head": {"ref": "topic", "sha": sha, "repo": None if head is None else {"full_name": head}}}
        import json
        env = {"GITHUB_REPOSITORY": "owner/name", "GITHUB_EVENT_NAME": event or "workflow_dispatch",
               "GITHUB_OUTPUT": str(tmp / "out"), "GITHUB_ENV": str(tmp / "envfile"), "RUNNER_TEMP": str(tmp),
               "STUB_JSON": json.dumps(pull), "STUB_CALLS": str(tmp / "calls"), "STUB_EXIT": str(exit_code)}
        for name, value in step_env(step).items():
            if "inputs.pr" in value:
                env[name] = pr
            elif "github.repository" in value:
                env[name] = "owner/name"
            elif "github.token" in value or "secrets." in value:
                env[name] = "synthetic-token"
            elif "github.event_name" in value:
                env[name] = env["GITHUB_EVENT_NAME"]
            else:
                env.setdefault(name, "")
        for name in ("out", "envfile"):
            (tmp / name).write_text("")
        ran = bash(run_script(step), env, cwd=tmp, path=path)
        self.validate_out = (tmp / "out").read_text()
        return ran, (tmp / "calls").read_text()

    def test_validation_passes_a_good_pr(self):
        for base in ("mainline", "release-0.7.9", "release-1"):
            with self.subTest(base=base):
                ran, calls = self.validate("123", base=base)
                self.assertEqual(ran.returncode, 0, ran.stdout + ran.stderr)
                self.assertIn("pulls/123", calls)

    def test_validation_fails_a_bad_input_a_fork_a_draft_a_closed_or_a_stray_base(self):
        cases = {
            "not a number": dict(pr="abc"), "empty": dict(pr=""), "negative": dict(pr="-5"), "zero": dict(pr="0"),
            "a decimal": dict(pr="1.5"), "a list": dict(pr="1 2"), "a command": dict(pr="1; echo x"),
            "a path": dict(pr="1/../../x"), "a fork": dict(pr="123", head="someone-else/name"),
            "a fork of the same name": dict(pr="123", head="owner/name-fork"),
            "a deleted fork": dict(pr="123", head=None), "a draft": dict(pr="123", draft=True),
            "closed": dict(pr="123", state="closed"), "merged": dict(pr="123", state="merged"),
            "a feature base": dict(pr="123", base="feature-x"), "a lookalike base": dict(pr="123", base="mainline2"),
            "gh fails": dict(pr="123", exit_code=1),
        }
        for label, given in cases.items():
            with self.subTest(label):
                ran, _ = self.validate(**given)
                self.assertNotEqual(ran.returncode, 0, ran.stdout + ran.stderr)

    def test_validation_outputs_the_head_sha_and_fails_on_a_malformed_one(self):
        good = "0123456789abcdef" * 2 + "01234567"
        ran, _ = self.validate("123", sha=good)
        self.assertEqual(ran.returncode, 0, ran.stdout + ran.stderr)
        self.assertIn(f"head={good}", self.validate_out.splitlines())
        self.assertIn("base=mainline", self.validate_out.splitlines())
        bad = {"short": "abc123", "39": "a" * 39, "41": "a" * 41, "uppercase": "A" * 40, "not hex": "z" * 40,
               "empty": "", "null": "null", "with a space": "a" * 20 + " " + "a" * 19}
        for label, sha in bad.items():
            with self.subTest(label):
                ran, _ = self.validate("123", sha=sha)
                self.assertNotEqual(ran.returncode, 0, ran.stdout + ran.stderr)
                self.assertNotRegex(self.validate_out, r"(?m)^head=")

    def test_a_non_numeric_input_never_reaches_gh(self):
        for pr in ("abc", "1; echo x", "-5", "x/../y"):
            with self.subTest(pr=pr):
                ran, calls = self.validate(pr)
                self.assertNotEqual(ran.returncode, 0)
                self.assertNotIn(pr, calls)


LOCK = "Scripts/mac-build-lock.sh"


def stub_lock(label):
    return f"""#!/bin/bash
hold={label}-$$
echo "take $hold" >> "$STUB_LOG"
if [ -n "${{STUB_SCREEN_AFTER_WAIT:-}}" ]; then echo "$STUB_SCREEN_AFTER_WAIT" > "$STUB_SCREEN"; fi
STUB_HELD=$hold "$@"
status=$?
echo "free $hold" >> "$STUB_LOG"
exit $status
"""


STUB_SWIFT = """#!/bin/sh
echo "swift $* held=${STUB_HELD:-no}" >> "$STUB_LOG"
cat "$STUB_SCREEN"
"""
STUB_MAKE = """#!/bin/sh
echo "make $* held=${STUB_HELD:-no} skip=${TEST_SKIP:-}" >> "$STUB_LOG"
exit "${STUB_STATUS:-0}"
"""


class MacBuildLockTests(unittest.TestCase):
    def setUp(self):
        self.job = jobs(raw("quality.yml"))["mac-test"]
        self.tmp = Path(tempfile.mkdtemp(prefix="ci-lock."))
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.bin, self.work, self.runner = self.tmp / "bin", self.tmp / "work", self.tmp / "runner"
        for folder in (self.bin, self.work / "Scripts", self.runner):
            folder.mkdir(parents=True)
        for name in ("log", "output", "env", "summary"):
            (self.tmp / name).write_text("")

    def executable(self, path, text):
        path.write_text(text)
        path.chmod(0o755)

    def log(self):
        return (self.tmp / "log").read_text().splitlines()

    def run_step(self, name, **extra):
        step, = [x for x in steps(self.job) if x.startswith(f"      - name: {name}")]
        env = dict(STUB_LOG=str(self.tmp / "log"), STUB_SCREEN=str(self.tmp / "screen"), RUNNER_TEMP=str(self.runner),
                   GITHUB_OUTPUT=str(self.tmp / "output"), GITHUB_ENV=str(self.tmp / "env"),
                   GITHUB_STEP_SUMMARY=str(self.tmp / "summary"), TEST_SKIP="", STUB_HELD="", STUB_SCREEN_AFTER_WAIT="")
        env.update(extra)
        return bash(run_script(step), env, cwd=self.work, path=str(self.bin))

    def mac_test(self, screen, status="0"):
        self.executable(self.work / LOCK, stub_lock("lock"))
        self.executable(self.bin / "swift", STUB_SWIFT)
        self.executable(self.bin / "make", STUB_MAKE)
        (self.work / "Scripts/on-screen-tests.txt").write_text("TestA\nTestB\n")
        (self.tmp / "screen").write_text("unlocked\n")
        (self.tmp / "log").write_text("")
        shutil.rmtree(self.runner / "on-screen-tests", True)
        return self.run_step("make test-mac", STUB_SCREEN_AFTER_WAIT=screen, STUB_STATUS=status)

    def assert_one_hold(self, lines, expected):
        self.assertEqual(len(lines), len(expected) + 2, lines)
        self.assertTrue(lines[0].startswith("take "), lines)
        hold = lines[0].split()[1]
        self.assertEqual(lines[1:-1], [line.replace("HOLD", hold) for line in expected])
        self.assertEqual(lines[-1], f"free {hold}")

    def test_the_job_waits_at_most_90_minutes_which_leaves_two_hours_for_the_tests(self):
        head = self.job.split("\n    steps:\n", 1)[0]
        env = re.search(r"(?m)^    env:\n((?:      .*\n)+)", head + "\n")
        self.assertIsNotNone(env, "mac-test has no job-level env")
        wait, = re.findall(r'(?m)^      MAC_BUILD_LOCK_WAIT: "(\d+)"', env.group(1))
        limit, = re.findall(r"(?m)^    timeout-minutes: (\d+)$", head)
        waiting = [step for step in steps(self.job) if "mac-build-lock.sh" in (run_script(step) or "")]
        self.assertEqual(len(waiting), 1, "the steps that wait for the lock")
        self.assertLessEqual(int(wait) / 60 + 120, int(limit), "the wait and two hours of tests")
        self.assertEqual((wait, limit), ("5400", "240"))

    def test_the_screen_is_checked_under_the_same_hold_right_before_make_test_mac(self):
        for screen, skip, record in (("unlocked", "", "ran"), ("locked", "TestA|TestB", "skipped")):
            with self.subTest(screen=screen):
                ran = self.mac_test(screen)
                self.assertEqual(ran.returncode, 0, ran.stdout + ran.stderr)
                self.assert_one_hold(self.log(), ["swift Scripts/screen-locked.swift held=HOLD",
                                                  f"make test-mac held=HOLD skip={skip}"])
                self.assertEqual((self.runner / "on-screen-tests/on-screen-tests.txt").read_text(), record + "\n")
                self.assertEqual("::warning::" in ran.stdout, screen == "locked", ran.stdout)

    def test_a_failing_make_test_mac_fails_the_step_and_records_nothing(self):
        for screen in ("unlocked", "locked"):
            with self.subTest(screen=screen):
                ran = self.mac_test(screen, status="2")
                self.assertNotEqual(ran.returncode, 0, ran.stdout + ran.stderr)
                self.assertTrue([x for x in self.log() if x.startswith("make test-mac held=lock-")], self.log())
                self.assertFalse((self.runner / "on-screen-tests/on-screen-tests.txt").exists())

    def git(self, *args):
        return subprocess.run(["git", *args], cwd=self.work, env=dict(os.environ, **GIT_ENV), check=True,
                              capture_output=True, text=True).stdout.strip()

    def test_pr_rules_runs_the_lock_scripts_tests(self):
        recipe = re.search(r"(?m)^pr-rules:.*\n((?:\t.*\n)+)", (ROOT / "Makefile").read_text()).group(1)
        self.assertIn("python3 -B Scripts/test_mac_build_lock.py", recipe)


class TestedTreeTests(unittest.TestCase):
    TREES = "allinoneime/tested-trees"

    def setUp(self):
        self.lock = MacBuildLockTests("test_pr_rules_runs_the_lock_scripts_tests")
        self.lock.setUp()
        self.addCleanup(self.lock.doCleanups)
        self.work, self.tools = self.lock.work, self.lock.tmp / "tools"
        self.records = self.tools / self.TREES
        self.lock.executable(self.work / LOCK, stub_lock("lock"))
        self.lock.executable(self.work / "Scripts/tested-tree.sh", (ROOT / "Scripts/tested-tree.sh").read_text())
        self.lock.executable(self.lock.bin / "swift", """#!/bin/sh
if [ "$1" = --version ]; then echo "${STUB_TOOLCHAIN:-Swift 6}"; exit 0; fi
echo "swift $*" >> "$STUB_LOG"
cat "$STUB_SCREEN"
""")
        self.lock.executable(self.lock.bin / "sw_vers", "#!/bin/sh\necho 27A1\n")
        self.lock.executable(self.lock.bin / "make", STUB_MAKE)
        (self.work / "Scripts/on-screen-tests.txt").write_text("TestA\n")
        self.lock.git("init", "-q")
        self.commit("one")

    def commit(self, text):
        (self.work / "a.txt").write_text(text)
        self.lock.git("add", "-A")
        self.lock.git("commit", "-q", "--allow-empty", "-m", text)

    def outcome(self, event, screen="unlocked", status="0", toolchain="Swift 6"):
        """Whether make test-mac ran in this run of the step, and the step's exit code."""
        (self.lock.tmp / "log").write_text("")
        (self.lock.tmp / "screen").write_text(screen + "\n")
        ran = self.lock.run_step("make test-mac", GITHUB_EVENT_NAME=event, RUNNER_TOOL_CACHE=str(self.tools),
                                 STUB_STATUS=status, STUB_TOOLCHAIN=toolchain)
        return any(line.startswith("make test-mac") for line in self.lock.log()), ran.returncode

    def test_the_push_of_files_a_pull_request_passed_with_is_not_tested_again(self):
        self.assertEqual(self.outcome("pull_request"), (True, 0))
        self.lock.git("commit", "-q", "--allow-empty", "-m", "Merge")
        self.assertEqual(self.outcome("push"), (False, 0))

    def test_a_push_without_a_record_is_tested(self):
        self.assertEqual(self.outcome("push"), (True, 0))

    def test_a_pull_request_and_a_manual_run_are_always_tested(self):
        self.assertEqual(self.outcome("pull_request"), (True, 0))
        for event in ("pull_request", "workflow_dispatch"):
            self.assertEqual(self.outcome(event), (True, 0), event)

    def test_a_filter_from_the_runners_environment_skips_no_test(self):
        (self.lock.tmp / "screen").write_text("unlocked\n")
        ran = self.lock.run_step("make test-mac", GITHUB_EVENT_NAME="pull_request", RUNNER_TOOL_CACHE=str(self.tools),
                                 TEST_SKIP="TestB")
        self.assertEqual(ran.returncode, 0, ran.stdout + ran.stderr)
        made, = [line for line in self.lock.log() if line.startswith("make test-mac")]
        self.assertTrue(made.endswith(" skip="), made)

    def test_only_a_pull_requests_run_is_recorded(self):
        for event in ("push", "workflow_dispatch"):
            with self.subTest(event=event):
                self.assertEqual(self.outcome(event), (True, 0))
                self.assertEqual(self.outcome("push"), (True, 0))

    def test_a_push_with_any_other_file_is_tested(self):
        self.outcome("pull_request")
        self.commit("two")
        self.assertEqual(self.outcome("push"), (True, 0))

    def test_a_push_with_another_toolchain_is_tested(self):
        self.outcome("pull_request")
        self.assertEqual(self.outcome("push", toolchain="Swift 7"), (True, 0))

    def test_a_failed_run_is_not_recorded(self):
        self.assertNotEqual(self.outcome("pull_request", status="2")[1], 0)
        self.assertEqual(self.outcome("push"), (True, 0))

    def test_a_run_that_skipped_the_on_screen_tests_is_not_recorded(self):
        self.assertEqual(self.outcome("pull_request", screen="locked"), (True, 0))
        self.assertEqual(self.outcome("push"), (True, 0))

    def test_a_record_older_than_three_days_does_not_count(self):
        self.outcome("pull_request")
        record, = self.records.iterdir()
        old = record.stat().st_mtime - 5 * 86400
        os.utime(record, (old, old))
        self.assertEqual(self.outcome("push"), (True, 0))

    def test_a_checkout_with_changes_is_neither_recorded_nor_skipped(self):
        self.outcome("pull_request")
        (self.work / "a.txt").write_text("changed")
        self.assertEqual(self.outcome("push"), (True, 0))
        shutil.rmtree(self.records)
        self.assertEqual(self.outcome("pull_request"), (True, 0))
        self.assertFalse(self.records.exists())

    def test_no_script_to_ask_means_the_tests_run(self):
        self.outcome("pull_request")
        self.lock.git("rm", "-q", "--cached", "Scripts/tested-tree.sh")
        (self.work / "Scripts/tested-tree.sh").unlink()
        self.assertEqual(self.outcome("push"), (True, 0))


if __name__ == "__main__":
    unittest.main()
