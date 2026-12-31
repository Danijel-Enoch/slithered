#!/usr/bin/env python3
"""How reliably does `slithered fuzz` find a bug at a given budget?

Runs the same case under many seeds and reports the hit rate and the median calls needed.
A search change is only worth keeping if these numbers move, so run it before and after. Several
plausible-sounding changes have been reverted for failing exactly this test.

A hit rate of 1.00 means every seed tried found it. Raise `seeds` to make that claim stronger —
the whole sweep costs about ten seconds at 200 seeds, so there is little reason to run it small.

Usage: search_power.py [runs] [seq] [seeds]
"""
import json, os, statistics, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..")
BIN = os.path.join(ROOT, "slithered")

RUNS = int(sys.argv[1]) if len(sys.argv) > 1 else 200
SEQ = int(sys.argv[2]) if len(sys.argv) > 2 else 100
SEEDS = int(sys.argv[3]) if len(sys.argv) > 3 else 200

# path, contract, should_fail, shortest sequence the bug can possibly fit in
CASES = [
    ("bench/cross/OpenAllowance.sol", "Harness", True, 3),
    ("bench/cross/SolventVault.sol", "Harness", True, 1),
    ("bench/cross/ReentrantDrain.sol", "Harness", True, 2),
    ("bench/cross/SafeEscrow.sol", "Harness", False, 1),
    ("bench/fuzz/TokenHole.sol", "TokenHole", True, 2),
    # Seventeen `bump()` calls with no `reset()` between them.
    ("bench/fuzz/Counter.sol", "Counter", True, 17),
    ("bench/fuzz/Overflow.sol", "Overflow", True, 1),
    ("bench/fuzz/SafeVault.sol", "SafeVault", False, 1),
]

print(f"runs={RUNS} seq={SEQ} seeds={SEEDS}")
print(f"{'case':<18} {'want':>6} {'hit rate':>9} {'median calls':>13} {'verdict':>8}")
print("-" * 60)
bad = []
for path, contract, should_fail, min_seq in CASES:
    name = os.path.basename(path).replace(".sol", "")
    if SEQ < min_seq:
        # Not a search failure: the bug cannot fit in the budget at all.
        print(f"{name:<18} {'bug':>6} {'-':>9} {'-':>13} {f'needs seq>={min_seq}':>18}")
        continue
    hits, calls = 0, []
    for seed in range(SEEDS):
        p = subprocess.run(
            [BIN, "fuzz", path, "--contract", contract, "--runs", str(RUNS),
             "--seq", str(SEQ), "--seed", str(seed), "--no-assertions", "--json"],
            capture_output=True, text=True, cwd=ROOT)
        for line in p.stdout.splitlines():
            line = line.strip()
            if not line.startswith("{"):
                continue
            o = json.loads(line)
            if o.get("failures"):
                hits += 1
                calls.append(o.get("calls", 0))
    rate = hits / SEEDS
    med = int(statistics.median(calls)) if calls else 0
    want = "bug" if should_fail else "clean"
    if should_fail:
        ok = rate == 1.0
        verdict = "ok" if ok else f"{hits}/{SEEDS}"
    else:
        ok = rate == 0.0
        verdict = "ok" if ok else f"FP {hits}/{SEEDS}"
    if not ok:
        bad.append(os.path.basename(path))
    print(f"{name:<18} {want:>6} {rate:>9.2f} {med:>13} {verdict:>8}")

print()
print("not solid at this budget: " + (", ".join(bad) if bad else "none"))
if bad:
    sys.exit(1)
