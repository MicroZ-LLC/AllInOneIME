#!/usr/bin/env python3
# Scripts/merge-zhuyin-words.py, on small made-up files. Offline.
#
#   python3 -B Scripts/test_merge_zhuyin_words.py

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent / "merge-zhuyin-words.py"

SPELLING = """pinyin_to_zhuyin:
  - xform/^yi/i/
  - xform/iao/iO/
  - xform/ian/iE/
  - xform/an/E/
  - xform/ang/K/
  - xform/ao/O/
  - xform/ai/A/
  - xform/wE/uE/
  - xform/^j(\\w)/j$1/

"""
DICTIONARY = """# Rime dictionary
# encoding: utf-8
---
name: terra_pinyin
use_preset_vocabulary: true
...
一\tyi1
億\tyi4
起\tqi3
老\tlao3
板\tban3
闆\tban3
臺\ttai2
台\ttai1\t30%
台\ttai2\t67%
台\tyi2\t3%
軍\tji1
筽\to5
喔\to1
這\tzhe4
老板\tlao3 ban3
"""
ESSAY = "一起\t1000\n老板\t500\n老闆\t300\n臺軍\t40\n"
WORDS = """# dc:license,LGPL-2.1-or-later,
起,9,ㄑㄧˇ
一起,10,ㄧˋ ㄑㄧˇ
億起,2,ㄧˋ ㄑㄧˇ
老闆,5,ㄌㄠˇ ㄅㄢˇ
起老,1,ㄑㄧˇ ㄆㄆˇ
"""


def merge(words=WORDS):
    with tempfile.TemporaryDirectory() as folder:
        files = {"zhuyin.yaml": SPELLING, "essay.txt": ESSAY, "tsi.csv": words, "terra.yaml": DICTIONARY}
        for name, text in files.items():
            Path(folder, name).write_text(text, encoding="utf-8")
        ran = subprocess.run(
            [sys.executable, "-B", str(SCRIPT), "--spelling", "zhuyin.yaml", "--essay", "essay.txt", "--words", "tsi.csv",
             "--source", "a word list", "--date", "2026-01-02", "terra.yaml", "out.yaml"],
            cwd=folder, capture_output=True, text=True)
        out = Path(folder, "out.yaml")
        return ran, out.read_text(encoding="utf-8") if out.exists() else ""


def rows(text):
    return [tuple(line.split("\t")) for line in text.split("\n...\n", 1)[1].splitlines()]


class MergeTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.ran, cls.text = merge()
        cls.rows = rows(cls.text) if cls.text else []

    def readings(self, word):
        return {row[1]: row[2] if len(row) > 2 else "" for row in self.rows if row[0] == word}

    def test_it_runs(self):
        self.assertEqual(self.ran.returncode, 0, self.ran.stderr)

    def test_a_word_gets_the_spoken_reading_and_keeps_the_one_librime_made(self):
        self.assertEqual(self.readings("一起"), {"yi4 qi3": "1000", "yi1 qi3": "1000"})

    def test_a_word_only_the_list_has_is_weighed_on_the_essays_scale(self):
        weight = int(self.readings("億起")["yi4 qi3"])
        self.assertTrue(0 < weight < 1000, weight)

    def test_taiwans_form_comes_first_and_the_other_stays(self):
        self.assertEqual(self.readings("老闆"), {"lao3 ban3": "1000"})
        self.assertIn(("老板", "lao3 ban3"), self.rows)

    def test_the_form_has_the_other_forms_readings_not_every_one_of_its_characters(self):
        self.assertEqual(set(self.readings("台軍")), {"tai2 ji1"})

    def test_characters(self):
        self.assertEqual(self.readings("筽"), {})
        self.assertIn("o5", self.readings("喔"))
        self.assertIn("zhei4", self.readings("這"))

    def test_a_word_with_a_syllable_the_dictionary_lacks_is_left_out(self):
        self.assertEqual(self.readings("起老"), {})

    def test_no_row_twice(self):
        pairs = [row[:2] for row in self.rows]
        self.assertEqual(len(pairs), len(set(pairs)))

    def test_the_header_says_it_is_changed_and_from_what(self):
        head = self.text.split("\n---\n")[0]
        self.assertTrue(head.startswith("# Rime dictionary\n"))
        self.assertIn("Changed by AllInOneIME (2026-01-02): words, readings and weights added from a word list\n", head)
        self.assertIn("LGPL-2.1-or-later", head)
        self.assertIn("use_preset_vocabulary: true", self.text)

    def test_a_list_without_a_word_fails_and_writes_nothing(self):
        ran, text = merge("# nothing\n")
        self.assertNotEqual(ran.returncode, 0)
        self.assertIn("no word read", ran.stderr)
        self.assertEqual(text, "")


if __name__ == "__main__":
    unittest.main()
