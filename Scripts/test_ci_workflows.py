#!/usr/bin/env python3
# The CI workflows' structure (quality.yml, review.yml), read as text, and their shell steps run (bash) with stubs:
# the self-hosted jobs check out with Scripts/ci-checkout.sh (not actions/checkout), read from the base branch (never
# from the PR); mac-test and the reproduction check share one job and one checkout, mac-test's token only reads, the
# review is its own workflow again (pull_request and a validated workflow_dispatch, one concurrency group per PR),
# the repro steps need the checkout's success, the scope step and the gate fail on a missing or unknown scope, and the
# gate still needs what it needs. Offline; no PyYAML.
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


class QualityTests(unittest.TestCase):
    def setUp(self):
        self.text = read("quality.yml")
        self.jobs = jobs(self.text)
        self.raw_jobs = jobs(raw("quality.yml"))  # comments kept: for the steps' ids, conditions and env

    def self_hosted(self):
        return {name: body for name, body in self.jobs.items() if "self-hosted" in body}

    def test_self_hosted_jobs_do_not_use_actions_checkout(self):
        hosted = self.self_hosted()
        self.assertTrue(hosted)
        for name, body in hosted.items():
            self.assertNotIn("actions/checkout", body, name)
            self.assertIn(CHECKOUT, body, name)

    def test_one_self_hosted_job_with_one_checkout(self):
        hosted = self.self_hosted()
        self.assertEqual(list(hosted), ["mac-test"])
        self.assertEqual(len([x for x in steps(hosted["mac-test"]) if CHECKOUT in x]), 1)
        self.assertNotIn("repro-check", self.jobs)

    def test_github_hosted_jobs_keep_actions_checkout(self):
        for name in ("lint", "changes", "follow-up-check"):
            self.assertIn("actions/checkout", self.jobs[name], name)

    def test_checkout_gets_the_token_ref_and_base_by_env_and_never_persists_it(self):
        mac = self.jobs["mac-test"]
        checkout = next(s for s in steps(mac) if CHECKOUT in s)
        for name in ("CI_REPO", "CI_REF", "CI_TOKEN"):
            self.assertIn(name, checkout)
        self.assertNotIn("git config", checkout)
        self.assertNotIn("x-access-token", mac)
        self.assertNotIn("git submodule", mac)

    def test_make_test_mac_and_repro_share_the_job_after_the_checkout(self):
        mac = self.jobs["mac-test"]
        self.assertIn("make test-mac", mac)
        self.assertIn("check-pr-rules.py", mac)
        self.assertRegex(mac, r"(?s)python3 -I -B \"\$script\" repro ")
        position = lambda needle: mac.index(needle)
        self.assertLess(position(CHECKOUT), position("make test-mac"))
        self.assertLess(position(CHECKOUT), position("repro --base"))

    def test_repro_step_still_needs_follow_up_check_not_a_draft_and_runs_after_failure(self):
        mac = self.jobs["mac-test"]
        repro_steps = [s for s in steps(mac) if "repro --base" in s or "REPRO_TESTS" in s]
        self.assertTrue(repro_steps)
        condition = "\n".join(s for s in repro_steps if re.search(r"(?m)^\s+if:", s))
        self.assertIn("!cancelled()", condition)
        self.assertIn("follow-up-check.outputs.repro", condition)
        self.assertIn("draft", condition)
        self.assertIn("follow-up-check", re.search(r"(?m)^    needs:.*$", mac).group(0))

    def test_mac_job_name_draft_rule_and_outputs_stay(self):
        mac = self.jobs["mac-test"]
        self.assertIn('name: "Quality gate: mac-test"', mac)
        self.assertIn("[self-hosted, macmini-ci]", mac)
        self.assertIn("!github.event.pull_request.draft", mac)
        self.assertRegex(mac, r"(?m)^    outputs:\n(?:      .*\n)*?      repro")
        self.assertRegex(self.jobs["gate"], r"mac-test\.outputs\.repro|repro-result|REPRO")

    def test_triggers_still_include_the_pr_events_the_gate_needs(self):
        head = trigger_section(self.text)
        for action in ("opened", "synchronize", "reopened", "ready_for_review"):
            self.assertIn(action, head)

    def test_the_gate_needs_lint_changes_follow_up_check_and_mac(self):
        gate = self.jobs["gate"]
        needs = re.search(r"(?m)^    needs:\s*\[(.*?)\]", gate)
        self.assertIsNotNone(needs)
        listed = [n.strip() for n in needs.group(1).split(",")]
        for name in ("lint", "changes", "follow-up-check", "mac-test"):
            self.assertIn(name, listed)
        self.assertNotIn("repro-check", listed)
        self.assertIn('name: Quality gate', gate)
        self.assertIn("always()", gate)
        for variable in ("LINT", "CHANGES", "FOLLOW_UP", "MAC"):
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
    def test_checkout_script_comes_from_the_base_for_prs_and_the_pushed_ref_for_pushes(self):
        mac = self.jobs["mac-test"]
        checkout = next(x for x in steps(self.raw_jobs["mac-test"]) if CHECKOUT in x)
        variable = ref_variable(code(checkout))
        self.assertIsNotNone(variable, "the script is not read through the contents API at a ref")
        self.assertNotEqual(variable, "CI_REF")  # CI_REF is the PR's merge commit: what is tested, not what runs
        env = step_env(checkout)
        self.assertIn(variable, env)
        value = env[variable]
        self.assertIn("github.base_ref", value)
        self.assertRegex(value, r"github\.(sha|ref)\b")
        self.assertIn("pull_request", value)
        for forbidden in ("pull_request.head", "refs/pull", "/merge", "head.sha", "head.ref"):
            self.assertNotIn(forbidden, value)

    def test_no_workspace_fallback_for_the_checkout_script(self):
        for name, text in (("quality.yml", self.text), ("review.yml", read("review.yml"))):
            for step in steps(jobs(text).get("mac-test") or jobs(text).get("review") or ""):
                if CHECKOUT not in step:
                    continue
                self.assertNotRegex(step, r"\|\|\s*cp\b", name)
                self.assertNotRegex(step, r"\bcp\s+\S*Scripts/", name)
                self.assertNotRegex(step, r"2>\s*/dev/null\s*\|\|", name)
                self.assertNotRegex(step, r"(?m)\b(bash|sh|source)\s+\"?(\./)?Scripts/", name)
                self.assertNotRegex(step, r"(?m)^\s*\.?/?\.?/?Scripts/ci-checkout\.sh", name)
                self.assertNotRegex(step, r"(?m)^\s*\. +\"?(\./)?Scripts/", name)
                self.assertRegex(step, r"(?m)bash \"?\$\{?(script|RUNNER_TEMP)", name)  # the downloaded copy runs

    # R7: the repro steps need the checkout to have succeeded.
    def test_the_checkout_step_has_an_id_and_the_repro_steps_need_its_success(self):
        mac = self.raw_jobs["mac-test"]
        checkout = next(x for x in steps(mac) if CHECKOUT in x)
        ident = step_id(checkout)
        self.assertIsNotNone(ident, "the checkout step has no id")
        self.assertNotEqual(ident, "repro")
        repro = [x for x in steps(mac) if "follow-up-check.outputs.repro" in step_if(x)]
        self.assertEqual(len(repro), 2, "the deps-location step and the repro test step")
        self.assertIn("repro --base", "\n".join(repro))
        for step in repro:
            condition = step_if(step)
            self.assertIn(f"steps.{ident}.outcome == 'success'", condition, step.split("\n", 1)[0])
            self.assertIn("!cancelled()", condition)  # still after a failed make test-mac
            self.assertNotRegex(condition, r"(?<![\w.])success\(\)")
            self.assertNotRegex(condition, r"(?<![\w.!])always\(\)")
            self.assertIn("needs.follow-up-check.outputs.repro == 'true'", condition)
            self.assertIn("draft", condition)
            self.assertLess(mac.index(CHECKOUT), mac.index(step))
        self.assertNotIn("steps.repro.outcome", "".join(step_if(x) for x in repro))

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
                    NEEDS_UPDATE="false", DRAFT="false", FOLLOW_UP="success", REPRO="skipped", NEEDS_REPRO="false")
        case.update(given)
        return case

    def test_the_gate_fails_on_an_unknown_scope_and_passes_on_a_known_one(self):
        self.assertEqual(len(steps(self.jobs["gate"])), 1)
        script = run_script(next(x for x in steps(self.raw_jobs["gate"])))
        self.assertTrue(script)
        for given in ({}, {"NEEDS_UPDATE": "true"}, {"MAC": "skipped", "NEEDS_MAC": "false"},
                      {"MAC": "skipped", "NEEDS_MAC": "false", "NEEDS_UPDATE": "true"}):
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
                      {"FORK": "true"}, {"MAC": "skipped"}, {"REPRO": "failure", "NEEDS_REPRO": "true"}):
            with self.subTest(bad=given):
                self.assertNotEqual(bash(script, self.gate_env(**given)).returncode, 0)

    def test_no_actions_checkout_for_the_review_either(self):
        self.assertNotIn("actions/checkout", read("review.yml"))


class ReviewTests(unittest.TestCase):
    def setUp(self):
        self.text = read("review.yml")
        self.raw = raw("review.yml")
        self.job = jobs(self.text)["review"]
        self.steps = steps(self.job)
        self.raw_steps = steps(jobs(self.raw)["review"])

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

    def test_runs_on_the_mac_mini_and_never_uses_actions_checkout(self):
        self.assertIn("self-hosted", self.job)
        self.assertIn("macmini-ci", self.job)
        self.assertNotIn("actions/checkout", self.text)
        self.assertNotIn("git submodule", self.text)
        self.assertEqual(len([x for x in self.steps if CHECKOUT in x]), 1)

    def test_the_job_keeps_the_same_repo_and_draft_rules_for_prs(self):
        condition = re.search(r"(?m)^    if: *(.*)$", self.job).group(1)
        self.assertIn("!github.event.pull_request.draft", condition)
        self.assertIn("github.event.pull_request.head.repo.full_name == github.repository", condition)
        self.assertIn("workflow_dispatch", condition)  # a dispatch has no PR in its event: step one validates it

    # R2: the scripts that run come from the base branch.
    def test_the_checkout_script_is_read_from_the_base_branch(self):
        checkout = next(x for x in self.steps if CHECKOUT in x)
        variable = ref_variable(checkout)
        raw_checkout = next(x for x in self.raw_steps if CHECKOUT in x)
        self.assertIsNotNone(variable, "the script is not read through the contents API at a ref")
        self.assertNotEqual(variable, "CI_REF")
        self.assertRegex(variable.lower(), r"base")
        value = step_env(raw_checkout).get(variable, "")
        if value:
            self.assertRegex(value, r"base")
            for forbidden in ("github.sha", "refs/pull", "/merge", "head"):
                self.assertNotIn(forbidden, value)

    def test_no_pr_code_runs_and_nothing_falls_back_to_the_workspace(self):
        for step in self.steps:
            self.assertNotRegex(step, r"\|\|\s*cp\b")
            self.assertNotRegex(step, r"(?m)\bcp\s+\S*(Scripts|\.github)/")
            self.assertNotRegex(step, r"(?m)\b(bash|sh|source)\s+\"?(\./)?(Scripts|\.github)/")
            self.assertNotRegex(step, r"(?m)\bpython3?\s+(-\w+\s+)*\"?(\./)?\.github/")
            self.assertNotRegex(step, r"(?m)^\s*(\./)?(Scripts|\.github)/\S+")
            self.assertNotRegex(step, r"(?m)\bmake\b")
        review = next(x for x in self.steps if "review.py" in x)
        self.assertRegex(review, r"origin/\$\{?\w*[Bb][Aa][Ss][Ee]\w*\}?:\.github/review/review\.py"
                                 r"|contents/\.github/review/review\.py\?ref=\$\{?\w*[Bb][Aa][Ss][Ee]")
        self.assertRegex(review, r"python3 (-\w+ )*\"?\$\{?(script|RUNNER_TEMP)")
        self.assertNotRegex(review, r"2>\s*/dev/null\s*\|\|")

    def test_a_base_script_that_cannot_be_read_fails_the_step(self):
        """Fail closed: both scripts are fetched in a step that stops on an error (bash -e), with nothing after the read
        that hides its failure."""
        for step in self.steps:
            if CHECKOUT in step or "review.py" in step:
                self.assertNotRegex(step, r"continue-on-error: *true")
                self.assertNotRegex(step, r"(?m)^\s+shell:\s*(?!bash\b)")
                self.assertNotRegex(step, r"contents/[^\n]*\|\s*(true|:)\s*$")

    # The checkout starts from an empty .git; a manual run reviews the PR's head (a PR with conflicts has no merge
    # ref); the review gets the validated base.
    def test_the_checkout_starts_fresh_and_a_manual_run_takes_the_prs_head_ref(self):
        env = step_env(next(x for x in self.raw_steps if CHECKOUT in x))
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

    def validate(self, pr, head="owner/name", draft=False, state="open", base="mainline", exit_code=0, event=None):
        tmp = Path(tempfile.mkdtemp(prefix="ci-validate."))
        self.addCleanup(shutil.rmtree, tmp, True)
        path = self.stub_gh(tmp)
        step = self.raw_steps[0]
        self.assertNotIn(CHECKOUT, step, "the first step is not a validation")
        self.assertIn("gh api", step)
        pull = {"number": 123, "state": state, "draft": draft, "base": {"ref": base},
                "head": {"ref": "topic", "sha": "0" * 40, "repo": None if head is None else {"full_name": head}}}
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

    def test_a_non_numeric_input_never_reaches_gh(self):
        for pr in ("abc", "1; echo x", "-5", "x/../y"):
            with self.subTest(pr=pr):
                ran, calls = self.validate(pr)
                self.assertNotEqual(ran.returncode, 0)
                self.assertNotIn(pr, calls)


if __name__ == "__main__":
    unittest.main()
