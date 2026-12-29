#!/usr/bin/env python3
"""Puts the function names back into what a shipped AllInOneIME tells of a crash, an exception or a hang: its log, an
issue's "Recent problems", or macOS's crash report (.ips). The shipped app has no names in it, only places such as
`offset:0x1a2b3c`; they are in the symbols kept from the same build (AllInOneIME-<version>-symbols.zip, or build/symbols).

  Scripts/symbolicate.py SYMBOLS_DIR [FILE]            text (standard input without FILE), each place followed by its function
  Scripts/symbolicate.py SYMBOLS_DIR FILE.ips          the crashed thread, a frame a line
  … --arch x86_64                                      for text from an Intel Mac, whose places are named wrongly without
                                                       it (a crash report says its own)

A crash report of another build than the symbols' is refused, unless that build holds the very same code: SYMBOLS_DIR/
shipped-code.txt, what Scripts/code-hashes.py says of the shipped apps (docs/releasing.md), has its UUID with the hash that
code.txt in the .dSYM has for the symbols'. Text doesn't say its build, so take its version's."""
import argparse
import json
import os
import re
import subprocess
import sys

APP = "AllInOneIME"
UUID = re.compile(r"UUID: (\S+) \((\w+)\)")
PLACE = re.compile(r"offset:(0x[0-9a-f]+)")


def names(symbols, arch, offsets):
    if not offsets:
        return {}
    ran = subprocess.run(["atos", "-arch", arch, "-o", symbols, "-offset", *offsets], check=True, capture_output=True, text=True)
    lines = ran.stdout.splitlines()
    if len(lines) != len(offsets):
        sys.exit("symbolicate: atos answered %d of %d places" % (len(lines), len(offsets)))
    return dict(zip(offsets, lines))


def text(symbols, arch, told):
    found = names(symbols, arch, list(dict.fromkeys(PLACE.findall(told))))
    return PLACE.sub(lambda place: "%s [%s]" % (place[0], found[place[1]]), told)


def symbols_of(folder, app):
    return os.path.join(folder, app + ".dSYM", "Contents", "Resources", "DWARF", app)


def code_of(path, uuid, app):
    if not os.path.isfile(path):
        return None
    with open(path, encoding="utf-8") as file:
        lines = [line.split() for line in file]
    return next((line[1] for line in lines if line[:1] == [uuid.upper()] and line[2:] == [app["arch"], app["name"]]), None)


def has_the_same_code(folder, app, symbols_uuid):
    built = code_of(os.path.join(folder, app["name"] + ".dSYM", "Contents", "Resources", "code.txt"), symbols_uuid, app)
    return built is not None and built == code_of(os.path.join(folder, "shipped-code.txt"), app["uuid"], app)


def crash(folder, told):
    body = json.loads(told.split("\n", 1)[1])
    images, threads = body["usedImages"], body["threads"]
    raised = body.get("lastExceptionBacktrace")
    frames = raised or threads[body["faultingThread"]]["frames"]
    app = next((image for image in images if image.get("name") and os.path.isfile(symbols_of(folder, image["name"]))), None)
    if app is None:
        sys.exit("symbolicate: no symbols in %s for the report's app" % folder)
    symbols = symbols_of(folder, app["name"])
    known = subprocess.run(["dwarfdump", "--uuid", symbols], check=True, capture_output=True, text=True).stdout
    symbols_uuid = next((uuid for uuid, arch in UUID.findall(known) if arch == app["arch"]), "")
    if app["uuid"].lower() != symbols_uuid.lower() and not has_the_same_code(folder, app, symbols_uuid):
        sys.exit("symbolicate: the report is of another build (%s) than the symbols:\n%s" % (app["uuid"], known))
    # Every frame but the interrupted one is where its call returns to, which can already be the next function: look before it.
    places = [hex(frame["imageOffset"] - (1 if raised or index else 0)) for index, frame in enumerate(frames)]
    ours = [place for place, frame in zip(places, frames) if images[frame["imageIndex"]] is app]
    found = names(symbols, app["arch"], list(dict.fromkeys(ours)))
    lines = []
    for place, frame in zip(places, frames):
        image = images[frame["imageIndex"]]
        name = found[place] if image is app else frame.get("symbol", hex(frame["imageOffset"]))
        lines.append("%s  %s" % (image.get("name", "?"), name))
    return "\n".join(lines) + "\n"


def main():
    options = argparse.ArgumentParser(usage=__doc__)
    options.add_argument("symbols")
    options.add_argument("file", nargs="?")
    options.add_argument("--arch", default="arm64")
    given = options.parse_args()
    is_crash = (given.file or "").endswith(".ips")
    symbols = symbols_of(given.symbols, APP)
    if not is_crash and not os.path.isfile(symbols):
        sys.exit("symbolicate: no %s" % symbols)
    if given.file:
        with open(given.file, encoding="utf-8") as file:
            told = file.read()
    else:
        told = sys.stdin.read()
    sys.stdout.write(crash(given.symbols, told) if is_crash else text(symbols, given.arch, told))


if __name__ == "__main__":
    main()
