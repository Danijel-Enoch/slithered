#!/usr/bin/env python3
"""Compare slither and slithered on the same corpus, detector by detector."""
import json, subprocess, sys, time, os
from collections import Counter

CORPUS = sys.argv[1] if len(sys.argv) > 1 else "bench/corpus"
OUT = "bench/out"
os.makedirs(OUT, exist_ok=True)

def run(cmd, repeats=1, **kw):
    """Best of `repeats` runs, so page-in cost does not dominate a fast tool."""
    best, p = None, None
    for _ in range(repeats):
        t = time.perf_counter()
        p = subprocess.run(cmd, capture_output=True, text=True, **kw)
        dt = time.perf_counter() - t
        best = dt if best is None else min(best, dt)
    return p, best

subprocess.run(["solc-select", "use", os.environ.get("SOLC", "0.8.20")], capture_output=True)
sj = f"{OUT}/slither.json"
if os.path.exists(sj): os.remove(sj)
def _clean():
    if os.path.exists(sj): os.remove(sj)
import functools
_orig = subprocess.run
def _run_clean(cmd, **kw):
    _clean()
    return _orig(cmd, **kw)
subprocess.run = _run_clean
p_sl, t_sl = run(["slither", CORPUS, "--json", sj], repeats=3)
subprocess.run = _orig
slither = Counter()
if os.path.exists(sj):
    d = json.load(open(sj))
    slither = Counter(x["check"] for x in d["results"]["detectors"])

p_sd, t_sd = run(["./slithered", "detect", CORPUS, "--json"], repeats=5)
slithered = Counter()
for line in p_sd.stdout.splitlines():
    line = line.strip()
    if line:
        slithered += Counter(f["check"] for f in json.loads(line)["findings"])

# slithered names its rules after slither's where they mean the same thing
ALIAS = {"unchecked-arithmetic": "solc-version", "unprotected-critical-write": None,
         "missing-events-access-control": "events-access", "timestamp": "timestamp"}

n_sl, n_sd = sum(slither.values()), sum(slithered.values())
print(f"corpus: {CORPUS}")
print(f"{'tool':<12} {'findings':>9} {'seconds':>9}")
print(f"{'slither':<12} {n_sl:>9} {t_sl:>9.2f}")
print(f"{'slithered':<12} {n_sd:>9} {t_sd:>9.3f}  ({t_sl/max(t_sd,1e-9):.0f}x faster)")
print()
rules = sorted(set(slither) | set(slithered))
print(f"{'detector':<32} {'slither':>8} {'slithered':>10}  verdict")
missing, extra = [], []
for r in rules:
    a, b = slither.get(r, 0), slithered.get(r, 0)
    if a == b: v = "match"
    elif b == 0: v = "MISSED"; missing.append((r, a))
    elif a == 0: v = "extra"; extra.append((r, b))
    elif b < a: v = f"short by {a-b}"; missing.append((r, a-b))
    else: v = f"+{b-a} more"
    print(f"{r:<32} {a:>8} {b:>10}  {v}")
print()
print(f"rules slither reports that slithered does not: {[r for r,_ in missing]}")
print(f"rules only slithered reports: {[r for r,_ in extra]}")
