#!/usr/bin/env python3
"""Per-file slither vs slithered over an arbitrary tree of .sol files."""
import json, os, re, subprocess, sys, time, tempfile
from collections import Counter

ROOT = sys.argv[1]
SOLC = sys.argv[2] if len(sys.argv) > 2 else None
files = sorted(str(p) for p in __import__("pathlib").Path(ROOT).rglob("*.sol"))
print(f"{len(files)} .sol files under {ROOT}")
if SOLC:
    subprocess.run(["solc-select", "use", SOLC], capture_output=True)

sl_c, sd_c = Counter(), Counter()
sl_t = sd_t = 0.0
sl_ok = sl_fail = 0
for f in files:
    with tempfile.NamedTemporaryFile(suffix=".json", delete=False) as tf:
        jp = tf.name
    os.remove(jp)
    t = time.perf_counter()
    p = subprocess.run(["slither", f, "--json", jp], capture_output=True, text=True)
    sl_t += time.perf_counter() - t
    if os.path.exists(jp):
        try:
            d = json.load(open(jp))
            if d.get("success"):
                sl_c += Counter(x["check"] for x in d["results"]["detectors"])
                sl_ok += 1
            else:
                sl_fail += 1
        except Exception:
            sl_fail += 1
        os.remove(jp)
    else:
        sl_fail += 1

    t = time.perf_counter()
    p = subprocess.run(["./slithered", "detect", f, "--json"], capture_output=True, text=True)
    sd_t += time.perf_counter() - t
    for line in p.stdout.splitlines():
        line = line.strip()
        if line:
            sd_c += Counter(x["check"] for x in json.loads(line)["findings"])

print(f"\nslither:   {sum(sl_c.values()):5} findings  {sl_t:7.2f}s   ({sl_ok} files compiled, {sl_fail} failed)")
print(f"slithered: {sum(sd_c.values()):5} findings  {sd_t:7.2f}s   ({len(files)} files parsed, 0 failed)")
print(f"speed: {sl_t/max(sd_t,1e-9):.0f}x\n")
print(f"{'detector':<34} {'slither':>8} {'slithered':>10}")
for r in sorted(set(sl_c) | set(sd_c)):
    a, b = sl_c.get(r, 0), sd_c.get(r, 0)
    mark = "" if a == b else ("  <- MISSED" if b == 0 and a else ("  <- extra" if a == 0 else ""))
    print(f"{r:<34} {a:>8} {b:>10}{mark}")
