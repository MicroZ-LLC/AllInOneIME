#!/usr/bin/env python3
"""Says what code each executable holds, a line an architecture: "UUID SHA256 ARCH NAME", the hash of its machine code
(the section __TEXT,__text) and of where in the image it starts. Two builds of one commit have different UUIDs; with the same hash, the symbols of one name the
functions of the other. Signing doesn't change it. docs/releasing.md says when to run it; Scripts/symbolicate.py reads it.

  Scripts/code-hashes.py EXECUTABLE ...
"""
import hashlib
import os
import struct
import sys
import uuid

ARCHS = {0x0100000C: "arm64", 0x01000007: "x86_64"}
FAT, THIN = 0xCAFEBABE, 0xFEEDFACF
SEGMENT, UUID = 0x19, 0x1B


def slices(data):
    if struct.unpack_from(">I", data)[0] != FAT:
        return [data]
    entries = [struct.unpack_from(">5I", data, 8 + 20 * index) for index in range(struct.unpack_from(">I", data, 4)[0])]
    return [data[offset:offset + size] for _, _, offset, size, _ in entries]


def code(data):
    magic, cpu, _, _, commands = struct.unpack_from("<5I", data)
    if magic != THIN:
        sys.exit("code-hashes: not a 64-bit Mach-O executable")
    at, name, found = 32, None, None
    for _ in range(commands):
        command, size = struct.unpack_from("<2I", data, at)
        if command == UUID:
            name = str(uuid.UUID(bytes=data[at + 8:at + 24])).upper()
        elif command == SEGMENT:
            base = struct.unpack_from("<Q", data, at + 24)[0]
            for index in range(struct.unpack_from("<I", data, at + 64)[0]):
                section = at + 72 + 80 * index
                section_name, segment, address, length, offset = struct.unpack_from("<16s16s2QI", data, section)
                if (segment.rstrip(b"\0"), section_name.rstrip(b"\0")) == (b"__TEXT", b"__text"):
                    start = struct.pack("<Q", address - base)
                    found = hashlib.sha256(start + data[offset:offset + length]).hexdigest()
        at += size
    if not name or not found or cpu not in ARCHS:
        sys.exit("code-hashes: no UUID, no code or an unknown architecture")
    return name, found, ARCHS[cpu]


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    for path in sys.argv[1:]:
        with open(path, "rb") as file:
            data = file.read()
        for part in slices(data):
            print(*code(part), os.path.basename(path))


if __name__ == "__main__":
    main()
