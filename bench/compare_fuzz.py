#!/usr/bin/env python3
"""Compare echidna and `slithered fuzz` on the same property contracts."""
import json, re, subprocess, sys, time, os

CASES = [
    ("bench/fuzz/TokenHole.sol", "TokenHole", "property", True),
    ("bench/fuzz/Counter.sol",   "Counter",   "property", True),
    ("bench/fuzz/SafeVault.sol", "SafeVault", "property", False),
    ("bench/fuzz/Overflow.sol",  "Overflow",  "overflow", True),
]
LIMIT = int(os.environ.get("TEST_LIMIT", "50000"))
RUNS = int(os.environ.get("RUNS", "500"))

def timed(cmd):
    t = time.perf_counter()
    p = subprocess.run(cmd, capture_output=True, text=True)
    return p, time.perf_counter() - t

print(f"{'contract':<12} {'expect':>7} | {'echidna':>9} {'secs':>7} {'calls':>6} | "
      f"{'slithered':>10} {'secs':>7} {'calls':>6}")
print("-" * 86)
agree = 0
e_right, s_right = [], []
for path, name, mode, should_fail in CASES:
    p, t_e = timed(["echidna", path, "--contract", name, "--test-mode", mode,
                    "--test-limit", str(LIMIT)])
    out = p.stdout + p.stderr
    e_failed = "failed!" in out
    m = re.search(r"Call sequence:\n((?:\s+\S.*\n)+)", out)
    e_calls = len([l for l in m.group(1).strip().splitlines()]) if m else 0

    cmd = ["./slithered", "fuzz", path, "--contract", name, "--runs", str(RUNS), "--json"]
    if mode == "property":
        cmd.append("--no-assertions")
    p2, t_s = timed(cmd)
    s_failed, s_calls = False, 0
    for line in p2.stdout.splitlines():
        line = line.strip()
        if not line.startswith("{"):
            continue
        d = json.loads(line)
        if d["failures"]:
            s_failed = True
            s_calls = min(len(f["sequence"]) for f in d["failures"])
    e_ok = e_failed == should_fail
    s_ok = s_failed == should_fail
    note = ""
    if e_ok and not s_ok: note = "   <- slithered wrong"
    if s_ok and not e_ok: note = "   <- echidna missed it"
    if not e_ok and not s_ok: note = "   <- both wrong"
    agree += 1 if (e_ok and s_ok) else 0
    e_right.append(e_ok); s_right.append(s_ok)
    print(f"{name:<12} {'bug' if should_fail else 'clean':>7} | "
          f"{'FOUND' if e_failed else 'clean':>9} {t_e:>7.2f} {e_calls:>6} | "
          f"{'FOUND' if s_failed else 'clean':>10} {t_s:>7.2f} {s_calls:>6}{note}")
print(f"\ncorrect verdicts — echidna {sum(e_right)}/{len(CASES)}, "
      f"slithered {sum(s_right)}/{len(CASES)}")
