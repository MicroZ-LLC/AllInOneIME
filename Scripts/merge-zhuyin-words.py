#!/usr/bin/env python3
"""Adds Taiwan's words and readings to the dictionary Zhuyin types from. `make deps` runs it on the pinned downloads.

    Scripts/merge-zhuyin-words.py --spelling zhuyin.yaml --essay essay.txt --words tsi.csv \\
        --source "libchewing-data COMMIT" --date YYYY-MM-DD terra_pinyin.dict.yaml OUTPUT

rime-terra-pinyin has the readings of the mainland and writes some words the mainland's way, so in Taiwan 一起 typed as it
is said (ㄧˋ ㄑㄧˇ) gave 憶起, and 老闆 came as 老板. Chewing's word list (新酷音, LGPL-2.1-or-later) is Taiwan's own:
  - each word of it with each reading the dictionary hasn't is added, weighed as rime-essay weighs the word, or by
    Chewing's own count brought to rime-essay's scale;
  - where Taiwan writes a word otherwise (TAIWAN_FORMS), its form weighs twice the other, which stays a candidate;
  - a few readings of characters (CHARACTERS).
Nothing is taken out but 筽 read as 喔. A word that rime-essay alone had keeps the readings librime would have made for it
from its characters: librime makes none once the dictionary has the word.
"""
import argparse
import csv
import itertools
import re
import sys

SYMBOLS = dict(zip("bpmfdtnlgkhjqxZCSrzcsiuvaoeEAIOUMNKGR12345",
                   "ㄅㄆㄇㄈㄉㄊㄋㄌㄍㄎㄏㄐㄑㄒㄓㄔㄕㄖㄗㄘㄙㄧㄨㄩㄚㄛㄜㄝㄞㄟㄠㄡㄢㄣㄤㄥㄦˉˊˇˋ˙"))
TAIWAN_FORMS = (("臺", "台"), ("賬", "帳"), ("老板", "老闆"), ("計劃", "計畫"))
CHARACTERS = (("喔", "o5", "50%"), ("這", "zhei4", "5%"))
DROPPED = {("筽", "o5")}
WORD_READINGS = 32
SMALLEST_SHARE = 5


def spelling_rules(text):
    """zhuyin.yaml's pinyin_to_zhuyin: (pattern, replacement) pairs."""
    section = text.split("pinyin_to_zhuyin:", 1)[1].split("\n\n", 1)[0]
    return [(pattern, re.sub(r"\$(\d)", r"\\\1", to))
            for pattern, to in re.findall(r"^\s*- xform/(.*?)/(.*?)/", section, re.M)]


def bopomofo(syllable, rules):
    for pattern, to in rules:
        syllable = re.sub(pattern, to, syllable)
    return "".join(SYMBOLS.get(letter, letter) for letter in syllable)


def entries(body):
    for line in body.splitlines():
        if line and not line.startswith("#"):
            parts = line.split("\t")
            yield parts[0], parts[1] if len(parts) > 1 else "", parts[2] if len(parts) > 2 else ""


def essay_weights(text):
    weights = {}
    for line in text.splitlines():
        word, _, weight = line.partition("\t")
        if weight and not line.startswith("#"):
            weights[word] = int(float(weight))
    return weights


def chewing_words(lines, syllables):
    """{word: {reading: count}}, the readings in the dictionary's syllables; a word with one it hasn't is left out."""
    words = {}
    for row in csv.reader(line for line in lines if not line.startswith("#")):
        if len(row) < 3 or len(row[0]) < 2:
            continue
        reading = [syllables.get(spoken(syllable)) for syllable in row[2].split()]
        if None in reading or len(reading) != len(row[0]):
            continue
        counts = words.setdefault(row[0], {})
        code = " ".join(reading)
        counts[code] = max(counts.get(code, 0), int(row[1]))
    return words


def spoken(syllable):
    """Chewing's spelling of a syllable as zhuyin.yaml's: the first tone is written, the light one comes last."""
    if syllable.startswith("˙"):
        return syllable[1:] + "˙"
    return syllable if syllable[-1] in "ˊˇˋ˙" else syllable + "ˉ"


def taiwan_form(word):
    for other, form in TAIWAN_FORMS:
        word = word.replace(other, form)
    return word


def character_readings(listed):
    """{character: [reading]}, those librime makes a word's readings from: at least 5% of the character's use."""
    readings = {}
    for word, code, weight in listed:
        if len(word) == 1 and code:
            share = float(weight[:-1]) if weight.endswith("%") else 100
            if share >= SMALLEST_SHARE:
                readings.setdefault(word, []).append(code)
    return readings


def merged(dictionary, spelling, essay, chewing, note):
    head, body = dictionary.split("\n...\n", 1)
    listed = list(entries(body))
    rules = spelling_rules(spelling)
    syllables = {}
    for syllable in sorted({s for _, code, _ in listed for s in code.split()} | {code for _, code, _ in CHARACTERS}):
        syllables.setdefault(bopomofo(syllable, rules), syllable)
    here = {}
    for word, code, _ in listed:
        here.setdefault(word, set()).add(code)
    weights = essay_weights(essay)
    words = chewing_words(chewing, syllables)
    if not words:
        sys.exit("merge-zhuyin-words: no word read: is the word list the one the Makefile pins?")
    characters = character_readings(listed)
    shared = [word for word in words if weights.get(word)]
    counted = sum(max(words[word].values()) for word in shared)
    scale = sum(weights[word] for word in shared) / counted if counted else 1

    others = {}
    for word in itertools.chain(weights, here, words):
        form = taiwan_form(word)
        if form != word:
            others.setdefault(form, []).append(word)

    added = {}

    def add(word, code, weight):
        if (word, code) not in DROPPED:
            added[(word, code)] = max(added.get((word, code), 0), weight)

    def made(word):
        choices = [characters.get(character, []) for character in word]
        return (" ".join(codes) for codes in itertools.islice(itertools.product(*choices), WORD_READINGS))

    def listed_readings(word):
        return set(here.get(word, ())) | set(words.get(word, ()))

    for word, counts in words.items():
        if taiwan_form(word) != word:
            continue
        weight = weights.get(word, int(max(counts.values()) * scale))
        for code in set(counts) - here.get(word, set()):
            add(word, code, weight)
        if word in weights and word not in here:
            for code in made(word):
                add(word, code, weight)
    for form, written in others.items():
        if len(form) < 2:
            continue
        weight = 2 * max([weights.get(word, 0) for word in [form, *written]] + [1])
        codes = listed_readings(form).union(*(listed_readings(word) for word in written))
        for code in codes or {code for word in written for code in made(word)}:
            add(form, code, weight)

    kept = []
    for line in body.splitlines():
        parts = line.split("\t")
        if tuple(parts[:2]) in DROPPED or len(parts) > 1 and (parts[0], parts[1]) in added:
            continue
        kept.append(line)
    pairs = {tuple(line.split("\t")[:2]) for line in kept}
    lines = kept + ["\t".join(row) for row in CHARACTERS if (row[0], row[1]) not in pairs]
    lines += [f"{word}\t{code}\t{weight}" for (word, code), weight in sorted(added.items())]
    return f"{head.replace('# Rime dictionary', '# Rime dictionary' + note, 1)}\n...\n" + "\n".join(lines) + "\n", len(added)


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n", 1)[0])
    for name in ("--spelling", "--essay", "--words", "--source", "--date"):
        parser.add_argument(name, required=True)
    parser.add_argument("dictionary")
    parser.add_argument("output")
    options = parser.parse_args()

    def read(path):
        with open(path, encoding="utf-8") as file:
            return file.read()

    note = (f"\n#\n# Changed by AllInOneIME ({options.date}): words, readings and weights added from {options.source}"
            "\n# (Copyright (c) libchewing Core Team, LGPL-2.1-or-later) by Scripts/merge-zhuyin-words.py of"
            "\n# https://github.com/MicroZ-LLC/AllInOneIME. This file is under the LGPL-3.0, as rime-terra-pinyin is.\n#")
    text, count = merged(read(options.dictionary), read(options.spelling), read(options.essay),
                         read(options.words).splitlines(), note)
    with open(options.output, "w", encoding="utf-8") as file:
        file.write(text)
    print(f"merge-zhuyin-words: {count} words and readings added")


if __name__ == "__main__":
    main()
