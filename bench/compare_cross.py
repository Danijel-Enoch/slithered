#!/usr/bin/env python3
"""Compare echidna and `slithered fuzz` on invariants that span two contracts.

Each case is a system of two or three contracts whose property reads state from more than one of
them, so neither contract can be shown wrong on its own. Echidna needs `allContracts: true` to
call anything outside the harness; slithered drives the whole deployed system by default.

Usage: compare_cross.py
Exit code 1 if slithered gets any verdict wrong.
"""
import json, os, re, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..")
BIN = os.path.join(ROOT, "slithered")
# Each tool runs at its own shipped default, and the call counts are printed so the budgets are
# visible: echidna's default test limit is 50,000 calls, slithered's default is 200 sequences of
# up to 100 calls. Pinning slithered to a short `--seq` was how an earlier version of this harness
# produced a 2,000-call budget against echidna's 50,000 and then called the gap a weakness.
LIMIT = int(os.environ.get("TEST_LIMIT", "50000"))

CASES = [
    ("cross/SolventVault.sol",  "Harness", True,
     "an unchecked transferFrom credits a depositor who sent nothing"),
    ("cross/ReentrantDrain.sol","Harness", True,
     "an attacker contract re-enters on receive and is paid twice"),
    ("cross/OpenAllowance.sol", "Harness", True,
     "a third party drains the escrow through a token with no allowance check"),
    ("cross/SafeEscrow.sol",    "Harness", False,
     "the same shape done correctly — must stay clean"),
]

CONFIG = os.path.join(HERE, "cross", "echidna.yaml")


def timed(cmd):
    t = time.perf_counter()
    p = subprocess.run(cmd, capture_output=True, text=True, cwd=ROOT)
    return p, time.perf_counter() - t


have_echidna = subprocess.run(["which", "echidna"], capture_output=True).returncode == 0
if not have_echidna:
    print("echidna not on PATH — running slithered only")

print(f"{'case':<22} {'expect':>7} | {'echidna':>9} {'secs':>7} {'calls':>7} | "
      f"{'slithered':>10} {'secs':>7} {'calls':>6}")
print("-" * 90)

e_right = s_right = 0
wrong = []
for rel, contract, should_fail, _why in CASES:
    path = os.path.join("bench", rel)
    if have_echidna:
        p, t_e = timed(["echidna", path, "--contract", contract, "--config", CONFIG,
                        "--test-mode", "property", "--test-limit", str(LIMIT)])
        out = p.stdout + p.stderr
        e_failed = "failed!" in out
        e_verdict = "FOUND" if e_failed else "clean"
        if e_failed == should_fail:
            e_right += 1
    else:
        t_e, e_verdict = 0.0, "-"

    p2, t_s = timed([BIN, "fuzz", path, "--contract", contract,
                     "--no-assertions", "--json"])
    s_failed, s_calls = False, 0
    for line in p2.stdout.splitlines():
        line = line.strip()
        if not line.startswith("{"):
            continue
        o = json.loads(line)
        s_calls = o.get("calls", 0)
        s_failed = len(o.get("failures", [])) > 0
    s_verdict = "FOUND" if s_failed else "clean"
    if s_failed == should_fail:
        s_right += 1
    else:
        wrong.append(rel)

    expect = "bug" if should_fail else "clean"
    name = os.path.basename(rel).replace(".sol", "")
    flag = ""
    if have_echidna and (e_verdict == "clean") and should_fail:
        flag = "   <- echidna missed it"
    print(f"{name:<22} {expect:>7} | {e_verdict:>9} {t_e:>7.2f} {LIMIT:>7} | "
          f"{s_verdict:>10} {t_s:>7.2f} {s_calls:>6}{flag}")

print()
for rel, _c, _f, why in CASES:
    print(f"  {os.path.basename(rel):<26} {why}")
print()
if have_echidna:
    print(f"correct verdicts — echidna {e_right}/{len(CASES)}, slithered {s_right}/{len(CASES)}")
else:
    print(f"correct verdicts — slithered {s_right}/{len(CASES)}")

if wrong:
    print(f"FAIL — wrong verdict on: {', '.join(wrong)}")
    sys.exit(1)
