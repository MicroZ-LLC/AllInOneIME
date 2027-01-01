import pathlib, struct, subprocess, sys, tempfile

def pixels(path):
    with tempfile.NamedTemporaryFile(suffix=".bmp") as out:
        subprocess.run(["sips", "-s", "format", "bmp", str(path), "--out", out.name], capture_output=True, check=True)
        data = pathlib.Path(out.name).read_bytes()
    return struct.unpack("<ii", data[18:26]), data[struct.unpack("<I", data[10:14])[0]:]

one, two = map(pathlib.Path, sys.argv[1:])
print("COMPARE", one.name, two.name)
for path in sorted(one.rglob("*.png")):
    other = two / path.relative_to(one)
    if not other.exists():
        print("MISSING", path.relative_to(one)); continue
    if path.read_bytes() == other.read_bytes(): continue
    (size, a), (size2, b) = pixels(path), pixels(other)
    if size != size2: print("SIZE", path.relative_to(one), size, size2); continue
    far = [abs(x - y) for x, y in zip(a, b) if x != y]
    if far: print("DIFF", path.relative_to(one), "bytes", len(far), "most", max(far), "over8", sum(d > 8 for d in far))
