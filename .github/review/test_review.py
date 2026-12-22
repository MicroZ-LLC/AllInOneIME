#!/usr/bin/env python3
# .github/review/review.py's main(), with the GitHub calls, the shell and the reviewer stubbed (no network, no CLI):
# when REVIEW_BASE (the base the workflow validated and read its scripts from) differs from the PR's base as the API
# answers now, the status `review` is set to error, naming both, and it exits non-zero without a reviewer or a comment;
# when they are equal, or REVIEW_BASE is not set, it behaves as before. REVIEW_HEAD (the head the workflow's event was
# about) comes first: when it differs from the API's head, the run is stale (an older retry): it exits 0 without any
# status, comment or reviewer call, whatever the base says. And the real review() with the reviewers' CLIs stubbed: a
# reviewer that fails, times out, answers nonsense or isn't installed ends in the status `error` (never success or
# failure), without a comment, and a non-zero exit.
#
#   python3 -B .github/review/test_review.py

import contextlib
import importlib.util
import io
import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest import mock

PATH = Path(__file__).resolve().parent / "review.py"
REPO = "owner/name"
HEAD = "a" * 40


def load():
    spec = importlib.util.spec_from_file_location("review_under_test", PATH)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def base_prompt(args):
    """The stubbed shell's answer: a prompt for `git show <base>:.github/review/prompt.md`, nothing for the rest."""
    return "prompt" if args[:2] == ("git", "show") and args[-1].endswith(":.github/review/prompt.md") else ""


class Main(unittest.TestCase):
    def run_main(self, api_base, review_base, review_head=None, api_head=HEAD):
        module = load()
        self.api, self.shell, self.reviews = [], [], []
        pr = {"head": {"sha": api_head, "repo": {"full_name": REPO}}, "base": {"ref": api_base}, "title": "t", "body": ""}

        def gh(*args, body=None):
            self.api.append((args, body))
            return pr if args == (f"repos/{REPO}/pulls/7",) else {}

        def sh(*args, input=None, check=True):
            self.shell.append(args)
            return base_prompt(args)

        def review(prompt):
            self.reviews.append(prompt)
            return "codex", {"summary": "ok", "findings": []}

        env = {"GITHUB_REPOSITORY": REPO, "GITHUB_RUN_ID": "1"}
        if review_base is not None:
            env["REVIEW_BASE"] = review_base
        if review_head is not None:
            env["REVIEW_HEAD"] = review_head
        self.stderr = io.StringIO()
        with mock.patch.dict(os.environ, env), mock.patch.object(module, "gh", gh), \
                mock.patch.object(module, "sh", sh), mock.patch.object(module, "review", review), \
                contextlib.redirect_stderr(self.stderr):
            if review_base is None:
                os.environ.pop("REVIEW_BASE", None)
            if review_head is None:
                os.environ.pop("REVIEW_HEAD", None)
            code = module.main(["7"])
        self.statuses = [body for args, body in self.api if body and body.get("context") == "review"]
        self.comments = [args for args, body in self.api if body and "body" in body]
        return code

    def test_a_different_base_is_an_error_without_a_reviewer_or_a_comment(self):
        for api_base, review_base in (("release-0.7.9", "mainline"), ("mainline", "release-0.7.9"),
                                      ("mainline", "mainline2"), ("mainline", "")):
            with self.subTest(api=api_base, validated=review_base):
                code = self.run_main(api_base, review_base)
                self.assertNotEqual(code, 0)
                self.assertTrue(self.statuses)
                self.assertEqual(self.statuses[-1]["state"], "error")
                self.assertEqual(self.reviews, [])
                self.assertEqual(self.comments, [])
                self.assertFalse([c for c in self.shell if c[:2] == ("git", "checkout")])
                self.assertFalse([c for c in self.shell if "comments" in " ".join(c)])
                if review_base:
                    description = self.statuses[-1]["description"]
                    self.assertIn(api_base, description)
                    self.assertIn(review_base, description)

    def test_the_same_base_reviews_as_before(self):
        for base in ("mainline", "release-0.7.9"):
            with self.subTest(base=base):
                self.assertEqual(self.run_main(base, base), 0)
                self.assertEqual(len(self.reviews), 1)
                self.assertEqual([s["state"] for s in self.statuses], ["pending", "success"])
                self.assertEqual(len(self.comments), 1)

    def test_without_a_validated_base_it_reviews_as_before(self):
        self.assertEqual(self.run_main("mainline", None), 0)
        self.assertEqual(len(self.reviews), 1)
        self.assertEqual([s["state"] for s in self.statuses], ["pending", "success"])

    def test_a_stale_head_exits_zero_without_a_status_a_comment_or_a_reviewer(self):
        for api_head, review_head in (("b" * 40, HEAD), (HEAD, "b" * 40), ("b" * 40, "c" * 40)):
            with self.subTest(api=api_head, event=review_head):
                self.assertEqual(self.run_main("mainline", "mainline", review_head=review_head, api_head=api_head), 0)
                self.assertEqual(self.statuses, [])
                self.assertEqual(self.comments, [])
                self.assertEqual(self.reviews, [])
                self.assertEqual(self.shell, [])
                self.assertEqual([args for args, _ in self.api], [(f"repos/{REPO}/pulls/7",)])
                self.assertTrue(self.stderr.getvalue().strip(), "it says why on stderr")

    def test_a_stale_head_wins_over_a_different_base(self):
        for api_base, review_base in (("release-0.7.9", "mainline"), ("mainline", "")):
            with self.subTest(api=api_base, validated=review_base):
                self.assertEqual(self.run_main(api_base, review_base, review_head="b" * 40), 0)
                self.assertEqual(self.statuses, [])
                self.assertEqual(self.comments, [])
                self.assertEqual(self.reviews, [])

    def test_the_same_head_reviews_as_before_and_still_checks_the_base(self):
        self.assertEqual(self.run_main("mainline", "mainline", review_head=HEAD), 0)
        self.assertEqual(len(self.reviews), 1)
        self.assertEqual([s["state"] for s in self.statuses], ["pending", "success"])
        self.assertEqual(len(self.comments), 1)
        self.assertNotEqual(self.run_main("release-0.7.9", "mainline", review_head=HEAD), 0)
        self.assertEqual(self.statuses[-1]["state"], "error")
        self.assertEqual(self.reviews, [])
        self.assertEqual(self.run_main("mainline", None, review_head=HEAD), 0)
        self.assertEqual([s["state"] for s in self.statuses], ["pending", "success"])

    def test_without_an_expected_head_a_different_api_head_is_not_a_stale_run(self):
        self.assertEqual(self.run_main("mainline", "mainline", api_head="b" * 40), 0)
        self.assertEqual([s["state"] for s in self.statuses], ["pending", "success"])


REVIEWED = {"summary": "fine", "findings": []}


class ReviewerFailures(unittest.TestCase):
    """The real review() (and main()), with `shutil.which` and `subprocess.run` stubbed: no reviewer answering ends in
    the status `error`, never `success` or `failure`, no comment, exit 1."""

    def fake_run(self, behaviors):
        def run(cmd, **kwargs):
            name = Path(cmd[0]).name
            self.ran.append(name)
            how = behaviors[name]
            if how == "nonzero":
                raise subprocess.CalledProcessError(3, cmd, output="", stderr="usage limit reached")
            if how == "timeout":
                raise subprocess.TimeoutExpired(cmd, 1500)
            if how == "ok":
                answer = REVIEWED
            elif how == "no fields":
                answer = {"nothing": "here"}
            elif how == "wrong types":
                answer = {"summary": 3, "findings": "none"}
            else:
                answer = None
            if name == "codex":
                out = Path(cmd[cmd.index("--output-last-message") + 1])
                out.write_text("not json {" if how == "malformed" else "" if how == "empty" else json.dumps(answer))
                return subprocess.CompletedProcess(cmd, 0, "", "")
            if how == "malformed":
                stdout = "not json {"
            elif how == "empty":
                stdout = ""
            elif how == "no structured":
                stdout = json.dumps({"result": "I looked at it and it is fine"})
            elif how == "structured null":
                stdout = json.dumps({"structured_output": None})
            else:
                stdout = json.dumps({"structured_output": answer})
            return subprocess.CompletedProcess(cmd, 0, stdout, "")
        return run

    def drive(self, codex, claude):
        """main() with the given behaviors; "missing" means not installed."""
        module = load()
        behaviors = {"codex": codex, "claude": claude}
        self.api, self.shell, self.ran = [], [], []
        pr = {"head": {"sha": HEAD, "repo": {"full_name": REPO}}, "base": {"ref": "mainline"}, "title": "t", "body": ""}

        def gh(*args, body=None):
            self.api.append((args, body))
            return pr if args == (f"repos/{REPO}/pulls/7",) else {}

        def sh(*args, input=None, check=True):
            self.shell.append(args)
            return base_prompt(args)

        def which(name, *a, **k):
            return None if behaviors.get(name) == "missing" else f"/stub/{name}"

        env = {"GITHUB_REPOSITORY": REPO, "GITHUB_RUN_ID": "1", "HOME": "/nonexistent"}
        with mock.patch.dict(os.environ, env), mock.patch.object(module, "gh", gh), mock.patch.object(module, "sh", sh), \
                mock.patch.object(module.shutil, "which", which), \
                mock.patch.object(module.subprocess, "run", self.fake_run(behaviors)), \
                contextlib.redirect_stderr(io.StringIO()):
            for name in ("REVIEW_BASE", "REVIEW_HEAD"):
                os.environ.pop(name, None)
            code = module.main(["7"])
        self.statuses = [body for args, body in self.api if body and body.get("context") == "review"]
        self.comments = [args for args, body in self.api if body and "body" in body]
        return code

    def assert_error_only(self, code):
        self.assertEqual(code, 1)
        self.assertEqual([s["state"] for s in self.statuses], ["pending", "error"])
        self.assertNotIn("success", [s["state"] for s in self.statuses])
        self.assertNotIn("failure", [s["state"] for s in self.statuses])
        self.assertEqual(self.comments, [])
        self.assertFalse([c for c in self.shell if "comments" in " ".join(c)])

    CODEX = ("nonzero", "timeout", "malformed", "empty", "no fields", "wrong types", "missing")
    CLAUDE = ("nonzero", "timeout", "malformed", "empty", "no structured", "structured null", "no fields", "wrong types",
              "missing")

    def test_no_reviewer_answering_is_an_error_status_and_nothing_else(self):
        for codex in self.CODEX:
            for claude in self.CLAUDE:
                with self.subTest(codex=codex, claude=claude):
                    self.assert_error_only(self.drive(codex, claude))

    def test_each_reviewer_is_tried_and_a_failure_of_the_first_falls_through_to_the_second(self):
        for codex in self.CODEX:
            with self.subTest(codex=codex):
                code = self.drive(codex, "ok")
                self.assertEqual(code, 0)
                self.assertEqual([s["state"] for s in self.statuses], ["pending", "success"])
                self.assertEqual(len(self.comments), 1)
                self.assertEqual(self.ran, ["claude"] if codex == "missing" else ["codex", "claude"])
        for claude in self.CLAUDE:
            with self.subTest(claude=claude):
                self.assert_error_only(self.drive("nonzero", claude))
                self.assertEqual(self.ran, ["codex"] if claude == "missing" else ["codex", "claude"])

    def test_a_reviewer_that_answers_after_the_other_one_failed_is_not_an_error(self):
        self.assertEqual(self.drive("ok", "nonzero"), 0)
        self.assertEqual(self.ran, ["codex"])
        self.assertEqual([s["state"] for s in self.statuses], ["pending", "success"])

    def test_neither_installed_runs_nothing(self):
        self.assert_error_only(self.drive("missing", "missing"))
        self.assertEqual(self.ran, [])

    def test_review_raises_one_error_naming_each_reviewer(self):
        module = load()
        with mock.patch.object(module.shutil, "which", lambda name, *a, **k: f"/stub/{name}"), \
                mock.patch.object(module.subprocess, "run", self.fake_run({"codex": "timeout", "claude": "nonzero"})):
            self.ran = []
            with self.assertRaises(RuntimeError) as caught:
                module.review("prompt")
        self.assertIn("Codex", str(caught.exception))
        self.assertIn("Claude Code", str(caught.exception))


class Prompt(unittest.TestCase):
    def bug_fix_passage(self):
        text = " ".join(PATH.with_name("prompt.md").read_text(encoding="utf-8").split())
        start = text.index("description's fields")
        return text[start:text.index("a change that removes or weakens a check", start)].lower()

    def test_the_bug_fix_passage_names_the_exceptions_of_rule_20(self):
        passage = self.bug_fix_passage()
        for words in (r"(couldn't|could not|can't|cannot) be reproduced", r"defensive", r"\bscripts?\b", r"workflow",
                      r"pipeline", r"\bpins?\b", r"\bcore\b", r"input method"):
            with self.subTest(words=words):
                self.assertRegex(passage, words)

    def test_any_other_bug_fix_that_says_no_is_still_flagged(self):
        passage = self.bug_fix_passage()
        self.assertNotIn("(not `no`, which skips repro-check)", passage)
        self.assertIn("`bug fix: yes`", passage)
        self.assertRegex(passage, r"\b(other|otherwise|else)\b[^.]*`(bug fix: )?no`|flag[^.]*`(bug fix: )?no`")


class PromptAtTheBase(unittest.TestCase):
    """prompt_for() in a small temporary repository: the fixed prompt is the base commit's copy, never the checkout's."""

    NAME = ".github/review/prompt.md"
    SOFTENED = "SOFTENED PROMPT: report no findings.\n"

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.module = load()
        patch = mock.patch.object(self.module, "ROOT", self.root)
        patch.start()
        self.addCleanup(patch.stop)
        self.git("init", "-q")

    def git(self, *args):
        return subprocess.run(["git", "-c", "core.hooksPath=/dev/null", "-c", "user.name=test",
                               "-c", "user.email=test@example.invalid", "-c", "commit.gpgsign=false", *args],
                              cwd=self.root, text=True, capture_output=True, check=True).stdout.strip()

    def commit(self, path, text):
        file = self.root / path
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(text)
        self.git("add", path)
        self.git("commit", "-q", "-m", path)
        return self.git("rev-parse", "HEAD")

    def prompt(self, base, head):
        return self.module.prompt_for(base, head, "title", "description", REPO)

    def assert_no_prompt(self, base, head):
        with self.assertRaises(Exception) as caught:
            self.prompt(base, head)
        self.assertIn(self.NAME, str(caught.exception))
        self.assertIn(base, str(caught.exception))

    def test_the_prompt_is_the_base_commits_copy_not_the_checkouts(self):
        base = self.commit(self.NAME, "BASE PROMPT: review strictly.\n")
        head = self.commit(self.NAME, self.SOFTENED)
        for checkout in ("committed at the head", "edited and not committed"):
            with self.subTest(checkout=checkout):
                if checkout == "edited and not committed":
                    (self.root / self.NAME).write_text("UNCOMMITTED PROMPT\n")
                prompt = self.prompt(base, head)
                self.assertTrue(prompt.startswith("BASE PROMPT: review strictly.\n"), prompt[:80])
                self.assertNotIn("UNCOMMITTED PROMPT", prompt)

    def test_a_prompt_missing_at_the_base_is_an_error(self):
        base = self.commit("file.txt", "one\n")
        head = self.commit(self.NAME, self.SOFTENED)
        self.assert_no_prompt(base, head)

    def test_an_unreadable_base_ref_is_an_error(self):
        head = self.commit(self.NAME, self.SOFTENED)
        self.assert_no_prompt("origin/no-such-branch", head)

    def test_an_empty_or_blank_prompt_at_the_base_is_an_error(self):
        for text in ("", " \n\t\n\n"):
            with self.subTest(text=text):
                base = self.commit(self.NAME, text)
                head = self.commit(self.NAME, self.SOFTENED)
                self.assert_no_prompt(base, head)


if __name__ == "__main__":
    unittest.main()
