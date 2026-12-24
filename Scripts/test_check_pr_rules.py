import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(HERE, "check-pr-rules.py")

GIT_ENV = dict(GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_NOSYSTEM="1", GIT_AUTHOR_NAME="test",
               GIT_COMMITTER_NAME="test", GIT_AUTHOR_EMAIL="test@example.invalid",
               GIT_COMMITTER_EMAIL="test@example.invalid")
DROPPED = ("GIT_DIR", "GIT_INDEX_FILE", "GIT_WORK_TREE", "GIT_COMMON_DIR", "GIT_PREFIX", "GH_TOKEN", "GITHUB_TOKEN",
           "GITHUB_OUTPUT", "OPENAI_API_KEY", "BASE")
OUTPUT_LINE = re.compile(r"^(repro=(true|false)|pr=\d+|base=[A-Za-z0-9._/-]+|draft=(true|false)|"
                         r"tests=[A-Za-z0-9_.,/():\- ]*)$")
TEAMS = "MicroZ-LLC/AllInOneIME-Core"
OWNER_LABEL = "owner-design-ok"
FAKE_GH = "#!/bin/sh\ntouch \"$FAKE_GH_MARKER\"\nexit 99\n"

tmp_root = ""
fake_gh_dir = ""
fake_gh_marker = ""


def setUpModule():
    global tmp_root, fake_gh_dir, fake_gh_marker
    tmp_root = tempfile.mkdtemp(prefix="pr-rules-test-")
    fake_gh_dir = os.path.join(tmp_root, "fake-gh")
    fake_gh_marker = os.path.join(tmp_root, "gh-was-called")
    os.makedirs(fake_gh_dir)
    path = os.path.join(fake_gh_dir, "gh")
    with open(path, "w") as handle:
        handle.write(FAKE_GH)
    os.chmod(path, 0o755)


def tearDownModule():
    shutil.rmtree(tmp_root, ignore_errors=True)


def clean_env(**extra):
    env = {k: v for k, v in os.environ.items() if k not in DROPPED}
    env.update(GIT_ENV)
    env["PATH"] = fake_gh_dir + os.pathsep + env.get("PATH", "")
    env["FAKE_GH_MARKER"] = fake_gh_marker
    env.update(extra)
    return env


def run_script(*args, cwd=None, env=None):
    ran = subprocess.run([sys.executable, "-B", SCRIPT, *args], cwd=cwd, env=env or clean_env(),
                         capture_output=True, text=True, timeout=120)
    return Ran(ran.returncode, ran.stdout + ran.stderr)


class Ran:
    def __init__(self, code, text):
        self.code = code
        self.text = text

    @property
    def lines(self):
        return self.text.splitlines()


def git(cwd, *args):
    ran = subprocess.run(["git", *args], cwd=cwd, env=clean_env(), capture_output=True, text=True)
    if ran.returncode:
        raise AssertionError("git %s: %s" % (" ".join(args), ran.stdout + ran.stderr))
    return ran.stdout.strip()


def read_outputs(path):
    if not os.path.exists(path):
        return {}
    found = {}
    with open(path) as handle:
        for line in handle.read().splitlines():
            key, _, value = line.partition("=")
            found[key] = value
    return found


def fields(bug="no", repro="none", follow="none", why=None):
    lines = ["Closes #1.", "", "Bug fix: " + bug, "Reproduction test: " + repro, "Follow-up of: " + follow]
    if why is not None:
        lines.append("Why the last fix didn't hold: " + why)
    return "\n".join(lines) + "\n"


class FollowUpCase(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(dir=tmp_root)
        self.fixtures = os.path.join(self.tmp, "fixtures")
        os.makedirs(self.fixtures)
        self.output = os.path.join(self.tmp, "output")
        if os.path.exists(fake_gh_marker):
            os.remove(fake_gh_marker)

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def fixture(self, repo, number, **values):
        folder = os.path.join(self.fixtures, *repo.split("/"))
        os.makedirs(folder, exist_ok=True)
        if "label_events" not in values and any(label.lower() == OWNER_LABEL for label in values.get("labels", [])):
            values["label_events"] = [{"event": "labeled", "label": OWNER_LABEL, "actor": "owner"}]
            if not os.path.exists(os.path.join(folder, "roles.json")):
                self.roles(repo, {"owner": "admin"})
        with open(os.path.join(folder, "%s.json" % number), "w") as handle:
            json.dump(values, handle)

    def roles(self, repo, mapping):
        folder = os.path.join(self.fixtures, *repo.split("/"))
        os.makedirs(folder, exist_ok=True)
        with open(os.path.join(folder, "roles.json"), "w") as handle:
            json.dump(mapping, handle)

    def follow_up(self, *args, repo="acme/core"):
        if os.path.exists(self.output):
            os.remove(self.output)
        ran = run_script("follow-up", "--repo", repo, "--fixtures", self.fixtures, "--output", self.output, *args)
        ran.out = read_outputs(self.output)
        return ran

    def check_body(self, body, labels=None, pr=None):
        path = os.path.join(self.tmp, "body.md")
        with open(path, "w") as handle:
            handle.write(body)
        args = ["--body-file", path]
        if labels is not None:
            args += ["--labels", labels]
        if pr is not None:
            args += ["--pr", str(pr)]
        return self.follow_up(*args)

    def check_pr(self, number, repo="acme/core"):
        return self.follow_up("--pr", str(number), repo=repo)

    def old_pr(self, number, repo="acme/core"):
        self.fixture(repo, number, body="Some old change.", merged=True, state="closed")

    def two_deep(self):
        self.fixture("acme/core", 5, body=fields(follow="#4"), merged=True, state="closed")
        self.old_pr(4)

    def assertFails(self, ran, *phrases):
        self.assertEqual(ran.code, 1, ran.text)
        self.assertTrue(any(line.startswith("::error::") for line in ran.lines), ran.text)
        for phrase in phrases:
            self.assertIn(phrase.lower(), ran.text.lower())

    def assertPasses(self, ran):
        self.assertEqual(ran.code, 0, ran.text)
        self.assertFalse(any(line.startswith("::error::") for line in ran.lines), ran.text)


class FieldParsing(FollowUpCase):
    def test_plain_fields_of_a_non_bug_fix_pass(self):
        ran = self.check_body(fields())
        self.assertPasses(ran)
        self.assertEqual(ran.out.get("repro"), "false")

    def test_a_bug_fix_with_a_named_test_asks_for_the_reproduction(self):
        ran = self.check_body(fields(bug="yes", repro="Issue9Tests"))
        self.assertPasses(ran)
        self.assertEqual(ran.out.get("repro"), "true")
        self.assertEqual(ran.out.get("tests", "").split(), ["Issue9Tests"])

    def test_bullets_and_bold_markers_are_dropped(self):
        for body in ("- Bug fix: no\n- Reproduction test: none\n- Follow-up of: none\n",
                     "* **Bug fix:** no\n+ **Reproduction test:** none\n- **Follow-up of:** none\n",
                     "**Bug fix**: no\n__Reproduction test__: none\n__Follow-up of__: none\n"):
            with self.subTest(body=body):
                self.assertPasses(self.check_body(body))

    def test_case_and_runs_of_spaces_do_not_matter(self):
        for body in ("BUG FIX: NO\nreproduction TEST: None\nFOLLOW-UP OF: NONE\n",
                     "Bug   fix:   no\nReproduction    test: none\nFollow-up   of:  none\n",
                     "Bug fix: no.\nReproduction test: none\nFollow-up of: none.\n"):
            with self.subTest(body=body):
                self.assertPasses(self.check_body(body))

    def test_the_plural_reproduction_tests_is_the_same_field(self):
        ran = self.check_body("Bug fix: yes\nReproduction tests: A, B\nFollow-up of: none\n")
        self.assertPasses(ran)
        self.assertEqual(ran.out.get("tests", "").split(), ["A", "B"])

    def test_yes_with_a_trailing_dot_is_accepted(self):
        ran = self.check_body("Bug fix: yes.\nReproduction test: Foo\nFollow-up of: none\n")
        self.assertPasses(ran)
        self.assertEqual(ran.out.get("repro"), "true")

    def test_lines_in_code_comments_quotes_and_indents_are_ignored(self):
        ignored = {
            "fence": "```\nBug fix: yes\nReproduction test: Fake\nFollow-up of: #1\n```",
            "tilde fence": "~~~\nBug fix: yes\nReproduction test: Fake\n~~~",
            "one-line comment": "<!-- Bug fix: yes -->",
            "multi-line comment": "<!--\nBug fix: yes\nReproduction test: Fake\nFollow-up of: #1\n-->",
            "quote": "> Bug fix: yes\n> Reproduction test: Fake",
            "indent": "    Bug fix: yes\n    Reproduction test: Fake",
        }
        real = "Bug fix: no\nReproduction test: none\nFollow-up of: none\n"
        for name, text in ignored.items():
            with self.subTest(ignored=name, where="before"):
                ran = self.check_body(text + "\n\n" + real)
                self.assertPasses(ran)
                self.assertEqual(ran.out.get("repro"), "false")
            with self.subTest(ignored=name, where="after"):
                self.assertPasses(self.check_body(real + "\n" + text + "\n"))
            with self.subTest(ignored=name, where="alone"):
                self.assertFails(self.check_body(text + "\n"))

    def test_a_field_twice_is_an_error_even_with_the_same_value(self):
        for body in (fields() + "Bug fix: no\n", fields() + "Follow-up of: none\n",
                     fields(bug="yes", repro="A") + "Reproduction test: A\n",
                     fields(bug="yes", repro="A") + "Bug fix: yes\n"):
            with self.subTest(body=body):
                self.assertFails(self.check_body(body))

    def test_the_template_value_is_an_error(self):
        self.assertFails(self.check_body("Bug fix: yes or no\nReproduction test: none\nFollow-up of: none\n"))

    def test_other_bug_fix_values_are_errors(self):
        for value in ("maybe", "", "yes please", "true", "n"):
            with self.subTest(value=value):
                self.assertFails(self.check_body("Bug fix: %s\nReproduction test: none\nFollow-up of: none\n" % value))

    def test_a_missing_bug_fix_line_is_an_error(self):
        self.assertFails(self.check_body("Reproduction test: none\nFollow-up of: none\n"), "Bug fix")

    def test_a_bug_fix_without_a_test_is_an_error(self):
        self.assertFails(self.check_body("Bug fix: yes\nReproduction test: none\nFollow-up of: none\n"),
                         "Reproduction test")
        self.assertFails(self.check_body("Bug fix: yes\nFollow-up of: none\n"), "Reproduction test")

    def test_names_are_split_on_commas_semicolons_and_spaces_and_lose_backticks(self):
        ran = self.check_body("Bug fix: yes\nReproduction test: `Alpha`, Beta;Gamma/run()  `Delta.Suite/f(_:)`\n"
                              "Follow-up of: none\n")
        self.assertPasses(ran)
        self.assertEqual(ran.out.get("tests", "").split(), ["Alpha", "Beta", "Gamma/run()", "Delta.Suite/f(_:)"])

    def test_every_documented_name_form_is_accepted(self):
        for name in ("func", "func()", "func(_:)", "Suite", "Suite/func", "Outer/Inner/func", "Module.Suite/func(_:)",
                     "_hidden", "a1"):
            with self.subTest(name=name):
                ran = self.check_body("Bug fix: yes\nReproduction test: %s\nFollow-up of: none\n" % name)
                self.assertPasses(ran)
                self.assertEqual(ran.out.get("tests", "").split(), [name])

    def test_bad_names_are_errors(self):
        for name in ("foo-bar", "1abc", "a/", "/a", "$(touch x)", "a(b", "a()b", "a.", ".a", "a//b", "a(x y)",
                     "Fine, bad-name", "a b(c"):
            with self.subTest(name=name, bug="yes"):
                ran = self.check_body("Bug fix: yes\nReproduction test: %s\nFollow-up of: none\n" % name)
                self.assertFails(ran)
                self.assertEqual(ran.out.get("repro", "false"), "false")
            with self.subTest(name=name, bug="no"):
                ran = self.check_body("Bug fix: no\nReproduction test: %s\nFollow-up of: none\n" % name)
                self.assertPasses(ran)
                self.assertEqual(ran.out.get("repro"), "false")
                self.assertEqual(ran.out.get("tests", "").split(), [])

    def test_a_non_bug_fix_may_write_free_text_after_reproduction_test(self):
        ran = self.check_body("Bug fix: no\nReproduction test: Scripts/test_check_pr_rules.py\nFollow-up of: none\n")
        self.assertPasses(ran)
        self.assertEqual(ran.out.get("repro"), "false")
        self.assertEqual(ran.out.get("tests", "").split(), [])

    def test_a_bug_fix_with_a_file_path_as_its_test_is_an_error(self):
        ran = self.check_body("Bug fix: yes\nReproduction test: Scripts/test_check_pr_rules.py\nFollow-up of: none\n")
        self.assertFails(ran)
        self.assertNotEqual(ran.out.get("repro"), "true")

    def test_none_is_an_empty_list(self):
        ran = self.check_body(fields(bug="no", repro="none"))
        self.assertPasses(ran)
        self.assertEqual(ran.out.get("tests", "").split(), [])

    def test_a_missing_follow_up_line_is_an_error(self):
        self.assertFails(self.check_body("Bug fix: no\nReproduction test: none\n"), "Follow-up of")

    def test_follow_up_forms_that_link_a_merged_pr(self):
        self.old_pr(5)
        self.old_pr(5, repo="acme/app")
        for value in ("#5", "#5.", "acme/app#5", "https://github.com/acme/app/pull/5", "acme/core#5"):
            with self.subTest(value=value):
                ran = self.check_body(fields(follow=value))
                self.assertPasses(ran)

    def test_follow_up_none_forms(self):
        for value in ("none", "None", "none."):
            with self.subTest(value=value):
                self.assertPasses(self.check_body(fields(follow=value)))

    def test_bad_follow_up_values_are_errors(self):
        self.old_pr(5)
        self.old_pr(6)
        for value in ("see #5", "#5 #6", "#5, #6", "#abc", "5", "", "https://example.com/acme/core/pull/5",
                      "https://github.com/acme/core/issues/5", "acme#5", "#5/x", "yes"):
            with self.subTest(value=value):
                self.assertFails(self.check_body(fields(follow=value)))

    def test_a_link_is_not_a_chain_depth_two_unless_the_linked_pr_links_on(self):
        self.old_pr(5)
        self.assertPasses(self.check_body(fields(follow="#5")))

    def test_placeholder_why_texts_count_as_empty(self):
        self.two_deep()
        for why in ("none", "None", "none.", "n/a", "N/A", "N/A.", "TBD.", "-", "…", "...", "tbd", "TBD", "", "   "):
            with self.subTest(why=why):
                self.assertFails(self.check_body(fields(follow="#5", why=why)), "Why the last fix")

    def test_a_real_why_satisfies_the_second_follow_up(self):
        self.two_deep()
        self.assertPasses(self.check_body(fields(follow="#5", why="the first fix covered only the Return key")))

    def test_the_why_may_use_a_curly_apostrophe_and_any_case(self):
        self.two_deep()
        for line in ("Why the last fix didn’t hold: it missed the Tab key",
                     "WHY THE LAST FIX DIDN'T HOLD: it missed the Tab key",
                     "Why the last fix did not hold: it missed the Tab key",
                     "- **Why the last fix didn't hold:** it missed the Tab key"):
            with self.subTest(line=line):
                self.assertPasses(self.check_body(fields(follow="#5") + line + "\n"))

    def test_the_why_runs_over_following_lines_up_to_a_blank_line(self):
        self.two_deep()
        body = fields(follow="#5") + "Why the last fix didn't hold:\nit missed the Tab key\nand the arrows\n\nMore text.\n"
        self.assertPasses(self.check_body(body))
        body = fields(follow="#5") + "Why the last fix didn't hold: first\nsecond\n"
        self.assertPasses(self.check_body(body))

    def test_a_why_before_the_other_fields_stops_at_the_next_field_line(self):
        self.two_deep()
        body = "Why the last fix didn't hold:\nBug fix: no\nReproduction test: none\nFollow-up of: #5\n"
        self.assertFails(self.check_body(body), "Why the last fix")

    def test_an_empty_why_before_the_manual_verification_line_stays_empty(self):
        self.two_deep()
        for line in ("Needs manual verification: no", "needs MANUAL verification: yes/no (on-screen-only behaviour)",
                     "- **Needs manual verification:** yes", "__Needs manual verification__: maybe",
                     "Needs manual verification:"):
            with self.subTest(line=line):
                body = fields(follow="#5") + "Why the last fix didn't hold:\n%s\n" % line
                self.assertFails(self.check_body(body), "Why the last fix")

    def test_an_empty_why_before_a_heading_stays_empty(self):
        self.two_deep()
        for heading in ("# Notes", "## For CI", "###### Small", "##"):
            with self.subTest(heading=heading):
                body = fields(follow="#5") + "Why the last fix didn't hold:\n%s\nMore text.\n" % heading
                self.assertFails(self.check_body(body), "Why the last fix")

    def test_a_why_keeps_only_its_own_text_before_a_field_or_a_heading(self):
        module = load_script()
        for line in ("Needs manual verification: no", "**Needs manual verification:** yes", "## Notes", "###"):
            with self.subTest(line=line):
                body = fields(follow="#5") + "Why the last fix didn't hold: it missed Tab\nand arrows\n%s\n" % line
                self.assertEqual(module.parse_fields(body).why, "it missed Tab\nand arrows")

    def test_a_why_line_that_only_looks_like_a_heading_is_text(self):
        self.two_deep()
        for line in ("#27 missed it", "####### seven marks", "##no space"):
            with self.subTest(line=line):
                body = fields(follow="#5") + "Why the last fix didn't hold:\n%s\n" % line
                self.assertPasses(self.check_body(body))

    def test_the_manual_verification_line_is_never_an_error(self):
        for extra in ("Needs manual verification: whatever\n",
                      "Needs manual verification: yes\nNeeds manual verification: no\n"):
            with self.subTest(extra=extra):
                self.assertPasses(self.check_body(fields() + extra))

    def test_a_why_in_a_code_block_does_not_count(self):
        self.two_deep()
        body = fields(follow="#5") + "```\nWhy the last fix didn't hold: it missed the Tab key\n```\n"
        self.assertFails(self.check_body(body), "Why the last fix")

    def test_a_why_is_not_needed_at_depth_one(self):
        self.old_pr(5)
        self.assertPasses(self.check_body(fields(follow="#5")))

    def test_every_error_says_to_rerun_the_job(self):
        ran = self.check_body("nothing here\n")
        self.assertFails(ran)
        for line in ran.lines:
            if line.startswith("::error::"):
                self.assertIn("re-run the job follow-up-check", line)

    def test_usage_without_a_pr_source_exits_two(self):
        ran = run_script("follow-up", "--repo", "acme/core", "--fixtures", self.fixtures)
        self.assertEqual(ran.code, 2, ran.text)

    def test_no_gh_is_called_with_fixtures(self):
        self.check_body(fields())
        self.fixture("acme/core", 3, body=fields())
        self.check_pr(3)
        self.assertFalse(os.path.exists(fake_gh_marker))


class Chains(FollowUpCase):
    def test_the_outputs_describe_the_pr(self):
        self.fixture("acme/core", 12, body=fields(bug="yes", repro="Issue12Tests"), base="release-0.7.9", draft=True,
                     head_sha="a" * 40)
        ran = self.check_pr(12)
        self.assertPasses(ran)
        self.assertEqual((ran.out.get("repro"), ran.out.get("tests"), ran.out.get("pr"), ran.out.get("base"),
                          ran.out.get("draft")), ("true", "Issue12Tests", "12", "release-0.7.9", "true"))

    def test_a_non_follow_up_prints_so(self):
        self.fixture("acme/core", 12, body=fields())
        ran = self.check_pr(12)
        self.assertPasses(ran)
        self.assertIn("Not a follow-up", ran.text)
        self.assertEqual(ran.out.get("repro"), "false")
        self.assertEqual(ran.out.get("draft"), "false")

    def test_a_missing_bug_fix_line_in_a_pr_fails(self):
        self.fixture("acme/core", 12, body="Follow-up of: none\n")
        self.assertFails(self.check_pr(12), "Bug fix")

    def test_a_missing_follow_up_line_in_a_pr_fails(self):
        self.fixture("acme/core", 12, body="Bug fix: no\nReproduction test: none\n")
        self.assertFails(self.check_pr(12), "Follow-up of")

    def test_an_empty_body_fails(self):
        self.fixture("acme/core", 12, body="")
        self.assertFails(self.check_pr(12))

    def test_outputs_are_written_even_when_the_chain_check_fails(self):
        self.fixture("acme/core", 12, body=fields(bug="yes", repro="Issue12Tests A_b", follow="#7"),
                     base="mainline")
        ran = self.check_pr(12)
        self.assertFails(ran)
        self.assertEqual((ran.out.get("repro"), ran.out.get("tests"), ran.out.get("pr"), ran.out.get("base")),
                         ("true", "Issue12Tests A_b", "12", "mainline"))

    def test_a_linked_number_with_no_fixture_is_an_error(self):
        self.fixture("acme/core", 12, body=fields(follow="#7"))
        self.assertFails(self.check_pr(12), "#7")

    def test_a_link_in_the_middle_with_no_fixture_is_an_error(self):
        self.fixture("acme/core", 12, body=fields(follow="#7", why="x"))
        self.fixture("acme/core", 7, body=fields(follow="#6"), merged=True)
        self.assertFails(self.check_pr(12), "#6")

    def test_a_loop_is_an_error(self):
        self.fixture("acme/core", 10, body=fields(follow="#11", why="x"))
        self.fixture("acme/core", 11, body=fields(follow="#10"), merged=True)
        self.assertFails(self.check_pr(10), "loop")

    def test_a_loop_among_linked_prs_is_an_error(self):
        self.fixture("acme/core", 10, body=fields(follow="#11", why="x"))
        self.fixture("acme/core", 11, body=fields(follow="#12"), merged=True)
        self.fixture("acme/core", 12, body=fields(follow="#11"), merged=True)
        self.assertFails(self.check_pr(10), "loop")

    def test_a_pr_that_follows_itself_is_an_error(self):
        self.fixture("acme/core", 10, body=fields(follow="#10"))
        self.assertFails(self.check_pr(10), "loop")

    def test_a_dry_run_body_that_links_back_to_the_named_pr_is_a_loop(self):
        self.fixture("acme/core", 10, body="")
        self.fixture("acme/core", 11, body=fields(follow="#10"), merged=True)
        self.assertFails(self.check_body(fields(follow="#11", why="x"), pr=10), "loop")

    def test_a_cross_repository_link_reads_the_other_repository(self):
        self.fixture("acme/core", 10, body=fields(follow="acme/app#9", why="the first fix missed it"))
        self.fixture("acme/app", 9, body=fields(follow="#4"), merged=True)
        self.fixture("acme/app", 4, body="An old change.", merged=True)
        self.assertPasses(self.check_pr(10))

    def test_a_cross_repository_hash_means_the_linked_repository(self):
        self.fixture("acme/core", 10, body=fields(follow="acme/app#9", why="the first fix missed it"))
        self.fixture("acme/app", 9, body=fields(follow="#4"), merged=True)
        self.fixture("acme/core", 4, body="An old change.", merged=True)
        self.assertFails(self.check_pr(10), "#4")

    def test_a_cross_repository_url_link_works_the_same(self):
        self.fixture("acme/core", 10, body=fields(follow="https://github.com/acme/app/pull/9", why="missed it"))
        self.fixture("acme/app", 9, body=fields(follow="#4"), merged=True)
        self.fixture("acme/app", 4, body="An old change.", merged=True)
        self.assertPasses(self.check_pr(10))

    def test_a_linked_old_pr_without_fields_ends_the_chain(self):
        self.fixture("acme/core", 10, body=fields(follow="#5"))
        self.fixture("acme/core", 5, body="Fixes the thing.\n\nNo template here.", merged=True)
        self.assertPasses(self.check_pr(10))

    def test_a_linked_pr_with_follow_up_none_ends_the_chain(self):
        self.fixture("acme/core", 10, body=fields(follow="#5"))
        self.fixture("acme/core", 5, body=fields(), merged=True)
        self.assertPasses(self.check_pr(10))

    def test_twenty_links_are_fine_and_twenty_one_are_an_error(self):
        for number in range(80, 100):
            self.fixture("acme/core", number, body=fields(follow="#%d" % (number - 1)), merged=True)
        self.fixture("acme/core", 80, body="Old change.", merged=True)
        self.fixture("acme/core", 100, body=fields(follow="#99", why="x"), labels=["owner-design-ok"])
        self.assertPasses(self.check_pr(100))
        self.fixture("acme/core", 79, body="Older change.", merged=True)
        self.fixture("acme/core", 80, body=fields(follow="#79"), merged=True)
        ran = self.check_pr(100)
        self.assertFails(ran, "20")

    def test_depth_two_needs_the_why_and_depth_three_the_label(self):
        self.old_pr(1)
        self.fixture("acme/core", 2, body=fields(follow="#1"), merged=True)
        self.fixture("acme/core", 3, body=fields(follow="#2"), merged=True)
        self.fixture("acme/core", 4, body=fields(follow="#3"), merged=True)
        for number, why, labels, passes in ((1, None, [], True), (2, None, [], False), (2, "x", [], True),
                                            (3, "x", [], False), (3, None, ["owner-design-ok"], False),
                                            (3, "x", ["owner-design-ok"], True), (3, "x", ["other"], False),
                                            (4, "x", ["owner-design-ok"], True), (4, "x", [], False)):
            with self.subTest(pr=number, why=why, labels=labels):
                self.fixture("acme/core", 9, body=fields(follow="#%d" % number, why=why), labels=labels)
                ran = self.check_pr(9)
                self.assertEqual(ran.code, 0 if passes else 1, ran.text)

    def test_labels_option_overrides_the_prs_labels(self):
        self.old_pr(1)
        self.fixture("acme/core", 2, body=fields(follow="#1"), merged=True)
        self.fixture("acme/core", 3, body=fields(follow="#2"), merged=True)
        self.fixture("acme/core", 9, body=fields(follow="#3", why="x"), labels=[])
        self.assertFails(self.check_pr(9), "owner-design-ok")
        self.assertPasses(self.follow_up("--pr", "9", "--labels", "bug,owner-design-ok"))
        self.fixture("acme/core", 9, body=fields(follow="#3", why="x"), labels=["owner-design-ok"])
        self.assertFails(self.follow_up("--pr", "9", "--labels", "bug"), "owner-design-ok")

    def test_body_file_with_labels_checks_the_label(self):
        self.old_pr(1)
        self.fixture("acme/core", 2, body=fields(follow="#1"), merged=True)
        self.fixture("acme/core", 3, body=fields(follow="#2"), merged=True)
        body = fields(follow="#3", why="the first two fixes missed the focus")
        self.assertFails(self.check_body(body), "owner-design-ok")
        self.assertPasses(self.check_body(body, labels="owner-design-ok"))


class OwnerLabel(FollowUpCase):
    def setUp(self):
        super().setUp()
        self.old_pr(1)
        self.fixture("acme/core", 2, body=fields(follow="#1"), merged=True)
        self.fixture("acme/core", 3, body=fields(follow="#2"), merged=True)

    def depth_three(self, labels=(OWNER_LABEL,), events=None):
        values = dict(body=fields(follow="#3", why="the first two fixes missed the focus"), labels=list(labels))
        if events is not None:
            values["label_events"] = [{"event": "labeled", "label": OWNER_LABEL, "actor": actor} for actor in events]
        self.fixture("acme/core", 9, **values)
        return self.check_pr(9)

    def test_a_label_added_by_an_admin_passes(self):
        self.roles("acme/core", {"boss": "admin"})
        self.assertPasses(self.depth_three(events=["boss"]))

    def test_a_label_added_by_a_non_admin_is_an_error_naming_the_login(self):
        for role in ("write", "maintain", "triage", "read"):
            with self.subTest(role=role):
                self.roles("acme/core", {"helper": role})
                ran = self.depth_three(events=["helper"])
                self.assertFails(ran, "helper", "admin")

    def test_a_label_without_any_labeled_event_is_an_error(self):
        self.roles("acme/core", {"boss": "admin"})
        self.assertFails(self.depth_three(events=[]), OWNER_LABEL)

    def test_an_actor_with_no_role_is_an_error(self):
        self.roles("acme/core", {})
        self.assertFails(self.depth_three(events=["stranger"]), "stranger")

    def test_the_latest_labeled_event_counts(self):
        self.roles("acme/core", {"boss": "admin", "helper": "write"})
        self.assertFails(self.depth_three(events=["boss", "helper"]), "helper")
        self.assertPasses(self.depth_three(events=["helper", "boss"]))

    def test_other_labels_events_do_not_count(self):
        self.roles("acme/core", {"boss": "admin"})
        events = [{"event": "labeled", "label": "bug", "actor": "boss"}]
        self.fixture("acme/core", 9, body=fields(follow="#3", why="x"), labels=[OWNER_LABEL], label_events=events)
        self.assertFails(self.check_pr(9), OWNER_LABEL)

    def test_the_label_name_compares_case_insensitively(self):
        self.roles("acme/core", {"boss": "admin"})
        events = [{"event": "labeled", "label": "OWNER-Design-OK", "actor": "boss"}]
        self.fixture("acme/core", 9, body=fields(follow="#3", why="x"), labels=["Owner-Design-Ok"],
                     label_events=events)
        self.assertPasses(self.check_pr(9))

    def test_a_local_label_option_skips_the_actor_check(self):
        self.fixture("acme/core", 9, body=fields(follow="#3", why="x"), labels=[], label_events=[])
        self.assertPasses(self.follow_up("--pr", "9", "--labels", OWNER_LABEL))

    def test_a_label_still_needs_the_why(self):
        self.roles("acme/core", {"boss": "admin"})
        events = [{"event": "labeled", "label": OWNER_LABEL, "actor": "boss"}]
        self.fixture("acme/core", 9, body=fields(follow="#3"), labels=[OWNER_LABEL], label_events=events)
        self.assertFails(self.check_pr(9), "Why the last fix")


NEEDS_LABEL = "needs-manual-verification"
VERIFIED_LABEL = "manually-verified"


class ManualVerification(FollowUpCase):
    def earlier(self, labels, events=None, number=4):
        values = dict(body="An on-screen change.", merged=True, state="closed", labels=list(labels))
        if events is not None:
            values["label_events"] = [{"event": "labeled", "label": label, "actor": actor} for label, actor in events]
        self.fixture("acme/core", number, **values)
        self.fixture("acme/core", 9, body=fields(follow="#%d" % number))
        return self.check_pr(9)

    def test_a_follow_up_of_an_unverified_pr_fails_in_plain_words(self):
        ran = self.earlier([NEEDS_LABEL])
        self.assertFails(ran, "#4 needs the owner's hands-on check first", "labelled needs-manual-verification")

    def test_the_verified_label_from_an_admin_passes(self):
        self.roles("acme/core", {"boss": "admin"})
        ran = self.earlier([NEEDS_LABEL, VERIFIED_LABEL], [(NEEDS_LABEL, "agent"), (VERIFIED_LABEL, "boss")])
        self.assertPasses(ran)

    def test_the_verified_label_from_a_non_admin_fails(self):
        for role in ("write", "maintain", "triage", "read"):
            with self.subTest(role=role):
                self.roles("acme/core", {"helper": role})
                ran = self.earlier([NEEDS_LABEL, VERIFIED_LABEL], [(VERIFIED_LABEL, "helper")])
                self.assertFails(ran, VERIFIED_LABEL, "helper", "admin")

    def test_the_verified_label_without_an_event_fails(self):
        self.roles("acme/core", {"boss": "admin"})
        self.assertFails(self.earlier([NEEDS_LABEL, VERIFIED_LABEL], []), VERIFIED_LABEL)

    def test_the_latest_verified_event_counts(self):
        self.roles("acme/core", {"boss": "admin", "helper": "write"})
        ran = self.earlier([NEEDS_LABEL, VERIFIED_LABEL], [(VERIFIED_LABEL, "boss"), (VERIFIED_LABEL, "helper")])
        self.assertFails(ran, "helper")

    def test_label_names_compare_case_insensitively(self):
        self.roles("acme/core", {"boss": "admin"})
        ran = self.earlier(["Needs-Manual-Verification", "Manually-Verified"], [("MANUALLY-VERIFIED", "boss")])
        self.assertPasses(ran)
        self.assertFails(self.earlier(["Needs-Manual-Verification"]), "hands-on")

    def test_an_earlier_pr_without_the_needs_label_is_unchanged(self):
        self.assertPasses(self.earlier([]))
        self.assertPasses(self.earlier(["bug"]))

    def test_the_verified_label_alone_is_unchanged(self):
        self.assertPasses(self.earlier([VERIFIED_LABEL], [(VERIFIED_LABEL, "helper")]))

    def test_a_follow_up_of_none_is_unchanged(self):
        self.assertPasses(self.check_body(fields()))

    def test_a_pr_of_the_other_repository_counts(self):
        self.fixture("acme/other", 4, body="On screen.", merged=True, state="closed", labels=[NEEDS_LABEL])
        self.fixture("acme/core", 9, body=fields(follow="acme/other#4"))
        self.assertFails(self.check_pr(9), "acme/other#4 needs the owner's hands-on check first")

    def test_the_local_labels_option_does_not_skip_the_earlier_pr_check(self):
        self.fixture("acme/core", 4, body="On screen.", merged=True, state="closed", labels=[NEEDS_LABEL])
        self.fixture("acme/core", 9, body=fields(follow="#4"))
        self.assertFails(self.follow_up("--pr", "9", "--labels", VERIFIED_LABEL), "hands-on")

    def test_the_template_line_does_not_count_as_the_why(self):
        self.two_deep()
        body = "Bug fix: no\nReproduction test: none\nFollow-up of: #5\nNeeds manual verification: no\nWhy the last fix didn't hold:\n"
        self.assertFails(self.check_body(body), "Why the last fix")

    def test_the_template_line_is_optional(self):
        self.assertPasses(self.check_body(fields() + "Needs manual verification: yes\n"))
        self.assertPasses(self.check_body(fields() + "Needs manual verification: no (on-screen-only behaviour)\n"))


class ManualVerificationChain(FollowUpCase):
    def link(self, number, follow="none", labels=(), verifier=None, repo="acme/core"):
        events = [{"event": "labeled", "label": VERIFIED_LABEL, "actor": verifier}] if verifier else []
        self.fixture(repo, number, body=fields(follow=follow), merged=True, state="closed",
                     labels=list(labels) + ([VERIFIED_LABEL] if verifier else []), label_events=events)

    def check(self, follow="#4", labels=()):
        self.fixture("acme/core", 9, body=fields(follow=follow, why="the first fix missed it"), labels=list(labels))
        return self.check_pr(9)

    def assertNeedsCheck(self, ran, *names):
        self.assertFails(ran)
        found = [line.split("::error::")[1].split(" needs the owner's hands-on check first")[0]
                 for line in ran.lines if " needs the owner's hands-on check first" in line]
        self.assertEqual(sorted(found), sorted(names), ran.text)

    def test_an_unverified_pr_deeper_in_the_chain_fails(self):
        self.link(4, follow="#3")
        self.link(3, labels=[NEEDS_LABEL])
        ran = self.check()
        self.assertNeedsCheck(ran, "#3")
        self.assertFails(ran, "labelled needs-manual-verification")

    def test_every_unverified_pr_in_the_chain_is_named_once(self):
        self.link(4, follow="#3", labels=[NEEDS_LABEL])
        self.link(3, labels=[NEEDS_LABEL])
        self.assertNeedsCheck(self.check(), "#4", "#3")

    def test_a_verified_later_pr_does_not_excuse_an_earlier_one(self):
        self.roles("acme/core", {"boss": "admin"})
        self.link(4, follow="#3", labels=[NEEDS_LABEL], verifier="boss")
        self.link(3, labels=[NEEDS_LABEL])
        self.assertNeedsCheck(self.check(), "#3")

    def test_a_chain_verified_by_an_admin_passes(self):
        self.roles("acme/core", {"boss": "admin"})
        self.link(4, follow="#3", labels=[NEEDS_LABEL], verifier="boss")
        self.link(3, labels=[NEEDS_LABEL], verifier="boss")
        self.assertPasses(self.check())

    def test_the_admin_is_one_of_the_earlier_prs_own_repository(self):
        self.link(4, follow="#3", repo="acme/other")
        self.link(3, labels=[NEEDS_LABEL], verifier="boss", repo="acme/other")
        self.roles("acme/core", {"boss": "admin"})
        self.roles("acme/other", {"boss": "write"})
        ran = self.check(follow="acme/other#4")
        self.assertNeedsCheck(ran, "acme/other#3")
        self.assertFails(ran, "boss", "not an admin")
        self.roles("acme/core", {"boss": "write"})
        self.roles("acme/other", {"boss": "admin"})
        self.assertPasses(self.check(follow="acme/other#4"))

    def test_the_pr_under_check_is_not_looked_at(self):
        self.link(4)
        self.assertPasses(self.check(labels=[NEEDS_LABEL]))

    def test_a_missing_pr_does_not_hide_the_ones_before_it(self):
        self.link(4, follow="#3")
        self.link(3, follow="#2", labels=[NEEDS_LABEL])
        ran = self.check()
        self.assertNeedsCheck(ran, "#3")
        self.assertFails(ran, "#2 isn't a pull request")

    def test_an_unreadable_pr_does_not_hide_the_ones_before_it(self):
        self.link(4, follow="#3")
        self.link(3, follow="#2", labels=[NEEDS_LABEL])
        with open(os.path.join(self.fixtures, "acme", "core", "2.json"), "w") as handle:
            handle.write("not json")
        ran = self.check()
        self.assertNeedsCheck(ran, "#3")
        self.assertFails(ran, "couldn't read acme/core#2")

    def test_a_loop_still_reports_each_unverified_pr_once(self):
        self.link(4, follow="#3", labels=[NEEDS_LABEL])
        self.link(3, follow="#4", labels=[NEEDS_LABEL])
        ran = self.check()
        self.assertNeedsCheck(ran, "#4", "#3")
        self.assertFails(ran, "loops back to #4")

    def test_a_chain_past_the_limit_still_reports_the_prs_it_read(self):
        for number in range(50, 80):
            self.link(number, follow="#%d" % (number - 1), labels=[NEEDS_LABEL] if number == 60 else [])
        ran = self.check(follow="#79", labels=[OWNER_LABEL])
        self.assertNeedsCheck(ran, "#60")
        self.assertFails(ran, "longer than 20 links")


class TeamsChain(FollowUpCase):
    def teams(self, why33=None, why35=None, labels35=(), old=False):
        if old:
            for number in (27, 32, 33):
                self.fixture(TEAMS, number, body="Teams: fix the Return key.", merged=True, state="closed",
                             base="release-0.7.9")
        else:
            self.fixture(TEAMS, 27, body=fields(bug="yes", repro="Issue27Tests", follow="none"), merged=True,
                         state="closed", base="release-0.7.9")
            self.fixture(TEAMS, 32, body=fields(bug="yes", repro="Issue32Tests", follow="#27"), merged=True,
                         state="closed", base="release-0.7.9")
            self.fixture(TEAMS, 33, body=fields(bug="yes", repro="Issue33Tests", follow="#32", why=why33),
                         merged=True, state="closed", base="release-0.7.9")
        self.fixture(TEAMS, 35, body=fields(bug="yes", repro="Issue35Tests", follow="#33", why=why35),
                     labels=list(labels35), merged=True, state="closed", base="release-0.7.9")

    def run_pr(self, number):
        return self.check_pr(number, repo=TEAMS)

    def test_27_is_not_a_follow_up(self):
        self.teams()
        ran = self.run_pr(27)
        self.assertPasses(ran)
        self.assertIn("Not a follow-up", ran.text)

    def test_32_passes_at_depth_one(self):
        self.teams()
        ran = self.run_pr(32)
        self.assertPasses(ran)
        self.assertIn("#32 -> #27", ran.text)

    def test_33_fails_without_the_why_and_passes_with_it(self):
        self.teams()
        self.assertFails(self.run_pr(33), "Why the last fix")
        self.teams(why33="the first fix only handled the Return key")
        ran = self.run_pr(33)
        self.assertPasses(ran)
        self.assertIn("#33 -> #32 -> #27", ran.text)

    def test_35_needs_the_label_even_with_a_why(self):
        self.teams(why33="the first fix missed Tab", why35="the second fix missed the arrows")
        ran = self.run_pr(35)
        self.assertFails(ran, "owner-design-ok")
        self.assertEqual(ran.out.get("repro"), "true")
        self.assertEqual(ran.out.get("tests"), "Issue35Tests")

    def test_35_passes_with_the_label_and_a_why_and_prints_the_chain(self):
        self.teams(why33="the first fix missed Tab", why35="the second fix missed the arrows",
                   labels35=["owner-design-ok"])
        ran = self.run_pr(35)
        self.assertPasses(ran)
        self.assertIn("#35 -> #33 -> #32 -> #27", ran.text)
        self.assertEqual(ran.out.get("pr"), "35")
        self.assertEqual(ran.out.get("base"), "release-0.7.9")

    def test_35_with_the_label_but_no_why_fails(self):
        self.teams(why33="the first fix missed Tab", labels35=["owner-design-ok"])
        self.assertFails(self.run_pr(35), "Why the last fix")

    def test_35_with_the_label_and_a_placeholder_why_fails(self):
        self.teams(labels35=["owner-design-ok"], why35="tbd")
        self.assertFails(self.run_pr(35), "Why the last fix")

    def test_35_over_old_prs_without_fields_is_depth_one(self):
        self.teams(old=True)
        ran = self.run_pr(35)
        self.assertPasses(ran)
        self.assertIn("#35 -> #33", ran.text)
        self.assertNotIn("#32", ran.text)


class FindBySha(FollowUpCase):
    def test_no_open_pr_with_that_head_is_nothing_to_check(self):
        self.fixture("acme/core", 7, body=fields(bug="yes", repro="A"), state="open", head_sha="1" * 40)
        ran = self.follow_up("--sha", "2" * 40)
        self.assertEqual(ran.code, 0, ran.text)
        self.assertIn("No open pull request has this commit as its head", ran.text)
        self.assertEqual(ran.out.get("repro"), "false")

    def test_a_closed_pr_with_that_head_does_not_count(self):
        self.fixture("acme/core", 7, body=fields(bug="yes", repro="A"), state="closed", head_sha="1" * 40)
        ran = self.follow_up("--sha", "1" * 40)
        self.assertEqual(ran.code, 0, ran.text)
        self.assertEqual(ran.out.get("repro"), "false")

    def test_no_open_pr_on_a_feature_branch_is_an_error(self):
        ran = self.follow_up("--sha", "2" * 40, "--branch", "0.7.9/x")
        self.assertFails(ran, "No open pull request has this commit as its head")

    def test_no_open_pr_on_a_malformed_release_branch_is_an_error(self):
        for branch in ("release-foo", "release-0.7", "release-0.7.9.1", "release-0.7.x", "release-", "mainline2",
                       "xrelease-0.7.9"):
            with self.subTest(branch=branch):
                ran = self.follow_up("--sha", "2" * 40, "--branch", branch)
                self.assertFails(ran, "No open pull request has this commit as its head")

    def test_no_open_pr_on_mainline_or_a_release_branch_is_nothing_to_check(self):
        for branch in ("mainline", "release-0.7.9", "release-12.30.100"):
            with self.subTest(branch=branch):
                ran = self.follow_up("--sha", "2" * 40, "--branch", branch)
                self.assertEqual(ran.code, 0, ran.text)
                self.assertEqual(ran.out.get("repro"), "false")

    def test_one_open_pr_is_checked(self):
        self.fixture("acme/core", 7, body=fields(bug="yes", repro="Issue7Tests"), state="open", head_sha="1" * 40,
                     base="mainline")
        self.fixture("acme/core", 8, body=fields(), state="open", head_sha="2" * 40)
        ran = self.follow_up("--sha", "1" * 40)
        self.assertPasses(ran)
        self.assertEqual((ran.out.get("pr"), ran.out.get("repro"), ran.out.get("tests")),
                         ("7", "true", "Issue7Tests"))

    def test_one_open_pr_with_a_bad_body_fails(self):
        self.fixture("acme/core", 7, body="nothing", state="open", head_sha="1" * 40)
        self.assertFails(self.follow_up("--sha", "1" * 40))

    def test_two_open_prs_with_that_head_are_an_error(self):
        self.fixture("acme/core", 7, body=fields(), state="open", head_sha="1" * 40)
        self.fixture("acme/core", 9, body=fields(), state="open", head_sha="1" * 40)
        self.assertFails(self.follow_up("--sha", "1" * 40))

    def test_another_repositorys_pr_does_not_count(self):
        self.fixture("acme/app", 7, body=fields(), state="open", head_sha="1" * 40)
        ran = self.follow_up("--sha", "1" * 40)
        self.assertEqual(ran.code, 0, ran.text)
        self.assertEqual(ran.out.get("repro"), "false")


class OutputSafety(FollowUpCase):
    INJECTIONS = ("::set-output name=x::y", "::add-mask::secret", "##[error]boom", "::error::PWNED",
                  "::warning::PWNED", "::stop-commands::token")

    def assertNoCommands(self, ran):
        for line in ran.lines:
            if line.startswith("::"):
                self.assertTrue(line.startswith("::error::"), line)
                self.assertFalse(line.startswith("::error::PWNED"), line)
            self.assertFalse(line.startswith("##["), line)
            self.assertFalse(line.startswith("PWNED"), line)

    def assertCleanOutput(self, ran):
        self.assertTrue(os.path.exists(self.output) or ran.out == {})
        if os.path.exists(self.output):
            with open(self.output) as handle:
                for line in handle.read().splitlines():
                    self.assertRegex(line, OUTPUT_LINE)
            with open(self.output) as handle:
                text = handle.read()
            for marker in ("PWNED", "set-output", "add-mask", "$("):
                self.assertNotIn(marker, text)

    def test_lines_of_the_body_that_look_like_commands_are_never_printed_raw(self):
        self.two_deep()
        body = "\n".join(self.INJECTIONS) + "\n" + fields(follow="#5", why="::warning::PWNED\n::add-mask::PWNED")
        ran = self.check_body(body)
        self.assertNoCommands(ran)
        self.assertCleanOutput(ran)

    def test_bad_field_values_that_look_like_commands_are_never_printed_raw(self):
        for line in ("Bug fix: ::error::PWNED", "Follow-up of: ::add-mask::PWNED", "Follow-up of: #1\n::error::PWNED",
                     "Reproduction test: ::set-output name=a::PWNED", "Reproduction test: ##[error]PWNED",
                     "Follow-up of: https://github.com/a/b/pull/1\n##[error]PWNED"):
            for text in (fields() + line + "\n", line + "\n" + fields()):
                with self.subTest(line=line):
                    ran = self.check_body(text)
                    self.assertNoCommands(ran)
                    self.assertCleanOutput(ran)

    def test_a_malicious_test_name_is_rejected_and_never_echoed(self):
        for name in ("$(touch /tmp/PWNED)", "`$(id)`", "A=B", "::set-output name=a::PWNED", "A\\nB", "A|B",
                     "a&b", "<script>PWNED"):
            with self.subTest(name=name):
                ran = self.check_body("Bug fix: yes\nReproduction test: Good, %s\nFollow-up of: none\n" % name)
                self.assertFails(ran)
                self.assertNotIn("$(touch", ran.text)
                self.assertNotIn("<script>", ran.text)
                self.assertNoCommands(ran)
                self.assertCleanOutput(ran)
                self.assertNotEqual(ran.out.get("repro"), "true")

    def test_a_label_that_looks_like_a_command_is_never_printed_raw(self):
        self.two_deep()
        ran = self.check_body(fields(follow="#5", why="x"), labels="::error::PWNED,##[error]PWNED")
        self.assertNoCommands(ran)

    def test_a_login_that_looks_like_a_command_is_never_printed_raw(self):
        self.old_pr(1)
        self.fixture("acme/core", 2, body=fields(follow="#1"), merged=True)
        self.fixture("acme/core", 5, body=fields(follow="#2"), merged=True)
        for login in ("::error::PWNED", "evil\n::add-mask::PWNED", "##[error]PWNED", "a b"):
            with self.subTest(login=login):
                self.roles("acme/core", {login: "write"})
                self.fixture("acme/core", 9, body=fields(follow="#5", why="x"), labels=[OWNER_LABEL],
                             label_events=[{"event": "labeled", "label": OWNER_LABEL, "actor": login}])
                ran = self.check_pr(9)
                self.assertFails(ran)
                self.assertNoCommands(ran)

    def test_a_label_in_a_pr_that_looks_like_a_command_is_never_printed_raw(self):
        self.two_deep()
        self.fixture("acme/core", 9, body=fields(follow="#5"), labels=["::error::PWNED", "::set-output name=x::y"])
        ran = self.check_pr(9)
        self.assertNoCommands(ran)

    def test_a_base_ref_with_a_newline_cannot_add_outputs(self):
        self.fixture("acme/core", 9, body=fields(), base="main\nrepro=true\ntests=PWNED")
        ran = self.check_pr(9)
        self.assertNoCommands(ran)
        self.assertCleanOutput(ran)
        with open(self.output) as handle:
            lines = handle.read().splitlines()
        self.assertEqual([line for line in lines if line.startswith("repro=")], ["repro=false"])
        self.assertEqual([line for line in lines if line.startswith("tests=")].count("tests=PWNED"), 0)

    def test_a_bad_base_ref_is_not_written(self):
        self.fixture("acme/core", 9, body=fields(), base="a b;c")
        ran = self.check_pr(9)
        self.assertCleanOutput(ran)
        with open(self.output) as handle:
            lines = handle.read().splitlines()
        self.assertFalse(any(line.startswith("base=a b") for line in lines))

    def test_a_chain_pr_body_that_looks_like_commands_is_never_printed_raw(self):
        self.fixture("acme/core", 9, body=fields(follow="#5"))
        self.fixture("acme/core", 5, body="\n".join(self.INJECTIONS) + "\n" + fields(follow="#4", why="::error::PWNED"),
                     merged=True)
        self.fixture("acme/core", 4, body="::error::PWNED\n" + fields(follow="::error::PWNED"), merged=True)
        ran = self.check_pr(9)
        self.assertNoCommands(ran)

    def test_every_failure_line_that_starts_with_two_colons_is_the_scripts_own(self):
        ran = self.check_body("::set-output name=x::y\nBug fix: ::add-mask::z\n")
        self.assertFails(ran)
        self.assertNoCommands(ran)


SWIFT_TEMPLATE = r'''#!__PYTHON__
import json
import os
import sys

here = "__HERE__"
args = sys.argv[1:]
control = json.load(open(os.path.join(here, "control.json")))
keys = ["GH_TOKEN", "GITHUB_TOKEN", "OPENAI_API_KEY", "SOME_API_KEY", "AWS_CONFIG_FILE",
        "AWS_SHARED_CREDENTIALS_FILE", "AWS_ACCESS_KEY_ID", "AWS_SECRET_ACCESS_KEY", "AWS_SESSION_TOKEN",
        "AWS_PROFILE", "ALLINONEIME_CLAUDE_LIVE", "SWIFT_DEBUG_CONCURRENCY_ENABLE_COOPERATIVE_QUEUES",
        "ALLINONEIME_TEST_BINARY"]


def value(flag):
    return args[args.index(flag) + 1] if flag in args else None


def read(path):
    try:
        with open(path) as handle:
            return handle.read()
    except OSError:
        return None


def mtime(path):
    try:
        return os.stat(path).st_mtime
    except OSError:
        return None


if "--show-bin-path" in args:
    print((value("--scratch-path") or ".") + "/arm64-apple-macosx/debug")
    sys.exit(0)

package = value("--package-path")
snapshot = {}
if package:
    snapshot = {
        "x": read(package + "/Sources/X/X.swift"),
        "later": os.path.exists(package + "/Sources/X/Later.swift"),
        "new_tests": read(package + "/Tests/XTests/NewTests.swift"),
        "changed_tests": read(package + "/Tests/XTests/ChangedTests.swift"),
        "gone": os.path.exists(package + "/Tests/XTests/Gone.swift"),
        "broken": os.path.exists(package + "/Tests/XTests/BrokenTests.swift"),
        "untouched": os.path.exists(package + "/Tests/XTests/UntouchedTests.swift"),
        "prepared": read(package + "/prepared.txt"),
        "package": package,
    }
phase = "base" if "value = 1" in (read(package + "/Sources/X/X.swift") or "") else "head"
record = {"argv": args, "phase": phase, "env": {key: os.environ.get(key) for key in keys}, "snapshot": snapshot}
with open(here + "/calls.jsonl", "a") as handle:
    handle.write(json.dumps(record) + "\n")

if args[0] == "build":
    if phase == "base":
        broken = [name for name in control.get("break_when_present", []) if os.path.exists(package + "/" + name)]
        if control.get("build_exit") or broken:
            sys.stderr.write("error: fake build failure\n")
            sys.exit(control.get("build_exit") or 1)
    elif control.get("head_build_exit"):
        sys.stderr.write("error: fake head build failure\n")
        sys.exit(control["head_build_exit"])
    sys.exit(0)

counter = here + "/count-" + phase
number = int(read(counter) or 0)
with open(counter, "w") as handle:
    handle.write(str(number + 1))
if phase == "base":
    runs = control.get("runs", [])
elif "head_runs" in control:
    runs = control["head_runs"]
else:
    passing = []
    for each in control.get("runs", []):
        for result in each.get("results", []):
            if [result[0], result[1], "pass"] not in passing:
                passing.append([result[0], result[1], "pass"])
    runs = [{"results": passing, "exit": 0}]
run = runs[min(number, len(runs) - 1)] if runs else {"file": "none"}


def xml(results):
    inner = {"pass": "", "fail": '<failure message="boom"/>', "error": '<error message="boom"/>',
             "skip": "<skipped/>"}
    cases = "".join('<testcase classname="%s" name="%s" time="0.01">%s</testcase>' % (c, n, inner[s])
                    for c, n, s in results)
    return ('<?xml version="1.0" encoding="UTF-8"?><testsuites><testsuite name="TestResults" errors="0" tests="%d" '
            'failures="0">%s</testsuite></testsuites>' % (len(results), cases))


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as handle:
        handle.write(text)


path = value("--xunit-output")
kind = run.get("file", "swift-testing")
text = run["raw"] if "raw" in run else xml(run.get("results", []))
if path and kind in ("swift-testing", "both"):
    write(path[:-len(".xml")] + "-swift-testing.xml", text)
if path and kind in ("xunit", "both"):
    write(path, text)
sys.exit(run.get("exit", 1))
'''

BASE_FILES = {
    "Package.swift": "// package\n",
    "Sources/X/X.swift": "let value = 1\n",
    "Tests/XTests/OldTests.swift": "struct OldTests {\n    func testOld() {}\n}\n",
    "Tests/XTests/UntouchedTests.swift": "import Testing\n\nstruct UntouchedTests {\n    @Test func untouched() {}\n}\n",
    "Tests/XTests/ChangedTests.swift": "struct ChangedTests {\n    func before() {}\n}\n",
    "Tests/XTests/Gone.swift": "struct GoneTests {\n    func vanished() {}\n}\n",
    "Tests/XTests/ShadowTests.swift": "import Testing\n\nstruct ShadowTests {\n    @Test func reproduces() {}\n}\n",
}
NEW_TESTS = ("import Testing\n\n@Suite struct BugTests {\n    @Test func reproduces() {}\n    @Test func other() {}\n"
             "    @Test(arguments: [1, 2]) func parameterized(value: Int) {}\n}\n\n"
             "@Test func freeReproduction() {}\n")
HEAD_FILES = {
    "Sources/X/X.swift": "let value = 2\n",
    "Tests/XTests/NewTests.swift": NEW_TESTS,
    "Tests/XTests/BrokenTests.swift": "struct BrokenTests {\n    func broken() {}\n}\n",
    "Tests/XTests/ChangedTests.swift": "struct ChangedTests {\n    func before() {}\n    func after() {}\n}\n",
}


def write_files(root, files):
    for name, text in files.items():
        path = os.path.join(root, name)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w") as handle:
            handle.write(text)


def make_repo(parent, head_files, deleted=(), later=True):
    root = tempfile.mkdtemp(dir=parent)
    git(root, "init", "-q")
    git(root, "checkout", "-q", "-b", "main")
    write_files(root, BASE_FILES)
    git(root, "add", "-A")
    git(root, "commit", "-q", "-m", "base")
    git(root, "checkout", "-q", "-b", "feature")
    write_files(root, head_files)
    for name in deleted:
        os.remove(os.path.join(root, name))
    git(root, "add", "-A")
    git(root, "commit", "-q", "-m", "head")
    if later:
        git(root, "checkout", "-q", "main")
        write_files(root, {"Sources/X/Later.swift": "let later = 1\n"})
        git(root, "add", "-A")
        git(root, "commit", "-q", "-m", "later work on main")
        git(root, "checkout", "-q", "feature")
    return root


def case(cls, name, status):
    return ["XTests." + cls, name, status]


FAILING = [{"results": [case("BugTests", "reproduces()", "fail"), case("BugTests", "other()", "pass")]},
           {"results": [case("BugTests", "reproduces()", "fail")]}]


class Repro(unittest.TestCase):
    repo = ""
    plain_repo = ""
    manifest_repo = ""

    @classmethod
    def setUpClass(cls):
        cls.parent = tempfile.mkdtemp(dir=tmp_root)
        cls.repo = make_repo(cls.parent, HEAD_FILES, deleted=["Tests/XTests/Gone.swift"])
        cls.manifest_repo = make_repo(cls.parent, dict(HEAD_FILES, **{"Package.swift": "// changed package\n"}),
                                      deleted=["Tests/XTests/Gone.swift"])
        cls.plain_repo = make_repo(cls.parent, {"Sources/X/X.swift": "let value = 3\n", "Tests/XTests/data.json": "{}\n"},
                                   later=False)

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.parent, ignore_errors=True)

    def setUp(self):
        self.tmp = tempfile.mkdtemp(dir=tmp_root)
        self.swift = os.path.join(self.tmp, "swift")
        with open(self.swift, "w") as handle:
            handle.write(SWIFT_TEMPLATE.replace("__PYTHON__", sys.executable).replace("__HERE__", self.tmp))
        os.chmod(self.swift, 0o755)
        self.used = set()
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.addCleanup(self.prune)

    def prune(self):
        for root in self.used:
            listing = git(root, "worktree", "list", "--porcelain")
            for line in listing.splitlines():
                if line.startswith("worktree ") and os.path.realpath(line[9:]) != os.path.realpath(root):
                    subprocess.run(["git", "worktree", "remove", "--force", line[9:]], cwd=root, env=clean_env(),
                                   capture_output=True)
            git(root, "worktree", "prune")

    def control(self, runs=None, build_exit=0, **more):
        with open(os.path.join(self.tmp, "control.json"), "w") as handle:
            json.dump(dict({"runs": FAILING if runs is None else runs, "build_exit": build_exit}, **more), handle)

    def repro(self, tests, runs=None, build_exit=0, extra=(), env=None, repo=None, base="main", **more):
        self.control(runs, build_exit, **more)
        merged = clean_env(GH_TOKEN="ghp_secret", GITHUB_TOKEN="ghs_secret", OPENAI_API_KEY="sk-secret",
                           SOME_API_KEY="key-secret", AWS_ACCESS_KEY_ID="AKIA", AWS_SECRET_ACCESS_KEY="s",
                           AWS_SESSION_TOKEN="t", AWS_PROFILE="p", ALLINONEIME_CLAUDE_LIVE="1")
        merged.update(env or {})
        self.used.add(repo or self.repo)
        return run_script("repro", "--base", base, "--tests", tests, "--swift", self.swift, *extra,
                          cwd=repo or self.repo, env=merged)

    def calls(self):
        path = os.path.join(self.tmp, "calls.jsonl")
        if not os.path.exists(path):
            return []
        with open(path) as handle:
            return [json.loads(line) for line in handle.read().splitlines()]

    def runs_of(self, verb):
        return [call for call in self.calls() if call["argv"][0] == verb]

    def worktrees(self, root=None):
        return git(root or self.repo, "worktree", "list").splitlines()

    def assertFails(self, ran, *phrases):
        self.assertEqual(ran.code, 1, ran.text)
        self.assertTrue(any(line.startswith("::error::") for line in ran.lines), ran.text)
        for phrase in phrases:
            self.assertIn(phrase.lower(), ran.text.lower())

    def assertReproduced(self, ran):
        self.assertEqual(ran.code, 0, ran.text)
        self.assertIn("Reproduced", ran.text)
        self.assertIn("fail on the base", ran.text)
        self.assertIn("pass on the head", ran.text)


class ReproOutcomes(Repro):
    def test_a_named_test_that_fails_twice_is_reproduced(self):
        ran = self.repro("BugTests/reproduces")
        self.assertReproduced(ran)
        self.assertIn("BugTests", ran.text)
        self.assertIn("1 of the named tests", ran.text)

    def test_a_test_that_fails_once_and_passes_again_is_flaky_and_not_counted(self):
        ran = self.repro("BugTests/reproduces", runs=[FAILING[0], {"results": [case("BugTests", "reproduces()", "pass")]}])
        self.assertFails(ran, "None of the reproduction tests fails", "flaky")

    def test_a_test_that_passes_on_the_base_is_an_error(self):
        ran = self.repro("BugTests/reproduces", runs=[{"results": [case("BugTests", "reproduces()", "pass")]}])
        self.assertFails(ran, "None of the reproduction tests fails")

    def test_a_skipped_test_is_an_error(self):
        ran = self.repro("BugTests/reproduces", runs=[{"results": [case("BugTests", "reproduces()", "skip")]}])
        self.assertFails(ran, "None of the reproduction tests fails")

    def test_an_error_element_counts_as_a_failure(self):
        runs = [{"results": [case("BugTests", "reproduces()", "error")]},
                {"results": [case("BugTests", "reproduces()", "error")]}]
        self.assertReproduced(self.repro("BugTests/reproduces", runs=runs))

    def test_a_named_test_that_did_not_run_is_an_error(self):
        runs = [{"results": [case("ChangedTests", "after()", "fail"), case("BugTests", "other()", "pass")]}]
        self.assertFails(self.repro("BugTests/reproduces", runs=runs), "None of the reproduction tests fails")

    def test_a_failing_test_that_is_not_named_does_not_count(self):
        runs = [{"results": [case("BugTests", "reproduces()", "fail"), case("BugTests", "other()", "pass")]},
                {"results": [case("BugTests", "reproduces()", "fail")]}]
        self.assertFails(self.repro("BugTests/other", runs=runs), "None of the reproduction tests fails")

    def test_one_named_test_failing_among_several_is_enough(self):
        self.assertReproduced(self.repro("BugTests/other, BugTests/reproduces"))

    def test_a_build_failure_on_the_base_is_an_error(self):
        ran = self.repro("BugTests/reproduces", build_exit=1)
        self.assertFails(ran, "build on the base")
        self.assertEqual(self.runs_of("test"), [])

    def test_no_results_file_is_an_error(self):
        ran = self.repro("BugTests/reproduces", runs=[{"file": "none"}])
        self.assertFails(ran, "without results", "exit test")

    def test_xctest_results_are_read_too(self):
        runs = [dict(FAILING[0], file="xunit"), dict(FAILING[1], file="xunit")]
        self.assertReproduced(self.repro("BugTests/reproduces", runs=runs))

    def test_a_doctype_in_the_results_is_refused(self):
        raw = ('<?xml version="1.0"?><!DOCTYPE x [<!ENTITY a "b">]><testsuites><testsuite name="t" tests="1">'
               '<testcase classname="XTests.BugTests" name="reproduces()"><failure message="&a;"/></testcase>'
               "</testsuite></testsuites>")
        ran = self.repro("BugTests/reproduces", runs=[{"raw": raw}, {"raw": raw}])
        self.assertFails(ran)

    def test_malformed_results_are_refused(self):
        ran = self.repro("BugTests/reproduces", runs=[{"raw": "<testsuites><testcase"}])
        self.assertFails(ran, "exit test")

    def test_a_confirm_run_with_a_doctype_is_refused(self):
        raw = '<!DOCTYPE x><testsuites><testsuite name="t"/></testsuites>'
        ran = self.repro("BugTests/reproduces", runs=[FAILING[0], {"raw": raw}])
        self.assertEqual(ran.code, 1, ran.text)


class ReproNames(Repro):
    def test_every_name_form_resolves_and_matches(self):
        for name in ("BugTests", "reproduces", "reproduces()", "BugTests/reproduces", "XTests.BugTests/reproduces()",
                     "XTests.BugTests"):
            with self.subTest(name=name):
                self.assertReproduced(self.repro(name))

    def test_a_function_of_a_changed_file_resolves(self):
        runs = [{"results": [case("ChangedTests", "after()", "fail")]}, {"results": [case("ChangedTests", "after()", "fail")]}]
        self.assertReproduced(self.repro("ChangedTests/after", runs=runs))
        self.assertReproduced(self.repro("ChangedTests", runs=runs))

    def test_a_function_with_arguments_matches_by_its_base_name(self):
        runs = [{"results": [case("BugTests", "parameterized(value:)", "fail")]},
                {"results": [case("BugTests", "parameterized(value:)", "fail")]}]
        for name in ("parameterized", "parameterized(value:)", "BugTests/parameterized(value:)"):
            with self.subTest(name=name):
                self.assertReproduced(self.repro(name, runs=runs))

    def test_a_name_declared_in_an_unchanged_file_is_refused(self):
        for name in ("UntouchedTests", "untouched", "UntouchedTests/untouched", "OldTests", "testOld"):
            with self.subTest(name=name):
                ran = self.repro(name)
                self.assertFails(ran, "isn't a test the PR adds or changes")
                self.assertEqual(self.calls(), [])

    def test_a_name_declared_nowhere_is_refused(self):
        ran = self.repro("BugTests/missing")
        self.assertFails(ran, "isn't a test the PR adds or changes")
        ran = self.repro("OtherSuite/reproduces")
        self.assertFails(ran, "isn't a test the PR adds or changes")

    def test_a_deleted_test_is_not_declared(self):
        self.assertFails(self.repro("GoneTests"), "isn't a test the PR adds or changes")

    def test_bad_names_are_refused_before_anything_runs(self):
        for name in ("foo-bar", "$(touch /tmp/PWNED)", "::set-output name=a::b", "a/", ""):
            with self.subTest(name=name):
                ran = self.repro(name)
                self.assertFails(ran)
                self.assertNotIn("$(touch", ran.text)
                for line in ran.lines:
                    if line.startswith("::"):
                        self.assertTrue(line.startswith("::error::"), line)
                self.assertEqual(self.calls(), [])

    def test_no_changed_test_file_is_an_error(self):
        ran = self.repro("BugTests/reproduces", repo=self.plain_repo)
        self.assertFails(ran, "adds or changes no test")
        self.assertEqual(self.calls(), [])

    def test_a_missing_base_is_a_usage_error(self):
        ran = run_script("repro", "--tests", "BugTests", "--swift", self.swift, cwd=self.repo)
        self.assertEqual(ran.code, 2, ran.text)

    def test_missing_tests_is_a_usage_error(self):
        ran = run_script("repro", "--base", "main", "--swift", self.swift, cwd=self.repo)
        self.assertEqual(ran.code, 2, ran.text)


class ReproOwnership(Repro):
    def test_a_failing_test_of_the_same_name_in_an_unchanged_suite_does_not_count(self):
        runs = [{"results": [case("ShadowTests", "reproduces()", "fail"), case("BugTests", "reproduces()", "pass")]},
                {"results": [case("ShadowTests", "reproduces()", "fail"), case("BugTests", "reproduces()", "pass")]}]
        for name in ("reproduces", "reproduces()"):
            with self.subTest(name=name):
                self.assertFails(self.repro(name, runs=runs), "None of the reproduction tests fails")

    def test_the_changed_suite_failing_twice_counts_beside_an_unchanged_one(self):
        runs = [{"results": [case("ShadowTests", "reproduces()", "fail"), case("BugTests", "reproduces()", "fail")]},
                {"results": [case("ShadowTests", "reproduces()", "fail"), case("BugTests", "reproduces()", "fail")]}]
        ran = self.repro("reproduces", runs=runs)
        self.assertReproduced(ran)
        self.assertIn("BugTests", ran.text)

    def test_a_free_function_test_declared_in_a_changed_file_counts(self):
        runs = [{"results": [["XTests", "freeReproduction()", "fail"]]},
                {"results": [["XTests", "freeReproduction()", "fail"]]}]
        self.assertReproduced(self.repro("freeReproduction", runs=runs))
        self.assertReproduced(self.repro("freeReproduction()", runs=runs))

    def test_a_free_function_of_an_unchanged_file_name_does_not_count(self):
        runs = [{"results": [["XTests", "reproduces()", "fail"]]}, {"results": [["XTests", "reproduces()", "fail"]]}]
        self.assertEqual(self.repro("BugTests/reproduces", runs=runs).code, 1)


class ReproHead(Repro):
    def test_a_test_that_fails_on_the_base_and_passes_on_the_head_is_reproduced(self):
        ran = self.repro("BugTests/reproduces", head_runs=[{"results": [case("BugTests", "reproduces()", "pass")]}])
        self.assertReproduced(ran)

    def test_a_test_that_still_fails_on_the_head_is_an_error(self):
        ran = self.repro("BugTests/reproduces", head_runs=[{"results": [case("BugTests", "reproduces()", "fail")]}])
        self.assertFails(ran, "don't pass on the head")

    def test_a_test_that_is_skipped_on_the_head_is_an_error(self):
        ran = self.repro("BugTests/reproduces", head_runs=[{"results": [case("BugTests", "reproduces()", "skip")]}])
        self.assertFails(ran, "don't pass on the head")

    def test_a_test_that_did_not_run_on_the_head_is_an_error(self):
        ran = self.repro("BugTests/reproduces", head_runs=[{"results": [case("BugTests", "other()", "pass")]}])
        self.assertFails(ran, "don't pass on the head")

    def test_a_head_run_without_results_is_an_error(self):
        ran = self.repro("BugTests/reproduces", head_runs=[{"file": "none"}])
        self.assertEqual(ran.code, 1, ran.text)

    def test_a_head_build_failure_is_an_error(self):
        ran = self.repro("BugTests/reproduces", head_build_exit=1)
        self.assertFails(ran, "doesn't build at its head")

    def test_one_of_two_named_tests_passing_on_the_head_is_enough(self):
        runs = [{"results": [case("BugTests", "reproduces()", "fail"), case("BugTests", "other()", "fail")]},
                {"results": [case("BugTests", "reproduces()", "fail"), case("BugTests", "other()", "fail")]}]
        heads = [{"results": [case("BugTests", "reproduces()", "pass"), case("BugTests", "other()", "fail")]}]
        ran = self.repro("BugTests/reproduces, BugTests/other", runs=runs, head_runs=heads)
        self.assertReproduced(ran)
        self.assertIn("1 of the named tests", ran.text)

    def test_the_head_is_not_run_when_nothing_failed_on_the_base(self):
        ran = self.repro("BugTests/reproduces", runs=[{"results": [case("BugTests", "reproduces()", "pass")]}])
        self.assertEqual(ran.code, 1, ran.text)
        self.assertEqual(len(self.runs_of("build")), 1 + product_builds())

    def test_the_default_worktree_is_removed_after_a_head_failure(self):
        self.repro("BugTests/reproduces", head_build_exit=1)
        self.assertEqual(len(self.worktrees()), 1)


class ReproNoPartialFallback(Repro):
    WHOLE = "build on the base as a whole"

    def test_a_shared_helper_that_does_not_build_on_the_base_fails_the_check(self):
        ran = self.repro("BugTests/reproduces", break_when_present=["Tests/XTests/BrokenTests.swift"])
        self.assertFails(ran, self.WHOLE)
        self.assertNotIn("Built with only the files", ran.text)
        self.assertEqual(self.runs_of("test"), [])

    def test_the_base_is_built_once_with_the_full_overlay_and_never_with_a_subset(self):
        self.repro("BugTests/reproduces", break_when_present=["Tests/XTests/BrokenTests.swift"])
        builds = [call for call in without_product_builds(self.runs_of("build")) if call["phase"] == "base"]
        self.assertEqual(len(builds), 1, self.calls())
        self.assertEqual(builds[0]["snapshot"]["new_tests"], NEW_TESTS)
        self.assertEqual(builds[0]["snapshot"]["changed_tests"], HEAD_FILES["Tests/XTests/ChangedTests.swift"])
        self.assertTrue(builds[0]["snapshot"]["broken"])

    def test_the_failure_is_not_reported_as_a_reproduction(self):
        ran = self.repro("BugTests/reproduces", break_when_present=["Tests/XTests/BrokenTests.swift"])
        self.assertNotIn("Reproduced", ran.text)

    def test_no_fallback_line_when_everything_builds(self):
        ran = self.repro("BugTests/reproduces")
        self.assertReproduced(ran)
        self.assertNotIn("Built with only the files", ran.text)

    def test_the_named_tests_own_file_not_building_is_an_error(self):
        ran = self.repro("BugTests/reproduces", break_when_present=["Tests/XTests/NewTests.swift"])
        self.assertFails(ran, "build on the base")
        self.assertNotIn("Package.swift", ran.text)
        self.assertEqual(self.runs_of("test"), [])

    def test_a_changed_manifest_is_mentioned_when_the_build_fails(self):
        ran = self.repro("BugTests/reproduces", repo=self.manifest_repo,
                         break_when_present=["Tests/XTests/NewTests.swift"])
        self.assertFails(ran, "build on the base", "The PR changes Package.swift")

    def test_a_changed_manifest_does_not_rescue_a_helper_that_does_not_build(self):
        ran = self.repro("BugTests/reproduces", repo=self.manifest_repo,
                         break_when_present=["Tests/XTests/BrokenTests.swift"])
        self.assertFails(ran, self.WHOLE)

    def test_a_plain_base_build_failure_fails_without_a_retry(self):
        ran = self.repro("BugTests/reproduces", build_exit=1)
        self.assertFails(ran, "build on the base")
        self.assertEqual(self.runs_of("test"), [])
        builds = [call for call in without_product_builds(self.runs_of("build")) if call["phase"] == "base"]
        self.assertEqual(len(builds), 1, self.calls())


class ReproWorktree(Repro):
    def test_the_worktree_is_the_merge_base_with_the_heads_tests(self):
        self.assertReproduced(self.repro("BugTests/reproduces"))
        snapshots = [call["snapshot"] for call in without_product_builds(self.calls())]
        self.assertEqual(len(snapshots), 5)
        for snapshot in snapshots[:3]:
            self.assertEqual(snapshot["x"], BASE_FILES["Sources/X/X.swift"])
            self.assertFalse(snapshot["later"])
            self.assertEqual(snapshot["new_tests"], NEW_TESTS)
            self.assertEqual(snapshot["changed_tests"], HEAD_FILES["Tests/XTests/ChangedTests.swift"])
            self.assertFalse(snapshot["gone"])
            self.assertTrue(snapshot["untouched"])
        for snapshot in snapshots[3:]:
            self.assertEqual(snapshot["x"], HEAD_FILES["Sources/X/X.swift"])
            self.assertFalse(snapshot["later"])
            self.assertEqual(snapshot["new_tests"], NEW_TESTS)
            self.assertFalse(snapshot["gone"])

    def test_the_default_worktree_is_removed_afterwards(self):
        self.assertEqual(len(self.worktrees()), 1)
        self.assertReproduced(self.repro("BugTests/reproduces"))
        self.assertEqual(len(self.worktrees()), 1)
        package = self.calls()[0]["snapshot"]["package"]
        self.assertFalse(os.path.exists(package))

    def test_the_default_worktree_is_removed_after_a_failure_too(self):
        self.repro("BugTests/reproduces", build_exit=1)
        self.assertEqual(len(self.worktrees()), 1)
        self.repro("BugTests/reproduces", runs=[{"results": []}])
        self.assertEqual(len(self.worktrees()), 1)

    def test_the_default_worktree_is_not_inside_the_repository(self):
        self.repro("BugTests/reproduces")
        package = os.path.realpath(self.calls()[0]["snapshot"]["package"])
        self.assertFalse(package.startswith(os.path.realpath(self.repo) + os.sep), package)

    def test_a_given_directory_that_is_not_a_worktree_is_an_error_and_untouched(self):
        plain = os.path.join(self.tmp, "plain")
        os.makedirs(plain)
        with open(os.path.join(plain, "keep.txt"), "w") as handle:
            handle.write("mine\n")
        ran = self.repro("BugTests/reproduces", extra=("--worktree", plain))
        self.assertFails(ran)
        self.assertEqual(sorted(os.listdir(plain)), ["keep.txt"])
        with open(os.path.join(plain, "keep.txt")) as handle:
            self.assertEqual(handle.read(), "mine\n")
        self.assertEqual(self.calls(), [])

    def test_a_given_worktree_is_created_and_kept(self):
        worktree = os.path.join(self.tmp, "wt")
        self.assertReproduced(self.repro("BugTests/reproduces", extra=("--worktree", worktree)))
        self.assertTrue(os.path.isdir(worktree))
        self.assertEqual(len(self.worktrees()), 2)
        self.assertEqual(os.path.realpath(self.calls()[0]["snapshot"]["package"]), os.path.realpath(worktree))

    def test_a_given_registered_worktree_is_reused_and_unchanged_tests_keep_their_mtime(self):
        worktree = os.path.join(self.tmp, "wt")
        self.assertReproduced(self.repro("BugTests/reproduces", extra=("--worktree", worktree)))
        untouched = os.path.join(worktree, "Tests", "XTests", "UntouchedTests.swift")
        before = os.stat(untouched).st_mtime_ns
        with open(os.path.join(worktree, "stale.txt"), "w") as handle:
            handle.write("left by an earlier run\n")
        self.assertReproduced(self.repro("BugTests/reproduces", extra=("--worktree", worktree)))
        self.assertEqual(os.stat(untouched).st_mtime_ns, before)
        self.assertFalse(os.path.exists(os.path.join(worktree, "stale.txt")))
        self.assertEqual(len(self.worktrees()), 2)
        self.assertEqual(self.calls()[0]["snapshot"]["x"], BASE_FILES["Sources/X/X.swift"])
        self.assertEqual(self.calls()[-1]["snapshot"]["x"], HEAD_FILES["Sources/X/X.swift"])
        self.assertEqual(self.calls()[-1]["snapshot"]["new_tests"], NEW_TESTS)

    def test_a_registered_worktree_whose_folder_was_deleted_does_not_block_a_later_run(self):
        worktree = os.path.join(self.tmp, "wt")
        self.assertReproduced(self.repro("BugTests/reproduces", extra=("--worktree", worktree)))
        shutil.rmtree(worktree)
        self.assertReproduced(self.repro("BugTests/reproduces", extra=("--worktree", worktree)))
        self.assertTrue(os.path.isdir(worktree))

    def test_a_given_scratch_path_is_passed_on_and_kept(self):
        scratch = os.path.join(self.tmp, "scratch")
        os.makedirs(scratch)
        self.assertReproduced(self.repro("BugTests/reproduces", extra=("--scratch-path", scratch)))
        for call in self.calls():
            argv = call["argv"]
            self.assertEqual(argv[argv.index("--scratch-path") + 1], scratch)
        self.assertTrue(os.path.isdir(scratch))

    def test_prepare_runs_in_the_worktree(self):
        worktree = os.path.join(self.tmp, "wt")
        ran = self.repro("BugTests/reproduces", extra=("--worktree", worktree, "--prepare", "echo ready > prepared.txt"))
        self.assertReproduced(ran)
        self.assertEqual(self.calls()[0]["snapshot"]["prepared"], "ready\n")

    def test_a_failing_prepare_is_an_error_before_any_build(self):
        ran = self.repro("BugTests/reproduces", extra=("--prepare", "exit 3"))
        self.assertFails(ran)
        self.assertEqual(self.calls(), [])
        self.assertEqual(len(self.worktrees()), 1)

    def test_head_defaults_to_head_and_may_be_given(self):
        ran = self.repro("BugTests/reproduces", extra=("--head", "feature"))
        self.assertReproduced(ran)


class ReproRuns(Repro):
    def test_the_swift_calls_see_no_credentials_and_no_aws_files(self):
        self.assertReproduced(self.repro("BugTests/reproduces"))
        calls = self.calls()
        self.assertEqual(len(calls), 5 + 2 * product_builds())
        for call in calls:
            env = call["env"]
            for name in ("GH_TOKEN", "GITHUB_TOKEN", "OPENAI_API_KEY", "SOME_API_KEY", "AWS_ACCESS_KEY_ID",
                         "AWS_SECRET_ACCESS_KEY", "AWS_SESSION_TOKEN", "AWS_PROFILE", "ALLINONEIME_CLAUDE_LIVE"):
                self.assertIsNone(env[name], name)
            self.assertEqual(env["AWS_CONFIG_FILE"], "/nonexistent/aws-config")
            self.assertEqual(env["AWS_SHARED_CREDENTIALS_FILE"], "/nonexistent/aws-credentials")
            self.assertEqual(env["SWIFT_DEBUG_CONCURRENCY_ENABLE_COOPERATIVE_QUEUES"], "0")

    def test_the_build_builds_the_tests_in_the_worktree(self):
        self.assertReproduced(self.repro("BugTests/reproduces"))
        base_build, head_build = without_product_builds(self.runs_of("build"))
        for build in (base_build, head_build):
            self.assertIn("--build-tests", build["argv"])
            self.assertIn("--package-path", build["argv"])
            self.assertIn("--scratch-path", build["argv"])
        self.assertEqual(base_build["argv"][base_build["argv"].index("--scratch-path") + 1],
                         head_build["argv"][head_build["argv"].index("--scratch-path") + 1])

    def test_the_first_run_skips_the_build_and_filters_and_the_confirm_runs_serially(self):
        self.assertReproduced(self.repro("BugTests/reproduces"))
        first, confirm, head = self.runs_of("test")
        self.assertIn("--skip-build", first["argv"])
        self.assertIn("--filter", first["argv"])
        self.assertNotIn("--no-parallel", first["argv"])
        self.assertIn("--xunit-output", first["argv"])
        self.assertIn("--no-parallel", confirm["argv"])
        self.assertIn("--skip-build", confirm["argv"])
        self.assertIn("--filter", confirm["argv"])
        self.assertNotEqual(first["argv"][first["argv"].index("--xunit-output") + 1],
                            confirm["argv"][confirm["argv"].index("--xunit-output") + 1])
        for argument in ("--no-parallel", "--skip-build", "--filter", "--xunit-output"):
            self.assertIn(argument, head["argv"])

    def test_the_build_comes_before_the_runs(self):
        self.assertReproduced(self.repro("BugTests/reproduces"))
        built = product_builds()
        self.assertEqual([call["argv"][0] for call in self.calls()],
                         ["build"] * (1 + built) + ["test", "test"] + ["build"] * (1 + built) + ["test"])
        self.assertEqual([call["phase"] for call in self.calls()],
                         ["base"] * (3 + built) + ["head"] * (2 + built))

    def test_the_confirm_run_is_not_made_when_nothing_failed(self):
        self.repro("BugTests/reproduces", runs=[{"results": [case("BugTests", "reproduces()", "pass")]}])
        self.assertEqual(len(self.runs_of("test")), 1)

    def test_a_swift_exit_status_does_not_matter(self):
        runs = [dict(FAILING[0], exit=0), dict(FAILING[1], exit=0)]
        self.assertReproduced(self.repro("BugTests/reproduces", runs=runs))

    def test_the_credentials_of_the_script_are_not_printed(self):
        ran = self.repro("BugTests/reproduces")
        for secret in ("ghp_secret", "ghs_secret", "sk-secret", "key-secret"):
            self.assertNotIn(secret, ran.text)


class ReproWorktreeSafety(Repro):
    def own_repo(self):
        return make_repo(self.tmp, HEAD_FILES, deleted=["Tests/XTests/Gone.swift"])

    def test_a_worktree_made_by_someone_else_is_refused_and_untouched(self):
        root = self.own_repo()
        other = os.path.join(self.tmp, "mine")
        git(root, "worktree", "add", "--detach", other, "main")
        write_files(other, {"Sources/X/X.swift": "let value = 99\n", "notes.txt": "unsaved\n"})
        ran = self.repro("BugTests/reproduces", repo=root, extra=("--worktree", other))
        self.assertFails(ran)
        self.assertEqual(read_file(os.path.join(other, "notes.txt")), "unsaved\n")
        self.assertEqual(read_file(os.path.join(other, "Sources/X/X.swift")), "let value = 99\n")
        self.assertEqual(self.calls(), [])

    def test_the_main_checkout_is_refused_and_untouched(self):
        root = self.own_repo()
        write_files(root, {"notes.txt": "unsaved\n", "Sources/X/X.swift": "let value = 77\n"})
        ran = self.repro("BugTests/reproduces", repo=root, extra=("--worktree", root))
        self.assertFails(ran)
        self.assertEqual(read_file(os.path.join(root, "notes.txt")), "unsaved\n")
        self.assertEqual(read_file(os.path.join(root, "Sources/X/X.swift")), "let value = 77\n")
        self.assertEqual(git(root, "rev-parse", "--abbrev-ref", "HEAD"), "feature")
        self.assertEqual(self.calls(), [])

    def test_a_worktree_this_tool_made_is_still_reused(self):
        root = self.own_repo()
        worktree = os.path.join(self.tmp, "wt")
        self.assertReproduced(self.repro("BugTests/reproduces", repo=root, extra=("--worktree", worktree)))
        self.assertReproduced(self.repro("BugTests/reproduces", repo=root, extra=("--worktree", worktree)))


def read_file(path):
    try:
        with open(path) as handle:
            return handle.read()
    except OSError:
        return None


class FailClosedAndMerged(FollowUpCase):
    def test_a_failed_second_read_of_the_earlier_pr_fails_the_check(self):
        module = load_script()

        class Flaky:
            def read(self, repo, number):
                raise module.ReadError("couldn't read %s#%d" % (repo, number))

        errors = module.manual_verification_errors(Flaky(), "acme/core", module.Ref(None, 4))
        self.assertEqual(len(errors), 1, errors)
        self.assertIn("couldn't", errors[0].lower())
        self.assertIn("#4", errors[0])

    def test_an_earlier_pr_that_vanishes_on_the_second_read_fails_the_check(self):
        module = load_script()

        class Gone:
            def read(self, repo, number):
                return None

        errors = module.manual_verification_errors(Gone(), "acme/core", module.Ref(None, 4))
        self.assertEqual(len(errors), 1, errors)
        self.assertIn("#4", errors[0])

    def test_an_open_linked_pr_is_an_error(self):
        self.fixture("acme/core", 4, body="Not done.", merged=False, state="open")
        self.fixture("acme/core", 9, body=fields(follow="#4"))
        self.assertFails(self.check_pr(9), "#4 isn't merged")

    def test_a_closed_but_unmerged_linked_pr_is_an_error(self):
        self.fixture("acme/core", 4, body="Abandoned.", merged=False, state="closed")
        self.fixture("acme/core", 9, body=fields(follow="#4"))
        self.assertFails(self.check_pr(9), "#4 isn't merged")

    def test_a_linked_pr_without_a_merged_field_is_an_error(self):
        self.fixture("acme/core", 4, body="Unknown.", state="closed")
        self.fixture("acme/core", 9, body=fields(follow="#4"))
        self.assertFails(self.check_pr(9), "#4 isn't merged")

    def test_an_unmerged_pr_deeper_in_a_chain_is_an_error(self):
        self.fixture("acme/core", 3, body="Older.", merged=False, state="open")
        self.fixture("acme/core", 4, body=fields(follow="#3"), merged=True, state="closed")
        self.fixture("acme/core", 9, body=fields(follow="#4", why="the first fix missed a case"))
        self.assertFails(self.check_pr(9), "#3 isn't merged")


def load_script():
    import importlib.util
    spec = importlib.util.spec_from_file_location("check_pr_rules_under_test", SCRIPT)
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    return module


class ReproQualifiedNames(Repro):
    def other_module(self, name, other_status):
        return [{"results": [case("BugTests", name, "pass"), ["OtherTests.BugTests", name, other_status]]},
                {"results": [["OtherTests.BugTests", name, other_status]]}]

    def test_a_module_qualified_name_is_not_credited_with_another_modules_failure(self):
        runs = self.other_module("reproduces()", "fail")
        ran = self.repro("XTests.BugTests/reproduces()", runs=runs)
        self.assertFails(ran, "None of the reproduction tests fails")

    def test_the_qualified_name_of_an_unchanged_module_is_not_credited(self):
        runs = self.other_module("reproduces()", "fail")
        ran = self.repro("OtherTests.BugTests/reproduces()", runs=runs)
        self.assertFails(ran, "None of the reproduction tests fails")

    def test_an_unqualified_name_is_not_credited_with_an_unchanged_modules_failure(self):
        runs = [{"results": [["OtherTests.BugTests", "reproduces()", "fail"]]},
                {"results": [["OtherTests.BugTests", "reproduces()", "fail"]]}]
        ran = self.repro("BugTests/reproduces", runs=runs)
        self.assertFails(ran, "None of the reproduction tests fails")

    def test_a_name_with_other_argument_labels_is_not_credited(self):
        runs = [{"results": [case("BugTests", "parameterized(value:)", "fail")]},
                {"results": [case("BugTests", "parameterized(value:)", "fail")]}]
        ran = self.repro("BugTests/parameterized(other:)", runs=runs)
        self.assertFails(ran, "None of the reproduction tests fails")

    def test_the_same_argument_labels_are_credited(self):
        runs = [{"results": [case("BugTests", "parameterized(value:)", "fail"),
                             case("BugTests", "parameterized(other:)", "pass")]},
                {"results": [case("BugTests", "parameterized(value:)", "fail")]}]
        self.assertReproduced(self.repro("BugTests/parameterized(value:)", runs=runs))

    def test_an_unqualified_name_still_matches_by_its_base_name(self):
        runs = [{"results": [case("BugTests", "parameterized(value:)", "fail")]},
                {"results": [case("BugTests", "parameterized(value:)", "fail")]}]
        self.assertReproduced(self.repro("BugTests/parameterized", runs=runs))


QUALITY_YML = os.path.join(HERE, "..", ".github", "workflows", "quality.yml")


def workflow_text():
    with open(QUALITY_YML) as handle:
        return handle.read()


def pull_request_types(text):
    block = re.search(r"^  pull_request:\n((?:    .*\n|\n)+)", text, re.M)
    types = re.search(r"^    types:\s*\[([^\]]*)\]", block.group(1), re.M) if block else None
    if types is None:
        return ["opened", "synchronize", "reopened"]
    return [name.strip() for name in types.group(1).split(",")]


def job_block(text, name):
    found = re.search(r"^  %s:\n((?:    .*\n|\n)+)" % re.escape(name), text, re.M)
    return found.group(1) if found else ""


class QualityWorkflowRerun(unittest.TestCase):
    def test_the_pull_request_trigger_includes_every_needed_type(self):
        types = pull_request_types(workflow_text())
        for name in ("opened", "synchronize", "reopened", "ready_for_review", "edited", "labeled", "unlabeled"):
            self.assertIn(name, types, "pull_request types: %s" % types)

    def test_no_job_is_skipped_by_the_event_action(self):
        text = workflow_text()
        jobs = re.findall(r"^  ([a-z][\w-]*):\n", text[text.index("\njobs:"):], re.M)
        self.assertIn("gate", jobs)
        for job in jobs:
            block = job_block(text, job)
            self.assertTrue(block, job)
            conditions = re.findall(r"^    if: (.*)$", block, re.M)
            for condition in conditions:
                self.assertNotIn("github.event.action", condition, job)

    def test_nothing_in_the_jobs_reads_the_event_action(self):
        text = workflow_text()
        self.assertNotIn("github.event.action", text[text.index("\njobs:"):])

    def test_the_gate_reads_only_its_own_needs(self):
        block = job_block(workflow_text(), "gate")
        self.assertTrue(block)
        self.assertIn("needs.", block)
        for word in ("run_id", "gh run", "gh api", "RUN_ID", "HEAD_SHA", "actions/runs"):
            self.assertNotIn(word, block)

    def test_the_gate_has_no_actions_permission(self):
        text = workflow_text()
        self.assertNotRegex(text, r"actions:\s*read")
        self.assertNotRegex(job_block(text, "gate"), r"^    permissions:", re.M)

    def test_a_label_or_body_edit_reads_the_pull_request_afresh(self):
        block = job_block(workflow_text(), "follow-up-check")
        self.assertIn("--pr", block)
        self.assertNotIn("github.event.pull_request.body", block)
        self.assertNotIn("github.event.pull_request.labels", block)


class FollowUpMalformedLinks(FollowUpCase):
    def linked(self, value):
        self.fixture("acme/core", 10, body=fields(follow="#5"))
        self.fixture("acme/core", 5, body="Bug fix: yes\nFollow-up of: %s\n" % value, merged=True, state="closed")
        return self.check_pr(10)

    def test_a_linked_pr_with_a_hash_and_letters_fails_with_a_clear_message(self):
        self.assertFails(self.linked("#abc"), "#5", "Follow-up of")

    def test_a_linked_pr_with_the_words_pr_and_a_number_fails(self):
        self.assertFails(self.linked("PR 12"), "#5", "Follow-up of")

    def test_a_linked_pr_with_a_url_that_is_not_a_pull_request_fails(self):
        self.assertFails(self.linked("https://github.com/acme/app/issues/3"), "#5", "Follow-up of")

    def test_a_linked_pr_with_two_follow_up_lines_fails(self):
        self.fixture("acme/core", 10, body=fields(follow="#5"))
        self.fixture("acme/core", 5, body="Bug fix: yes\nFollow-up of: #4\nFollow-up of: #3\n", merged=True)
        self.assertFails(self.check_pr(10), "#5", "Follow-up of")

    def test_a_linked_old_pr_without_the_line_still_ends_the_chain(self):
        self.fixture("acme/core", 10, body=fields(follow="#5"))
        self.fixture("acme/core", 5, body="Bug fix: yes\nReproduction test: none\n", merged=True)
        self.assertPasses(self.check_pr(10))


class FieldMarkdownCleanup(FollowUpCase):
    def names_of(self, line):
        ran = self.check_body("Bug fix: yes\n%s\nFollow-up of: none\n" % line)
        self.assertPasses(ran)
        return ran.out.get("tests")

    def test_double_underscores_inside_a_name_stay(self):
        self.assertEqual(self.names_of("Reproduction test: BugTests/reproduce__focus"), "BugTests/reproduce__focus")

    def test_a_name_with_single_underscores_stays(self):
        self.assertEqual(self.names_of("Reproduction test: BugTests/s2_aKeyHeld_stays"), "BugTests/s2_aKeyHeld_stays")

    def test_a_backticked_name_with_double_underscores_stays(self):
        self.assertEqual(self.names_of("Reproduction test: `BugTests/reproduce__focus`"), "BugTests/reproduce__focus")

    def test_a_name_starting_with_double_underscores_stays(self):
        self.assertEqual(self.names_of("Reproduction test: BugTests/__lead"), "BugTests/__lead")

    def test_bold_markers_around_the_label_are_still_dropped(self):
        self.assertEqual(self.names_of("__Reproduction test:__ BugTests/reproduces"), "BugTests/reproduces")
        self.assertEqual(self.names_of("**Reproduction test:** BugTests/reproduces"), "BugTests/reproduces")


def product_builds():
    return 1 if builds_the_input_method() else 0


def without_product_builds(calls):
    return [call for call in calls if "--product" not in call["argv"]]


def builds_the_input_method():
    try:
        with open(os.path.join(HERE, "..", "Makefile")) as handle:
            return "APP_NAME" in handle.read()
    except OSError:
        return False


@unittest.skipUnless(builds_the_input_method(), "only the macOS shell builds the input method")
class ReproBuiltInputMethod(Repro):
    def test_the_product_is_built_in_the_scratch_directory_on_both_revisions(self):
        self.assertReproduced(self.repro("BugTests/reproduces"))
        scratch = None
        products = []
        for call in self.runs_of("build"):
            argv = call["argv"]
            scratch = argv[argv.index("--scratch-path") + 1]
            if "--product" in argv:
                products.append((call["phase"], argv[argv.index("--product") + 1]))
        self.assertEqual(sorted(products), [("base", "AllInOneIME"), ("head", "AllInOneIME")], self.calls())

    def test_the_test_runs_get_the_built_input_method_in_the_scratch_directory(self):
        self.assertReproduced(self.repro("BugTests/reproduces"))
        runs = self.runs_of("test")
        self.assertTrue(runs)
        for call in runs:
            argv = call["argv"]
            scratch = argv[argv.index("--scratch-path") + 1]
            binary = call["env"]["ALLINONEIME_TEST_BINARY"]
            self.assertIsNotNone(binary, "ALLINONEIME_TEST_BINARY is not set for %s" % argv)
            self.assertTrue(binary.startswith(scratch + os.sep), binary)
            self.assertEqual(os.path.basename(binary), "AllInOneIME")
            self.assertTrue(os.path.isabs(binary))

    def test_a_binary_path_from_the_callers_environment_is_not_passed_on(self):
        ran = self.repro("BugTests/reproduces", env={"ALLINONEIME_TEST_BINARY": "/somewhere/else/AllInOneIME"})
        self.assertReproduced(ran)
        for call in self.runs_of("test"):
            self.assertNotEqual(call["env"]["ALLINONEIME_TEST_BINARY"], "/somewhere/else/AllInOneIME")


def test_ids():
    found = []
    for name, value in sorted(globals().items()):
        if isinstance(value, type) and issubclass(value, unittest.TestCase) and value.__module__ == __name__:
            found += ["%s.%s" % (name, method) for method in unittest.defaultTestLoader.getTestCaseNames(value)]
    return found


def run_in_parallel(workers):
    groups = [(0, []) for _ in range(workers)]
    for number, test_id in enumerate(test_ids()):
        groups[number % workers][1].append(test_id)
    children = [subprocess.Popen([sys.executable, "-B", os.path.abspath(__file__), *names], stdout=subprocess.PIPE,
                                 stderr=subprocess.STDOUT, text=True) for _, names in groups if names]
    outputs = [child.communicate()[0] for child in children]
    ran = sum(int(match.group(1)) for text in outputs for match in re.finditer(r"^Ran (\d+) tests?", text, re.M))
    failed = any(child.returncode for child in children)
    if failed:
        sys.stdout.write("\n".join(outputs))
    print("Ran %d tests in %d processes: %s" % (ran, len(children), "FAILED" if failed else "OK"))
    return 1 if failed else 0


if __name__ == "__main__":
    if len(sys.argv) > 1:
        unittest.main()
    sys.exit(run_in_parallel(max(1, min(6, os.cpu_count() or 1))))
