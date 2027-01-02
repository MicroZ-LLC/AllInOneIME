import re, sys
lines = open(sys.argv[1], errors="replace").read().split("\n")
heads = [i for i, l in enumerate(lines) if re.match(r"^ {4}\d+ Thread_", l)]
print("threads:", *[lines[i].strip() for i in heads[:6]], sep="\n  ")
if not heads:
    print("\n".join(l[:200] for l in lines[:60]))
    sys.exit()
start = next((i for i in heads if "main-thread" in lines[i] or "Main Thread" in lines[i]), heads[0])
stack, inclusive, rows = [], {}, []
for line in lines[start + 1:]:
    m = re.match(r"^([\s+!:|]*)(\d+) (.*?)\s+\(in ([^)]*)\)", line)
    if not m:
        if re.match(r"^ {4}\d+ Thread_", line) or not line.strip():
            break
        continue
    depth, count, name, image = len(m[1]), int(m[2]), m[3], m[4]
    while stack and stack[-1][0] >= depth:
        stack.pop()
    key = (name, image)
    if key not in [s[1] for s in stack]:
        inclusive[key] = inclusive.get(key, 0) + count
    stack.append((depth, key))
    rows.append((len(stack), count, name, image))
print(lines[start].strip())
print("-- the app's own")
for (name, image), count in sorted(inclusive.items(), key=lambda x: -x[1]):
    if image == "AllInOneIME" and count >= 8:
        print(count, name[:190])
print("-- everything else, largest")
for (name, image), count in sorted(inclusive.items(), key=lambda x: -x[1])[:130]:
    if image != "AllInOneIME":
        print(count, image, name[:150])
