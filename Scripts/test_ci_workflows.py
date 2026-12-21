#!/usr/bin/env python3
# The CI workflows' structure (quality.yml, review.yml), read as text: the self-hosted jobs check out with
# Scripts/ci-checkout.sh (not actions/checkout), mac-test and the reproduction check share one job and one checkout,
# the review runs inside it for the right events only, review.yml is a manual rerun only, and the gate still needs
# what it needs. Offline; no PyYAML.
#
#   python3 -B Scripts/test_ci_workflows.py

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
WORKFLOWS = ROOT / ".github/workflows"
CHECKOUT = "Scripts/ci-checkout.sh"


def code(text):
    return "\n".join(re.sub(r"(^|\s)#.*$", "", line).rstrip() for line in text.splitlines())


def read(name):
    return code((WORKFLOWS / name).read_text())


def jobs(text):
    body = text.split("\njobs:\n", 1)[1]
    parts = re.split(r"(?m)^  ([A-Za-z0-9_-]+):\s*$", body)
    return {parts[i]: parts[i + 1] for i in range(1, len(parts), 2)}


def steps(job):
    body = job.split("\n    steps:\n", 1)[1] if "\n    steps:\n" in job else ""
    return ["      - " + s for s in re.split(r"(?m)^      - ", body)[1:]]


def trigger_section(text):
    return text.split("\njobs:\n", 1)[0]


class QualityTests(unittest.TestCase):
    def setUp(self):
        self.text = read("quality.yml")
        self.jobs = jobs(self.text)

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
        self.assertEqual(hosted["mac-test"].count(CHECKOUT), 1)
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

    def test_the_review_runs_in_the_job_in_the_background_and_is_waited_for(self):
        mac = self.jobs["mac-test"]
        review_steps = [s for s in steps(mac) if "review.py" in s]
        self.assertTrue(review_steps)
        text = "\n".join(review_steps)
        self.assertRegex(mac, r"(?m)^\s*(?:.*&\s*$|.*&\s*(?:echo|pid|REVIEW).*)|nohup")
        self.assertRegex(mac, r"\bwait\b")
        self.assertLess(mac.index("review.py"), mac.index("make test-mac"))
        self.assertIn("python3", text)

    def test_the_review_runs_only_for_the_right_pr_events(self):
        mac = self.jobs["mac-test"]
        review_blocks = [s for s in steps(mac) if "review" in s.lower() and re.search(r"(?m)^\s+if:", s)]
        text = "\n".join(review_blocks)
        for action in ("opened", "synchronize", "reopened", "ready_for_review"):
            self.assertIn(action, text)
        for action in ("edited", "labeled", "unlabeled"):
            self.assertNotRegex(text, rf"['\"= ]{action}['\"]?\b", action)
        self.assertIn("pull_request", text)
        self.assertIn("draft", text)
        self.assertIn("head.repo.full_name", text)

    def test_the_reviewer_cli_gets_no_github_token_and_review_py_does(self):
        mac = self.jobs["mac-test"]
        header = mac.split("\n    steps:\n", 1)[0]
        self.assertNotIn("GH_TOKEN", header)
        self.assertNotIn("GITHUB_TOKEN", header)
        top = self.text.split("\njobs:\n", 1)[0]
        self.assertNotIn("GH_TOKEN", top)
        review = "\n".join(s for s in steps(mac) if "review.py" in s)
        self.assertRegex(review, r"GH_TOKEN")
        self.assertIn("git show", review)
        self.assertIn("review.py", review)

    def test_the_review_does_not_fail_the_job(self):
        mac = self.jobs["mac-test"]
        waiting = [s for s in steps(mac) if re.search(r"\bwait\b", s)]
        self.assertTrue(waiting)
        self.assertRegex("\n".join(waiting), r"continue-on-error|\|\|\s*(true|:|echo)|if wait")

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


class ReviewTests(unittest.TestCase):
    def setUp(self):
        self.text = read("review.yml")

    def test_only_a_manual_rerun(self):
        head = trigger_section(self.text)
        self.assertIn("workflow_dispatch", head)
        self.assertNotIn("pull_request", head)
        self.assertNotIn("push:", head)

    def test_checks_out_with_the_script_not_the_action(self):
        self.assertIn(CHECKOUT, self.text)
        self.assertNotIn("actions/checkout", self.text)
        self.assertNotIn("git submodule", self.text)

    def test_still_runs_the_base_branchs_review_script(self):
        self.assertIn("review.py", self.text)
        self.assertIn("self-hosted", self.text)
        self.assertIn("inputs.pr", self.text)


if __name__ == "__main__":
    unittest.main()
