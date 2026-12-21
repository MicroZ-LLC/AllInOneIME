#!/usr/bin/env python3
# .github/review/review.py's main(), with the GitHub calls, the shell and the reviewer stubbed (no network, no CLI):
# when REVIEW_BASE (the base the workflow validated and read its scripts from) differs from the PR's base as the API
# answers now, the status `review` is set to error, naming both, and it exits non-zero without a reviewer or a comment;
# when they are equal, or REVIEW_BASE is not set, it behaves as before.
#
#   python3 -B .github/review/test_review.py

import importlib.util
import os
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


class Main(unittest.TestCase):
    def run_main(self, api_base, review_base):
        module = load()
        self.api, self.shell, self.reviews = [], [], []
        pr = {"head": {"sha": HEAD, "repo": {"full_name": REPO}}, "base": {"ref": api_base}, "title": "t", "body": ""}

        def gh(*args, body=None):
            self.api.append((args, body))
            return pr if args == (f"repos/{REPO}/pulls/7",) else {}

        def sh(*args, input=None, check=True):
            self.shell.append(args)
            return ""

        def review(prompt):
            self.reviews.append(prompt)
            return "codex", {"summary": "ok", "findings": []}

        env = {"GITHUB_REPOSITORY": REPO, "GITHUB_RUN_ID": "1"}
        if review_base is not None:
            env["REVIEW_BASE"] = review_base
        with mock.patch.dict(os.environ, env), mock.patch.object(module, "gh", gh), \
                mock.patch.object(module, "sh", sh), mock.patch.object(module, "review", review):
            if review_base is None:
                os.environ.pop("REVIEW_BASE", None)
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


if __name__ == "__main__":
    unittest.main()
