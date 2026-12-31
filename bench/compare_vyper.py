#!/usr/bin/env python3
"""Vyper front end over a real codebase.

Slither dropped Vyper support, so there is no head-to-head here: this measures parse coverage
and the High/Medium findings, which is what a reviewer has to triage. Every finding listed is
expected to be checked by hand and recorded in bench/VERDICTS.md.

Usage: compare_vyper.py <dir of .vy files>
Exit code 1 if any file fails to parse, or if High/Medium exceeds VYPER_CEILING (default 3).
"""
import json, os, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
BIN = os.path.join(HERE, "..", "slithered")
CEILING = int(os.environ.get("VYPER_CEILING", "3"))

if len(sys.argv) < 2:
    print(__doc__)
    sys.exit(2)
root = sys.argv[1]

on_disk = []
for dirpath, _, names in os.walk(root):
    # `mocks/` is test scaffolding, which slithered skips the same way it skips `test/`.
    if os.sep + "mocks" in dirpath + os.sep:
        continue
    on_disk += [os.path.join(dirpath, n) for n in names if n.endswith(".vy")]

t0 = time.time()
p = subprocess.run([BIN, "detect", root, "--json"], capture_output=True, text=True)
elapsed = time.time() - t0

objs = [json.loads(l) for l in p.stdout.splitlines() if l.strip().startswith("{")]
parsed = {o["file"] for o in objs}
findings = [f for o in objs for f in o["findings"]]
serious = [f for f in findings if f["impact"] in ("High", "Medium")]

print(f"{len(on_disk)} .vy modules under {root} (mocks excluded)")
print(f"slithered:  {len(parsed)} parsed   {len(findings)} findings   {elapsed:.2f}s")
missing = [f for f in on_disk if os.path.realpath(f) not in {os.path.realpath(x) for x in parsed}]
for f in missing:
    print(f"  !! failed to parse: {f}")
print()

print(f"{'impact':<8}{'check':<24}{'file':<42}{'line':>6}  element")
print("-" * 96)
for f in sorted(serious, key=lambda f: (f["impact"], f["file"], f["line"])):
    rel = os.path.relpath(f["file"], root)
    print(f"{f['impact']:<8}{f['check']:<24}{rel:<42}{f['line']:>6}  {f['element']}")
print()

if missing:
    print(f"FAIL — {len(missing)} file(s) did not parse")
    sys.exit(1)
if len(serious) > CEILING:
    print(f"FAIL — {len(serious)} High/Medium over the ceiling of {CEILING}")
    sys.exit(1)
print(f"{len(serious)} High/Medium, at or under the ceiling of {CEILING}")
