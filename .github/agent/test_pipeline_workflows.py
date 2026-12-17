#!/usr/bin/env python3
# The agent pipeline's workflows (agent.yml, agent-queue.yml), read as data: where the GitHub App's key can be read,
# what each job's token may do, what starts them, and the actions they run (aio-notes/gpt-079/pipeline-hardening-plan.md:
# B3, B4, H3, H4, M1, M2, M3, M5). Reproductions: these fail until the workflows change. Offline; no PyYAML (it isn't
# on every machine that runs `make lint`): `read_yaml` reads the subset these files use.
#
#   python3 -B .github/agent/test_pipeline_workflows.py

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
WORKFLOWS = ROOT / ".github/workflows"


def _strip_comment(text: str) -> str:
    quote = None
    for i, ch in enumerate(text):
        if quote:
            quote = None if ch == quote else quote
        elif ch in "'\"":
            quote = ch
        elif ch == "#" and (i == 0 or text[i - 1] in " \t"):
            return text[:i].rstrip()
    return text.rstrip()


def _scalar(text: str):
    text = _strip_comment(text).strip()
    if text.startswith("[") and text.endswith("]"):
        return [_scalar(part) for part in text[1:-1].split(",") if part.strip()]
    if text == "{}":
        return {}
    if len(text) >= 2 and text[0] == text[-1] and text[0] in "'\"":
        return text[1:-1]
    return text


class _Reader:
    """Block maps, block lists, `|`/`>` scalars, flow lists of scalars, `{}`; every leaf a string."""

    def __init__(self, text: str):
        self.lines, self.i = text.splitlines(), 0

    def _next(self):
        while self.i < len(self.lines):
            line = self.lines[self.i]
            if line.strip() and not line.strip().startswith("#"):
                return len(line) - len(line.lstrip(" ")), line.strip()
            self.i += 1
        return None

    def block(self, indent: int):
        nxt = self._next()
        if nxt is None or nxt[0] < indent:
            return None
        return self.seq(nxt[0]) if nxt[1] == "-" or nxt[1].startswith("- ") else self.map(nxt[0])

    def _value(self, indent: int, rest: str):
        if rest.startswith(("|", ">")):
            self.i += 1
            body = []
            while self.i < len(self.lines) and (not self.lines[self.i].strip() or
                                                len(self.lines[self.i]) - len(self.lines[self.i].lstrip()) > indent):
                body.append(self.lines[self.i].strip())
                self.i += 1
            return "\n".join(body)
        self.i += 1
        if _strip_comment(rest).strip():
            return _scalar(rest)
        nxt = self._next()
        if nxt and (nxt[0] > indent or (nxt[0] == indent and nxt[1].startswith("- "))):
            return self.block(nxt[0])
        return None

    def map(self, indent: int) -> dict:
        out = {}
        while (nxt := self._next()) and nxt[0] == indent and not nxt[1].startswith("- "):
            m = re.match(r"""("[^"]*"|'[^']*'|[^:]+?):(?:\s+(.*)|$)""", nxt[1])
            if not m:
                raise ValueError(f"line {self.i + 1}: {nxt[1]}")
            out[_scalar(m.group(1))] = self._value(indent, m.group(2) or "")
        return out

    def seq(self, indent: int) -> list:
        out = []
        while (nxt := self._next()) and nxt[0] == indent and (nxt[1] == "-" or nxt[1].startswith("- ")):
            item = nxt[1][1:].strip()
            if not item:
                self.i += 1
                out.append(self.block(indent + 1))
            elif re.match(r"""("[^"]*"|'[^']*'|[\w.-]+):(\s|$)""", item):
                self.lines[self.i] = " " * (indent + 2) + item  # "- key: v" is a map at the item's column
                out.append(self.map(indent + 2))
            else:
                self.i += 1
                out.append(_scalar(item))
        return out


def read_yaml(path: Path) -> dict:
    return _Reader(path.read_text()).block(0)


def labels_of(job: dict) -> set:
    runs_on = job.get("runs-on")
    return set(runs_on if isinstance(runs_on, list) else [runs_on])


class Reader(unittest.TestCase):
    """The reader itself, on the shapes these files use (a guard: passes today)."""

    def test_the_subset(self):
        agent = read_yaml(WORKFLOWS / "agent.yml")
        self.assertEqual(set(agent["jobs"]), {"gate", "build", "publish"})
        self.assertEqual(agent["jobs"]["build"]["runs-on"], ["self-hosted", "macmini-agent"])
        self.assertEqual(agent["permissions"], {})
        self.assertIn("gh issue edit", agent["jobs"]["gate"]["steps"][0]["run"])
        self.assertEqual(agent["jobs"]["publish"]["steps"][0]["with"]["persist-credentials"], "false")
        queue = read_yaml(WORKFLOWS / "agent-queue.yml")
        self.assertEqual(queue["on"]["schedule"], [{"cron": "17 * * * *"}])


class Workflows(unittest.TestCase):
    def setUp(self):
        self.agent = read_yaml(WORKFLOWS / "agent.yml")
        self.queue = read_yaml(WORKFLOWS / "agent-queue.yml")
        self.files = {"agent.yml": self.agent, "agent-queue.yml": self.queue}

    def jobs(self):
        for file, flow in self.files.items():
            for name, job in flow["jobs"].items():
                yield f"{file}:{name}", job

    def text(self, job) -> str:
        return repr(job)

    # B3. The App's key is an environment's secret, and only jobs in that environment (restricted on GitHub to the
    # default branch) read it: a workflow on any other branch, or dispatched on one, can't.
    def test_the_app_key_only_in_an_environment(self):
        holders = [name for name, job in self.jobs() if "secrets." in self.text(job)]
        self.assertTrue(holders)
        for name, job in self.jobs():
            if "secrets." in self.text(job):
                self.assertTrue(job.get("environment"), f"{name} reads a secret outside an environment")

    # B3. No run picks its own base or its own workflow branch: no workflow_dispatch input `base`, and agent.yml
    # starts only from a label (and the schedule, which runs the default branch's workflow).
    def test_no_dispatch_and_no_chosen_base(self):
        on = self.agent["on"]
        self.assertNotIn("workflow_dispatch", on, "agent.yml can be dispatched on any branch by a writer")
        self.assertNotIn("inputs.base", repr(self.agent), "a run may choose the branch it builds on")

    # B4. The job that runs agent-written code holds no token that writes anything: issue comments and labels
    # (agent:merging, agent:queued) are set by jobs on GitHub's machines.
    def test_the_build_job_writes_nothing(self):
        perms = self.agent["jobs"]["build"]["permissions"]
        self.assertFalse([k for k, v in perms.items() if v == "write"], perms)

    # B4. The agents' runner is not the runner of the gate's Mac tests or of the independent review (a label of its
    # own: on the Mac mini, a separate user account; the review is the check the build must not reach).
    def test_the_build_runner_is_apart_from_the_gate_and_review(self):
        build = labels_of(self.agent["jobs"]["build"]) - {"self-hosted"}
        for file in ("quality.yml", "review.yml"):
            for name, job in read_yaml(WORKFLOWS / file)["jobs"].items():
                self.assertFalse(build & labels_of(job), f"{file}:{name} runs on the agents' runner {build}")

    # H3. Ready (not a draft) only when the build job itself succeeded, as GitHub says; not on result.json's word.
    def test_publish_takes_ready_from_the_build_jobs_result(self):
        self.assertIn("needs.build.result", repr(self.agent["jobs"]["publish"]["steps"]))

    # M1. GitHub's `.permission` says "write" for maintain: the gate reads `.role_name`.
    def test_the_gate_reads_the_role_name(self):
        script = self.agent["jobs"]["gate"]["steps"][0]["run"]
        self.assertIn(".role_name", script)
        self.assertNotIn("--jq .permission", script)

    # M2. The queue's pick is serialized, and sees every queued issue (gh issue list returns 30 by default).
    def test_the_queue_pick_is_serialized_and_complete(self):
        dispatch = self.queue["jobs"].get("dispatch") or {}
        if dispatch:
            self.assertTrue(dispatch.get("concurrency"), "two queue runs can start the same issue")
            script = dispatch["steps"][0]["run"].replace("\\\n", " ")
            listing = next(line for line in script.splitlines() if "gh issue list" in line)
            self.assertIn("--limit", listing)

    # M3. Every action runs at a reviewed commit, not a tag that can move (the token action gets the raw key).
    def test_actions_pinned_by_commit(self):
        for name, job in self.jobs():
            for step in job.get("steps") or []:
                if "uses" in step:
                    self.assertRegex(step["uses"], r"@[0-9a-f]{40}$", f"{name}: {step['uses']}")

    # M5. The artifact holds the bundles and result.json, named, not whatever the agents left in the folder.
    def test_the_artifact_names_its_files(self):
        upload = [s for s in self.agent["jobs"]["build"]["steps"] if "upload-artifact" in s.get("uses", "")][0]
        paths = upload["with"]["path"].split()
        self.assertTrue(paths and all(not p.endswith("/") for p in paths), paths)


class Guards(unittest.TestCase):
    """What already holds (passes today): kept so a fix can't lose it."""

    def test_checkouts_keep_no_credentials(self):
        for file in ("agent.yml", "agent-queue.yml"):
            for name, job in read_yaml(WORKFLOWS / file)["jobs"].items():
                for step in job.get("steps") or []:
                    if "actions/checkout" in step.get("uses", ""):
                        self.assertEqual(step["with"]["persist-credentials"], "false", f"{file}:{name}")

    def test_no_expression_inside_a_script(self):
        for file in ("agent.yml", "agent-queue.yml"):
            for name, job in read_yaml(WORKFLOWS / file)["jobs"].items():
                for step in job.get("steps") or []:
                    self.assertNotIn("${{", step.get("run") or "", f"{file}:{name}: values go through env")

    def test_every_job_says_its_permissions(self):
        for file in ("agent.yml", "agent-queue.yml"):
            flow = read_yaml(WORKFLOWS / file)
            self.assertEqual(flow["permissions"], {})
            for name, job in flow["jobs"].items():
                self.assertIsInstance(job.get("permissions"), dict, f"{file}:{name}")

    def test_no_privileged_trigger(self):
        for file in ("agent.yml", "agent-queue.yml"):
            on = read_yaml(WORKFLOWS / file)["on"]
            self.assertFalse({"pull_request_target", "workflow_run", "pull_request", "push"} & set(on), file)


class BranchProtection(unittest.TestCase):
    # H4. Strict required checks: a PR is tested on its base as it is when it merges (two PRs green on the same old
    # base can't both merge untested together). Scripts/protect-branches.sh is what the admin runs.
    def test_strict_required_checks(self):
        text = (ROOT / "Scripts/protect-branches.sh").read_text()
        self.assertTrue(re.search(r'"strict_required_status_checks_policy": true', text), "strict is off")


if __name__ == "__main__":
    unittest.main(verbosity=1)
