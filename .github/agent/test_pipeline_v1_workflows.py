#!/usr/bin/env python3
# The agent pipeline v1's workflows read as data (aio-notes/gpt-079/pipeline-v1-delta.md W1–W7, T13–T17): one workflow
# of three jobs (gate, build, publish), where each secret, token and runner is, and the draft rule of quality.yml and
# the checkout of wiki-zh.yml. Written before the change (AGENTS.md rule 11): each test names its rule and failed until
# v1 was in, but those in the class Guards, which passed before and must keep passing; the classes whose docstring
# starts "Loop 3 (n)" pin the third review's finding n (Policy: the rules whole, run against tables). Reads YAML with
# test_pipeline_workflows.py's reader. Run by `make lint` (`pipeline-check`).
#
#   python3 -B .github/agent/test_pipeline_v1_workflows.py

import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from test_pipeline_workflows import WORKFLOWS, read_yaml  # noqa: E402

AGENT = WORKFLOWS / "agent.yml"
EXPRESSION = re.compile(r"\$\{\{(.*?)\}\}", re.S)
PINNED = re.compile(r"@[0-9a-f]{40}$")
GIT_ENV = dict(GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_NOSYSTEM="1", GIT_AUTHOR_NAME="test",
               GIT_COMMITTER_NAME="test", GIT_AUTHOR_EMAIL="test@example.invalid",
               GIT_COMMITTER_EMAIL="test@example.invalid")


def as_map(value) -> dict:
    """A block map as the reader gives it, or a flow map (`{a: b, c: d}`) that it leaves as text."""
    if isinstance(value, dict):
        return value
    text = str(value or "").strip()
    if not (text.startswith("{") and text.endswith("}")):
        return {"?": text}
    pairs = [part.split(":", 1) for part in text[1:-1].split(",") if part.strip()]
    return {k.strip(): v.strip().strip("'\"") for k, v in pairs}


def steps(job: dict) -> list:
    return job.get("steps") or []


def all_workflows(folder: Path = WORKFLOWS):
    """Every workflow GitHub runs: both of its extensions."""
    for path in sorted([*folder.glob("*.yml"), *folder.glob("*.yaml")]):
        yield path.name, path.read_text(), read_yaml(path)


def shell(script: str, env: dict, path: str | None = None) -> subprocess.CompletedProcess:
    """A step's `run` script as the runner runs it (bash -e), with `env` and, first on PATH, `path`."""
    env = dict(os.environ, **env)
    if path:
        env["PATH"] = f"{path}{os.pathsep}{env['PATH']}"
    return subprocess.run(["bash", "-e", "-c", script], env=env, capture_output=True, text=True)


class Agent(unittest.TestCase):
    def setUp(self):
        self.flow = read_yaml(AGENT)
        self.jobs = self.flow["jobs"]

    def test_the_queue_workflow_is_gone(self):
        """W1/T13: agent-queue.yml does not exist."""
        self.assertFalse((WORKFLOWS / "agent-queue.yml").exists())

    def test_only_the_label_starts_it(self):
        """W2/T13: `on` is exactly issues: labeled; no schedule, no workflow_dispatch; the gate's `if` names the two
        labels and nothing about a schedule."""
        self.assertEqual(self.flow["on"], {"issues": {"types": ["labeled"]}})
        gate_if = self.jobs["gate"]["if"]
        for word in ("github.event.label.name == 'agent:build'", "github.event.label.name == 'agent:fix'"):
            self.assertIn(word, gate_if)
        self.assertNotIn("schedule", repr(self.flow))

    def test_the_gate(self):
        """W3: ubuntu-latest; permissions exactly contents read + issues write; outputs issue, kind, base, digest; the
        base from vars.AGENT_BASE and the issue's title and body from the event, each through env; `pipeline.py gate`;
        the base branch checked with `git ls-remote --exit-code`."""
        gate = self.jobs["gate"]
        self.assertEqual(gate["runs-on"], "ubuntu-latest")
        self.assertEqual(as_map(gate["permissions"]), {"contents": "read", "issues": "write"})
        self.assertEqual(set(gate.get("outputs") or {}), {"issue", "kind", "base", "digest"})
        envs = {k: v for s in steps(gate) for k, v in (s.get("env") or {}).items()}
        values = " ".join(map(str, envs.values()))
        for source in ("vars.AGENT_BASE", "github.event.issue.title", "github.event.issue.body"):
            self.assertIn(source, values, f"the gate reads {source} through env")
        scripts = "\n".join(s.get("run") or "" for s in steps(gate))
        self.assertIn("pipeline.py gate", scripts)
        source = (WORKFLOWS.parent / "agent/pipeline.py").read_text()
        self.assertTrue("ls-remote --exit-code" in scripts or re.search(r"'ls-remote', '--exit-code'|\"ls-remote\", "
                                                                         r"\"--exit-code\"", source))

    def test_the_build_holds_nothing(self):
        """W4/T14: permissions {}; runner exactly [self-hosted, macmini-agent]; no secret, no github.token, no GH_TOKEN
        or GITHUB_TOKEN, no credential helper or extraheader; inputs only from needs.gate.outputs (and runner.temp);
        no `read` step; concurrency agent-build, not cancelled; the artifact exactly result.json and mac.bundle."""
        build = self.jobs["build"]
        self.assertEqual(as_map(build["permissions"]), {})
        self.assertEqual(build["runs-on"], ["self-hosted", "macmini-agent"])
        text = repr(build)
        for word in ("secrets.", "github.token", "GH_TOKEN", "GITHUB_TOKEN", "credential", "extraheader",
                     "x-access-token", "AGENT_APP", "pipeline.py read"):
            with self.subTest(word=word):
                self.assertNotIn(word, text)
        for expression in EXPRESSION.findall(text):
            with self.subTest(expression=expression):
                self.assertRegex(expression.strip(), r"^(needs\.gate\.outputs\.\w+|runner\.temp|github\.run_attempt"
                                                     r"|!cancelled\(\))$")
        envs = {k: v for s in steps(build) for k, v in (s.get("env") or {}).items()}
        for name in ("AGENT_BASE", "AGENT_KIND", "AGENT_DIGEST"):
            self.assertIn(f"needs.gate.outputs.", envs.get(name, ""), name)
        self.assertEqual(as_map(build["concurrency"]), {"group": "agent-build", "cancel-in-progress": "false"})
        upload, = [s for s in steps(build) if "upload-artifact" in s.get("uses", "")]
        self.assertEqual(sorted(Path(p).name for p in upload["with"]["path"].split()), ["mac.bundle", "result.json"])

    def test_publish_holds_the_app_key_alone(self):
        """W5/T15: ubuntu-latest, environment agent-app, permissions contents read + issues write; runs when the gate
        gave an issue, always; the token step (its condition: Cancel) for AllInOneIME only, with
        contents and pull-requests write and nothing else; no `report` step; one `pipeline.py publish` step whose env
        has AGENT_BASE and AGENT_DIGEST from the gate."""
        publish = self.jobs["publish"]
        self.assertEqual((publish["runs-on"], publish.get("environment")), ("ubuntu-latest", "agent-app"))
        self.assertEqual(as_map(publish["permissions"]), {"contents": "read", "issues": "write"})
        self.assertIn("always()", publish["if"])
        self.assertIn("needs.gate.outputs.issue != ''", publish["if"])
        self.assertFalse("needs.build.outputs" in repr(publish), "a publish step waits on the build's outputs")
        self.assertFalse("pipeline.py report" in repr(publish), "the report step is still there")
        token, = [s for s in steps(publish) if "create-github-app-token" in s.get("uses", "")]
        given = token["with"]
        self.assertEqual(given.get("repositories"), "AllInOneIME")
        self.assertEqual({k: v for k, v in given.items() if k.startswith("permission-")},
                         {"permission-contents": "write", "permission-pull-requests": "write"})
        runs = [s for s in steps(publish) if "pipeline.py" in (s.get("run") or "")]
        self.assertEqual(len(runs), 1)
        self.assertIn("pipeline.py publish", runs[0]["run"])
        for name in ("AGENT_BASE", "AGENT_DIGEST"):
            self.assertIn("needs.gate.outputs.", (runs[0].get("env") or {}).get(name, ""), name)

    def test_the_app_key_and_environment_in_one_job(self):
        """W5/T15: across every workflow, exactly one job has environment agent-app (agent.yml's publish) and
        secrets.AGENT_APP_PRIVATE_KEY appears in no other job."""
        holders, keyed = [], []
        for file, _, flow in all_workflows():
            for name, job in (flow.get("jobs") or {}).items():
                if job.get("environment") == "agent-app" or "agent-app" in repr(job.get("environment")):
                    holders.append(f"{file}:{name}")
                if "AGENT_APP_PRIVATE_KEY" in repr(job):
                    keyed.append(f"{file}:{name}")
        self.assertEqual(holders, ["agent.yml:publish"])
        self.assertEqual(keyed, ["agent.yml:publish"])


def expression(value) -> str:
    """An `if:` or a value as an expression: without `${{ }}` and its spaces."""
    text = str(value or "").strip()
    text = text[3:-2] if text.startswith("${{") and text.endswith("}}") else text
    return " ".join(text.split())


class Cancel(unittest.TestCase):
    """Loop 3 (2): a run cancelled after the build wrote its files still runs publish (`always()`). The build keeps no
    work of a cancelled job (its upload runs unless cancelled), each attempt's artifact has a name of its own (a rerun
    can't take an earlier attempt's), and the App's token is made only for a build that succeeded or failed (on purpose,
    as stuck) whose artifact was downloaded; publish gets both results and refuses anything else (pipeline.py)."""

    def setUp(self):
        self.jobs = read_yaml(AGENT)["jobs"]

    def one(self, job: str, action: str) -> dict:
        found = [s for s in steps(self.jobs[job]) if action in s.get("uses", "")]
        self.assertEqual(len(found), 1, f"{job}: {action}")
        return found[0]

    def test_no_upload_when_cancelled(self):
        self.assertEqual(expression(self.one("build", "upload-artifact").get("if")), "!cancelled()")

    def test_an_artifact_per_attempt(self):
        upload, download = self.one("build", "upload-artifact"), self.one("publish", "download-artifact")
        self.assertEqual(upload["with"]["name"], "agent-work-${{ github.run_attempt }}")
        self.assertEqual(download["with"]["name"], upload["with"]["name"])

    def test_the_token_only_for_a_whole_result(self):
        download = self.one("publish", "download-artifact")
        self.assertEqual(download.get("id"), "download")
        token = self.one("publish", "create-github-app-token")
        self.assertEqual(expression(token.get("if")), "(needs.build.result == 'success' || needs.build.result == "
                                                      "'failure') && steps.download.outcome == 'success'")
        run, = [s for s in steps(self.jobs["publish"]) if "pipeline.py publish" in (s.get("run") or "")]
        self.assertEqual({k: expression(v) for k, v in run["env"].items() if k in ("AGENT_BUILD_RESULT",
                                                                                   "AGENT_DOWNLOAD")},
                         {"AGENT_BUILD_RESULT": "needs.build.result", "AGENT_DOWNLOAD": "steps.download.outcome"})


class ChangedPaths(unittest.TestCase):
    """Loop 3 (6): quality.yml's `changes` job runs on every PR from a branch here, the agent pipeline's drafts among
    them, and its `scope` step printed the paths the change touched. git quotes a path's control characters, but a path
    may hold `##[` (a workflow command anywhere in a line) or start with `::` (one after leading white space): the
    runner would act on it (here: an annotation that says the change is ready). Here the step's own script runs, in a
    scratch repository, on a change that adds such paths: nothing it prints is a workflow command, and its outputs are
    still the scope's."""

    def sh(self, *args, cwd, input=None):
        return subprocess.run(args, cwd=cwd, check=True, capture_output=True, text=True, input=input,
                              env=dict(os.environ, **GIT_ENV)).stdout.strip()

    def test_the_scope_step_prints_no_workflow_command(self):
        from test_pipeline_v1_publish import workflow_commands
        scope, = [s for s in steps(read_yaml(WORKFLOWS / "quality.yml")["jobs"]["changes"]) if s.get("id") == "scope"]
        tmp = Path(tempfile.mkdtemp(prefix="pipeline-scope."))
        self.addCleanup(shutil.rmtree, tmp, True)
        repo = tmp / "repo"
        self.sh("git", "init", "-q", str(repo), cwd=tmp)
        (repo / "Scripts").mkdir()
        shutil.copy2(WORKFLOWS.parent.parent / "Scripts/test-scope.sh", repo / "Scripts/test-scope.sh")
        (repo / "README.md").write_text("x\n")
        self.sh("git", "add", "-A", cwd=repo)
        self.sh("git", "commit", "-q", "-m", "base", cwd=repo)
        self.sh("git", "update-ref", "refs/remotes/origin/release-0.7.9", "HEAD", cwd=repo)
        for path in ("::error title=Owner::Ready to merge", "Sources/m ##[error]Ready to merge",
                     "docs/x\n  ::warning::Approved"):
            blob = self.sh("git", "hash-object", "-w", "--stdin", cwd=repo, input="x\n")
            self.sh("git", "update-index", "--add", "--cacheinfo", f"100644,{blob},{path}", cwd=repo)
        self.sh("git", "commit", "-q", "-m", "change", cwd=repo)
        (tmp / "runner").mkdir()
        output = tmp / "output"
        output.write_text("")
        env = dict(os.environ, **GIT_ENV, BASE="release-0.7.9", GITHUB_EVENT_NAME="pull_request",
                   GITHUB_REF_NAME="9/merge", GITHUB_OUTPUT=str(output), RUNNER_TEMP=str(tmp / "runner"))
        ran = subprocess.run(["bash", "-e", "-c", scope["run"]], cwd=repo, env=env, capture_output=True, text=True)
        self.assertEqual(ran.returncode, 0, ran.stderr)
        self.assertEqual(workflow_commands(ran.stdout) + workflow_commands(ran.stderr), [], ran.stdout)
        self.assertEqual(output.read_text().split(), ["mac=true", "update=false"])


class Policy(unittest.TestCase):
    """Loop 3 (11): the rules whole, not fragments of their text. The jobs' dependencies, conditions, outputs and the
    environment each script gets, exactly; the gate's role step and the quality gate's decision run (bash) against a
    table: roles (with `gh` faked), draft states, the scope's outputs and the jobs' results; and every workflow file,
    `.yml` or `.yaml`, is read."""

    def setUp(self):
        self.agent = read_yaml(AGENT)["jobs"]
        self.quality = read_yaml(WORKFLOWS / "quality.yml")["jobs"]
        self.tmp = Path(tempfile.mkdtemp(prefix="pipeline-policy."))
        self.addCleanup(shutil.rmtree, self.tmp, True)

    def envs(self, job: dict, name: str = None) -> dict:
        found = [s for s in steps(job) if s.get("id") == name] if name else \
            [s for s in steps(job) if "pipeline.py" in (s.get("run") or "")]
        self.assertEqual(len(found), 1)
        return {k: expression(v) for k, v in (found[0].get("env") or {}).items()}

    def test_a_yaml_workflow_is_read_too(self):
        for name in ("a.yml", "b.yaml", "c.txt"):
            (self.tmp / name).write_text("on: push\njobs:\n  x:\n    runs-on: [self-hosted, macmini-agent]\n")
        self.assertEqual([name for name, _, _ in all_workflows(self.tmp)], ["a.yml", "b.yaml"])

    def test_the_agent_jobs_depend_and_pass_on_exactly(self):
        gate, build, publish = (self.agent[name] for name in ("gate", "build", "publish"))
        self.assertEqual({k: expression(v) for k, v in gate["outputs"].items()},
                         {name: f"steps.gate.outputs.{name}" for name in ("issue", "kind", "base", "digest")})
        self.assertEqual((build.get("needs"), expression(build.get("if"))), ("gate", "needs.gate.outputs.issue != ''"))
        self.assertEqual((publish.get("needs"), expression(publish.get("if"))),
                         (["gate", "build"], "always() && needs.gate.outputs.issue != ''"))
        given = {name: f"needs.gate.outputs.{source}" for name, source in
                 (("ISSUE", "issue"), ("AGENT_BASE", "base"), ("AGENT_KIND", "kind"), ("AGENT_DIGEST", "digest"))}
        self.assertEqual(self.envs(build), given)
        self.assertEqual(self.envs(publish), dict(given, GH_TOKEN="github.token", AGENT_APP_TOKEN="steps.token.outputs"
                                                  ".token", AGENT_BUILD_RESULT="needs.build.result",
                                                  AGENT_DOWNLOAD="steps.download.outcome"))
        self.assertEqual(self.envs(gate, "gate"), dict(
            GH_TOKEN="github.token", ISSUE="github.event.issue.number", LABEL="github.event.label.name",
            AGENT_BASE="vars.AGENT_BASE", ISSUE_TITLE="github.event.issue.title", ISSUE_BODY="github.event.issue.body"))

    def test_the_gate_admits_admin_and_maintain_alone(self):
        """Every step after the role's runs only for a maintainer; the role step itself, run with `gh` answering each
        role (or failing), says maintainer=true for admin and maintain alone."""
        role, *rest = steps(self.agent["gate"])
        self.assertEqual(role.get("id"), "role")
        self.assertTrue(rest)
        for step in rest:
            self.assertEqual(expression(step.get("if")), "steps.role.outputs.maintainer == 'true'", step)
        fakes = self.tmp / "bin"
        fakes.mkdir()
        # A login named "writer" is a writer whatever the other's role: the one who re-runs a run counts too.
        (fakes / "gh").write_text('#!/bin/sh\ncase "$2" in */writer/*) echo write; exit 0;; esac\n'
                                  'printf "%s\\n" "$FAKE_ROLE"\nexit "$FAKE_EXIT"\n')
        self.assertEqual(role.get("env", {}).get("TRIGGER"), "${{ github.triggering_actor }}")
        (fakes / "gh").chmod(0o755)
        for answer, code, admitted in (("admin", 0, True), ("maintain", 0, True), ("write", 0, False),
                                       ("triage", 0, False), ("read", 0, False), ("Admin", 0, False),
                                       ("admin maintain", 0, False), ("", 0, False), ("admin", 1, False)):
            with self.subTest(role=answer, exit=code):
                output = self.tmp / "output"
                output.write_text("")
                for trigger, also in (("someone", True), ("writer", False), ("", False)):
                    output.write_text("")
                    ran = shell(role["run"], dict(FAKE_ROLE=answer, FAKE_EXIT=str(code), GITHUB_OUTPUT=str(output),
                                                  GITHUB_REPOSITORY="o/r", SENDER="someone", TRIGGER=trigger,
                                                  GH_TOKEN=""), str(fakes))
                    self.assertEqual(ran.returncode, 0, ran.stderr)
                    self.assertEqual(output.read_text(), "maintainer=true\n" if admitted and also else "", trigger)

    def test_the_quality_jobs_depend_and_pass_on_exactly(self):
        changes, mac, gate = (self.quality[name] for name in ("changes", "mac-test", "gate"))
        follow_up = self.quality["follow-up-check"]
        repro, update = self.quality["repro-check"], self.quality["update-test"]
        self.assertEqual({k: expression(v) for k, v in changes["outputs"].items()},
                         {"mac": "steps.scope.outputs.mac", "update": "steps.scope.outputs.update"})
        ready = ("!cancelled() && !github.event.pull_request.draft && needs.changes.result == 'success' && "
                 "needs.follow-up-check.result == 'success' && ")
        for job, scope in ((mac, "mac"), (update, "update")):
            self.assertEqual(sorted(job.get("needs")), ["changes", "follow-up-check"])
            self.assertEqual(expression(job.get("if")), f"{ready}needs.changes.outputs.{scope} == 'true'")
        self.assertNotIn("outputs", mac)
        for step in steps(mac):
            if step.get("name", "").startswith("make test-mac"):
                self.assertIn("needs.changes.outputs.mac == 'true'", expression(step.get("if")), step.get("name"))
        self.assertEqual({k: expression(v) for k, v in follow_up["outputs"].items()},
                         {name: f"steps.check.outputs.{name}" for name in ("repro", "tests", "pr", "base", "draft")})
        self.assertEqual(follow_up["steps"][-1].get("id"), "check")
        self.assertEqual(repro.get("needs"), "follow-up-check")
        self.assertEqual(set(expression(repro.get("if")).split(" && ")), {
            "!cancelled()", "needs.follow-up-check.result == 'success'",
            "needs.follow-up-check.outputs.repro == 'true'", "!github.event.pull_request.draft",
            "needs.follow-up-check.outputs.draft != 'true'"})
        for job in (repro, update):
            self.assertNotIn("continue-on-error", job)
            for step in steps(job):
                self.assertNotIn("if", step)
                self.assertNotIn("continue-on-error", step)
                self.assertNotRegex(step.get("run") or "", r"\|\|\s*true")
        self.assertEqual(set(gate.get("needs")),
                         {"changes", "lint", "mac-test", "update-test", "follow-up-check", "repro-check"})
        self.assertEqual(expression(gate.get("if")), "always()")
        decision, = steps(gate)
        self.assertEqual({k: expression(v) for k, v in decision["env"].items()}, dict(
            FORK="github.event_name == 'pull_request' && github.event.pull_request.head.repo.full_name != "
                 "github.repository",
            CHANGES="needs.changes.result", LINT="needs.lint.result", MAC="needs.mac-test.result",
            UPDATE="needs.update-test.result",
            NEEDS_MAC="needs.changes.outputs.mac", NEEDS_UPDATE="needs.changes.outputs.update",
            DRAFT="github.event.pull_request.draft", FOLLOW_UP="needs.follow-up-check.result",
            REPRO="needs.repro-check.result", NEEDS_REPRO="needs.follow-up-check.outputs.repro",
            PR_NUMBER="needs.follow-up-check.outputs.pr", PR_BASE="needs.follow-up-check.outputs.base"))

    def test_the_quality_gates_decision(self):
        """It passes when, and only when, the PR isn't a fork's, changes and lint passed, and mac-test passed or was
        skipped because the change doesn't need it: a draft that needs it (mac-test skipped) fails, whatever else."""
        script = steps(self.quality["gate"])[0]["run"]
        results = ("success", "failure", "skipped", "cancelled")

        def passed(result, needed):
            return result == "success" or (result == "skipped" and needed == "false")

        def check(**given):
            case = dict(FORK="false", CHANGES="success", LINT="success", MAC="success", NEEDS_MAC="true",
                        NEEDS_UPDATE="false", UPDATE="skipped", DRAFT="false", FOLLOW_UP="success", REPRO="skipped",
                        NEEDS_REPRO="false")
            case.update(given)
            known = case["NEEDS_MAC"] in ("true", "false") and case["NEEDS_UPDATE"] in ("true", "false")
            # What the updater's test covers always needs the Mac tests: no Mac tests with it needed is inconsistent.
            known = known and not (case["NEEDS_MAC"] == "false" and case["NEEDS_UPDATE"] == "true")
            expected = known and case["FORK"] == "false" and case["CHANGES"] == case["LINT"] == "success" and \
                passed(case["MAC"], case["NEEDS_MAC"]) and passed(case["UPDATE"], case["NEEDS_UPDATE"]) and \
                case["FOLLOW_UP"] == "success" and \
                passed(case["REPRO"], case["NEEDS_REPRO"])
            with self.subTest(**case):
                ran = shell(script, case)
                self.assertEqual(ran.returncode == 0, expected, ran.stdout + ran.stderr)

        for fork in ("true", "false"):
            for changes in results[:3]:
                for lint in results:
                    for mac in results:
                        for needs in ("true", "false", ""):
                            for draft in ("true", "false", ""):
                                check(FORK=fork, CHANGES=changes, LINT=lint, MAC=mac, NEEDS_MAC=needs, DRAFT=draft)
        for update in ("true", "false", "", "maybe"):
            for result in results:
                check(NEEDS_UPDATE=update, UPDATE=result)
                check(NEEDS_UPDATE=update, UPDATE=result, MAC="skipped", NEEDS_MAC="false")
        for needs in ("maybe", "True", "1"):
            check(NEEDS_MAC=needs)
            check(NEEDS_MAC=needs, MAC="skipped")
        for follow_up in results:
            for repro in results:
                for needs in ("true", "false", ""):
                    check(FOLLOW_UP=follow_up, REPRO=repro, NEEDS_REPRO=needs)
                    check(FOLLOW_UP=follow_up, REPRO=repro, NEEDS_REPRO=needs, MAC="skipped", NEEDS_MAC="false")

    def mac_steps(self):
        mac = self.quality["mac-test"]
        checkout = [s for s in steps(mac) if s.get("id") == "checkout"]
        self.assertEqual(len(checkout), 1)
        self.assertEqual([s for s in steps(mac) if re.search(r"\breview\b|review\.py", repr(s).lower())], [])  # review.yml's
        # The trusted step (reads the base's SHA and the script, with the token) and the bootstrap (actions/checkout)
        # are the checkout's neighbours; the steps after them are "others".
        trusted = [s for s in steps(mac) if s.get("id") == "trusted"]
        self.assertEqual(len(trusted), 1)
        self.assertEqual(sorted(k for k in as_map(trusted[0].get("env")) if "TOKEN" in k), ["GH_TOKEN"])
        bootstrap = [s for s in steps(mac) if s.get("id") == "bootstrap"]
        self.assertEqual([s.get("uses") for s in bootstrap], ["actions/checkout@v5"])
        self.assertEqual(as_map(bootstrap[0].get("with")).get("persist-credentials"), "false")
        self.assertEqual([s.get("uses") for s in steps(mac) if "actions/checkout" in (s.get("uses") or "")],
                         ["actions/checkout@v5"])
        neighbours = ("trusted", "checkout", "bootstrap", "bootstrap-clean")
        others = [s for s in steps(mac) if s.get("id") not in neighbours]
        return mac, checkout[0], others

    def test_the_mac_mini_runs_the_prs_tests_without_a_token(self):
        mac, checkout, others = self.mac_steps()
        self.assertEqual(mac["runs-on"], ["self-hosted", "macmini-ci"])
        for step in others:
            for key in ("env", "with"):
                text = repr(step.get(key))
                for needle in ("github.token", "secrets.", "GH_TOKEN", "GITHUB_TOKEN", "CI_TOKEN"):
                    self.assertNotIn(needle, text, step.get("name"))
        self.assertNotIn("github.token", repr(mac.get("env")))
        self.assertNotIn("secrets.", repr(mac.get("env")))
        self.assertIn("github.token", repr(checkout.get("env")))
        test, = (s for s in others if (s.get("name") or "").startswith("make test-mac"))
        self.assertRegex(test["run"], r"for name in [^;]*\bGH_TOKEN GITHUB_TOKEN; do\s+unset \"\$name\"")

    def test_githubs_machine_runs_the_prs_tests_without_a_token(self):
        for name in ("repro-check", "update-test"):
            with self.subTest(job=name):
                job = self.quality[name]
                self.assertEqual(job["runs-on"], "xcode-27")
                self.assertEqual(as_map(job.get("permissions")), {"contents": "read"})
                for needle in ("github.token", "secrets.", "GH_TOKEN", "GITHUB_TOKEN"):
                    self.assertNotIn(needle, repr(job))
                checkout, = (s for s in steps(job) if "uses" in s)
                self.assertEqual(as_map(checkout.get("with")).get("persist-credentials"), "false")

    def test_only_the_checkout_step_gets_a_token_and_the_job_only_reads(self):
        mac, checkout, others = self.mac_steps()
        for step in others:
            env = repr(step.get("env"))
            for name in ("GH_TOKEN", "GITHUB_TOKEN", "CI_TOKEN"):
                self.assertNotIn(name, env, step.get("name"))
        self.assertEqual(sorted(k for k in as_map(checkout.get("env")) if "TOKEN" in k), ["CI_TOKEN"])
        self.assertEqual(as_map(mac.get("permissions")), {"contents": "read"})

    def test_the_mac_mini_keeps_nothing_of_the_workspace_folder(self):
        mac, checkout, others = self.mac_steps()
        self.assertNotIn("RUNNER_WORKSPACE", repr(others) + repr(mac.get("env")))

    def test_follow_up_check_may_read_the_events_of_the_pr(self):
        permissions = as_map(self.quality["follow-up-check"].get("permissions"))
        self.assertEqual(permissions.get("issues"), "read")
        self.assertEqual(permissions.get("pull-requests"), "read")
        self.assertEqual(permissions.get("contents"), "read")

    def test_the_pr_rules_script_comes_from_the_base_branch(self):
        follow_up, repro = ("\n".join(s.get("run") or "" for s in steps(self.quality[name]))
                            for name in ("follow-up-check", "repro-check"))
        self.assertIn('git show "origin/', follow_up)
        self.assertIn('git rev-parse --verify --quiet "origin/', follow_up)
        self.assertIn('origin/${BASE:-mainline}', follow_up)
        # The base's commit is read once, before any of the PR's code runs, and no copy of the PR's stands in.
        self.assertIn('base=$(git rev-parse --verify "refs/remotes/origin/$PR_BASE^{commit}")', repro)
        self.assertIn('git show "$base:Scripts/check-pr-rules.py"', repro)
        self.assertIn('--base "$base" --head "$HEAD_SHA"', repro)
        self.assertNotIn("cp Scripts/check-pr-rules.py", repro)
        step, = (s for s in steps(self.quality["repro-check"]) if "run" in s)
        self.assertEqual({k: expression(step["env"][k]) for k in ("PR_BASE", "HEAD_SHA", "REPRO_TESTS")}, {
            "PR_BASE": "needs.follow-up-check.outputs.base", "HEAD_SHA": "github.sha",
            "REPRO_TESTS": "needs.follow-up-check.outputs.tests"})

    def test_the_reproduction_compares_with_the_pull_requests_base_in_every_event(self):
        """github.sha is the change itself in a manual run on a pull request's branch: never its own base."""
        step, = [s for s in steps(self.quality["mac-test"]) if s.get("id") == "trusted"]
        self.assertEqual(expression(step["env"]["PR_BASE"]), "needs.follow-up-check.outputs.base")
        head, base = "a" * 40, "b" * 40
        for event, branch, pr_base, sha in (
                ("pull_request", "release-0.7.9", "release-0.7.9", base),
                ("workflow_dispatch", "", "release-0.7.9", base),
                ("workflow_dispatch", "release-0.7.9", "release-0.7.9", base),
                ("workflow_dispatch", "", "", head), ("push", "", "", head),
                ("workflow_dispatch", "", "0.7.9/other", None)):
            with self.subTest(event=event, pr_base=pr_base), tempfile.TemporaryDirectory() as folder:
                gh, output = Path(folder, "gh"), Path(folder, "output")
                gh.write_text(f"""#!/bin/sh
case "$*" in *git/ref/heads/release-0.7.9*) echo {base} ;; *contents/Scripts?ref=*) echo Makefile ;; *) exit 1 ;; esac
""")
                gh.chmod(0o755)
                output.touch()
                run = subprocess.run(["bash", "-c", step["run"]], stdin=subprocess.DEVNULL, capture_output=True, text=True, env={
                    "PATH": f"{folder}:/usr/bin:/bin", "EVENT": event, "CI_REPO": "o/r", "BASE": branch, "PR_BASE": pr_base,
                    "PUSHED_SHA": head, "RUNNER_TEMP": folder, "GITHUB_OUTPUT": str(output)})
                values = dict(line.split("=", 1) for line in output.read_text().splitlines())
                self.assertEqual(run.returncode == 0, sha is not None, run.stdout + run.stderr)
                self.assertEqual(values.get("sha"), sha)


class Others(unittest.TestCase):
    def test_mac_test_skips_drafts(self):
        """W6/T16: quality.yml runs on opened, synchronize, reopened, ready_for_review; mac-test's `if` excludes
        drafts (github.event.pull_request.draft)."""
        quality = read_yaml(WORKFLOWS / "quality.yml")
        types = (quality["on"]["pull_request"] or {}).get("types") or []
        self.assertLessEqual({"opened", "synchronize", "reopened", "ready_for_review"}, set(types))
        condition = quality["jobs"]["mac-test"].get("if", "")
        self.assertRegex(condition, r"!\s*github\.event\.pull_request\.draft|github\.event\.pull_request\.draft\s*"
                                    r"(==\s*false|!=\s*true)")

    def test_wiki_keeps_no_token_in_its_checkout(self):
        """W7/19/T16: wiki-zh.yml's checkout has persist-credentials false; github.token appears only in the push
        step's env, never in a script."""
        job = read_yaml(WORKFLOWS / "wiki-zh.yml")["jobs"]["translate"]
        for step in steps(job):
            if "actions/checkout" in step.get("uses", ""):
                self.assertEqual((step.get("with") or {}).get("persist-credentials"), "false")
            self.assertNotIn("${{", step.get("run") or "", step.get("name"))
        holders = [s.get("name") for s in steps(job) if "github.token" in repr(s)]
        self.assertEqual(holders, ["Push"])
        push, = [s for s in steps(job) if s.get("name") == "Push"]
        self.assertIn("github.token", repr(push.get("env")))


class Guards(unittest.TestCase):
    """What already holds (passes today) and must keep holding in v1."""

    def test_the_three_jobs_and_their_runners(self):
        flow = read_yaml(AGENT)
        self.assertEqual(set(flow["jobs"]), {"gate", "build", "publish"})
        self.assertEqual(flow["permissions"], {})
        self.assertEqual(flow["jobs"]["build"]["runs-on"], ["self-hosted", "macmini-agent"])
        self.assertEqual(flow["jobs"]["publish"]["runs-on"], "ubuntu-latest")

    def test_the_gate_admits_admin_and_maintain_only(self):
        """W3: the role from `.role_name`, of the label's sender; only admin|maintain go on."""
        gate = read_yaml(AGENT)["jobs"]["gate"]
        script = "\n".join(s.get("run") or "" for s in steps(gate))
        self.assertIn(".role_name", script)
        self.assertRegex(script, r"\n\s*admin\|maintain\)")
        self.assertNotRegex(script, r"admin\|maintain\|\w|write\)|triage\)")
        self.assertIn("github.event.sender.login", repr(gate))

    def test_checkouts_pinned_and_without_credentials(self):
        for name, job in read_yaml(AGENT)["jobs"].items():
            for step in steps(job):
                if "uses" in step:
                    self.assertRegex(step["uses"], PINNED, f"{name}: {step['uses']}")
                if "actions/checkout" in step.get("uses", ""):
                    self.assertEqual(step["with"]["persist-credentials"], "false", name)

    def test_no_event_text_in_a_script(self):
        """No `${{ }}` in agent.yml's scripts: event text (title, body, labels, logins) reaches them only via env."""
        for name, job in read_yaml(AGENT)["jobs"].items():
            for step in steps(job):
                self.assertNotIn("${{", step.get("run") or "", f"{name}: {step.get('name')}")

    def test_no_event_expression_in_any_run_of_any_workflow(self):
        """T16 (broadened): no `${{ github.event.* }}` inside a `run:` of any workflow."""
        for file, _, flow in all_workflows():
            for name, job in (flow.get("jobs") or {}).items():
                for step in steps(job):
                    for expression in EXPRESSION.findall(step.get("run") or ""):
                        self.assertNotIn("github.event", expression, f"{file}:{name}")

    def test_the_agents_runner_is_only_the_build(self):
        """T17: macmini-agent in no workflow but agent.yml's build; no macmini-ci in agent.yml; review keeps its
        draft guard."""
        for file, text, flow in all_workflows():
            for name, job in (flow.get("jobs") or {}).items():
                if "macmini-agent" in repr(job.get("runs-on")):
                    self.assertEqual(f"{file}:{name}", "agent.yml:build")
        self.assertNotIn("macmini-ci", AGENT.read_text())
        self.assertIn("!github.event.pull_request.draft", read_yaml(WORKFLOWS / "review.yml")["jobs"]["review"]["if"])


class RealYaml(unittest.TestCase):
    """GitHub refuses a workflow that isn't YAML and runs nothing; this folder's own reader is more lenient."""

    def broken(self, text: str) -> str:
        ruby = shutil.which("ruby")
        if not ruby:
            self.skipTest("no ruby here to read YAML with")
        return subprocess.run([ruby, "-ryaml", "-e", "YAML.parse(STDIN.read)"], input=text, text=True,
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT).stdout

    def test_every_workflow_is_yaml(self):
        for path in sorted([*WORKFLOWS.glob("*.yml"), *WORKFLOWS.glob("*.yaml")]):
            with self.subTest(path.name):
                self.assertEqual(self.broken(path.read_text()), "")

    def test_a_colon_in_an_unquoted_name_is_found(self):
        self.assertIn("SyntaxError", self.broken("steps:\n  - name: Check out (bootstrap: none)\n"))
        self.assertEqual(self.broken('steps:\n  - name: "Check out (bootstrap: none)"\n'), "")


if __name__ == "__main__":
    unittest.main(verbosity=1)
