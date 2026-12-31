#!/usr/bin/env python3
"""Compare halmos and `slithered prove` on the same check_ functions."""
import json, re, subprocess, sys, time, os

PROJECT = "bench/prove"
SUITES = {
    "Checks (linear)": (f"{PROJECT}/test/Checks.t.sol", "ChecksTest", {
        "check_never_42": True,
        "check_window": True,
        "check_increment_grows": False,
        "check_cannot_empty": True,
        "check_no_overflow": True,
        "check_pair": True,
    }),
    "Hard (non-linear, bitwise, loops)": (f"{PROJECT}/test/Hard.t.sol", "HardTest", {
        "check_product": True,
        "check_mask": True,
        "check_loop": True,
        # keccak256(uint256(0)) % 1000 == 947, so there is no counterexample at x = 0;
        # halmos models the hash as uninterpreted and reports one anyway.
        "check_hash": False,
        "check_contradiction": False,
    }),
}

def timed(cmd, cwd=None):
    t = time.perf_counter()
    p = subprocess.run(cmd, capture_output=True, text=True, cwd=cwd)
    return p, time.perf_counter() - t

mark = lambda v: "-" if v is None else ("found" if v else "clean")
h_tot = s_tot = n_tot = 0
h_time = s_time = 0.0
for title, (src, contract, expect) in SUITES.items():
    p, t_h = timed(["halmos", "--contract", contract, "--loop", "12"], cwd=PROJECT)
    out = re.sub(r"\x1b\[[0-9;]*m", "", p.stdout + p.stderr)   # strip colour codes
    halmos = {}
    for m in re.finditer(r"\[(PASS|FAIL|ERROR|TIMEOUT)\]\s+(\w+)\(", out):
        halmos[m.group(2)] = (m.group(1) == "FAIL")

    p2, t_s = timed(["./slithered", "prove", src, "--json"])
    mine = {}
    for line in p2.stdout.splitlines():
        line = line.strip()
        if line.startswith("{"):
            for ch in json.loads(line)["checks"]:
                mine[ch["function"]] = (ch["result"] == "counterexample")

    print(f"\n{title}")
    print(f"{'check':<24} {'expected':>9} | {'halmos':>8} | {'slithered':>10}")
    print("-" * 62)
    for fn, want in expect.items():
        h, s = halmos.get(fn), mine.get(fn)
        h_tot += 1 if h == want else 0
        s_tot += 1 if s == want else 0
        n_tot += 1
        flag = ""
        if h == want and s != want: flag = "  <- slithered wrong"
        if s == want and h != want: flag = "  <- halmos wrong"
        print(f"{fn:<24} {mark(want):>9} | {mark(h):>8} | {mark(s):>10}{flag}")
    h_time += t_h
    s_time += t_s

print(f"\nhalmos    {h_tot}/{n_tot} correct  {h_time:6.2f}s")
print(f"slithered {s_tot}/{n_tot} correct  {s_time:6.2f}s   ({h_time/max(s_time,1e-9):.0f}x faster)")
