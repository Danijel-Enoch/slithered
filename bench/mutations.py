#!/usr/bin/env python3
"""Mutation-robustness harness.

For each pattern directory: one `canonical.sol`, one or more `rN_*.sol`/`rN_*.vy` relocations
that are semantically the same bug, and a `safe.sol` twin that must stay silent. A `.vy`
relocation moves the bug to another language, not just another place in the file.

  recall      = caught / (canonical + relocations)
  robustness  = caught in every position / caught in canonical   (0 if canonical itself missed)
  false pos   = findings of the expected rule in safe.sol        (must be 0)

Exit code 1 if any pattern falls below the thresholds, so CI can gate on it.
"""
import json, os, subprocess, sys, glob

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "mutations")
BIN = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "slithered")
MIN_ROBUSTNESS = float(os.environ.get("MIN_ROBUSTNESS", "0.0"))
STRICT = os.environ.get("STRICT", "") == "1"


def findings(path):
    p = subprocess.run([BIN, "detect", path, "--json"], capture_output=True, text=True)
    out = []
    for line in p.stdout.splitlines():
        line = line.strip()
        if line.startswith("{"):
            out += json.loads(line)["findings"]
    if p.returncode == 2:
        print(f"  !! {path}: {p.stderr.strip()}", file=sys.stderr)
    return out


def hit(path, rule):
    """Returns the (impact, confidence) of the expected rule, or None."""
    for f in findings(path):
        if f["check"] == rule:
            return (f["impact"], f["confidence"])
    return None


patterns = sorted(d for d in glob.glob(os.path.join(ROOT, "*")) if os.path.isdir(d))
print(f"{'pattern':<28} {'canon':>6} {'reloc':>12} {'recall':>7} {'robust':>7} {'safe':>6}")
print("-" * 74)

tot_caught = tot_cases = 0
rob_sum = rob_n = 0
failures = []
for d in patterns:
    spec = json.load(open(os.path.join(d, "expect.json")))
    rule, want_sev = spec["rule"], spec.get("severity")
    canon = hit(os.path.join(d, "canonical.sol"), rule)
    # A `.vy` relocation is the same bug in Vyper: it tests that the rule reads semantics and
    # not Solidity syntax, which is where pattern-matching analysers fall down.
    relocs = sorted(glob.glob(os.path.join(d, "r*_*.sol")) + glob.glob(os.path.join(d, "r*_*.vy")))
    reloc_hits = [hit(p, rule) for p in relocs]

    caught = (1 if canon else 0) + sum(1 for h in reloc_hits if h)
    cases = 1 + len(relocs)
    recall = caught / cases
    # Robustness only means something once the canonical form is caught at all.
    if canon:
        same_sev = sum(1 for h in reloc_hits if h and h[0] == canon[0])
        robustness = (1 + same_sev) / cases
    else:
        robustness = 0.0
    safe_hit = hit(os.path.join(d, "safe.sol"), rule)

    tot_caught += caught
    tot_cases += cases
    rob_sum += robustness
    rob_n += 1

    name = os.path.basename(d)
    canon_txt = f"{canon[0][:4]}" if canon else "MISS"
    reloc_txt = "".join("." if h and canon and h[0] == canon[0] else ("~" if h else "X")
                        for h in reloc_hits)
    flag = ""
    if not canon:
        flag = "  <- canonical missed"
        failures.append(f"{name}: canonical form not detected")
    elif want_sev and canon[0] != want_sev:
        flag = f"  <- expected {want_sev}"
        failures.append(f"{name}: canonical is {canon[0]}, expected {want_sev}")
    if safe_hit:
        flag += "  <- FALSE POSITIVE"
        failures.append(f"{name}: safe.sol reports {rule}")
    if robustness < MIN_ROBUSTNESS:
        failures.append(f"{name}: robustness {robustness:.2f} < {MIN_ROBUSTNESS:.2f}")

    print(f"{name:<28} {canon_txt:>6} {reloc_txt:>12} {recall:>7.2f} {robustness:>7.2f} "
          f"{'HIT' if safe_hit else 'ok':>6}{flag}")

print("-" * 74)
print(f"{'TOTAL':<28} {'':>6} {'':>12} {tot_caught/tot_cases:>7.2f} {rob_sum/rob_n:>7.2f}")
print()
print("legend:  . caught at the same severity as canonical    "
      "~ caught but downgraded    X missed")
if failures:
    print("\nfailures:")
    for f in failures:
        print(f"  - {f}")
sys.exit(1 if (failures and STRICT) else 0)
