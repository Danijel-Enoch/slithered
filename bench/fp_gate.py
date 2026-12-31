#!/usr/bin/env python3
"""False-positive gate over audited production code.

Audited, widely reviewed codebases are the only honest referee for a new detector: a High
finding in one of them is a false positive until argued otherwise. This records a ceiling per
codebase and fails when a change raises one.

  python3 bench/fp_gate.py <dir-of-clones>          # report
  python3 bench/fp_gate.py <dir-of-clones> --update  # re-record the ceilings

Clone the corpora first:
  for r in OpenZeppelin/openzeppelin-contracts Vectorized/solady transmissions11/solmate \
           Uniswap/v3-core Uniswap/v4-core ProjectOpenSea/seaport \
           aave-dao/aave-v3-origin morpho-org/morpho-blue; do
    git clone --depth 1 "https://github.com/$r" "$(basename $r)"
  done
"""
import json, os, subprocess, sys
from collections import Counter

ROOT = sys.argv[1]
UPDATE = "--update" in sys.argv
HERE = os.path.dirname(os.path.abspath(__file__))
BIN = os.path.join(HERE, "..", "slithered")
CEILINGS = os.path.join(HERE, "fp_ceilings.json")

# Where each clone keeps its sources, so vendored dependencies are not counted twice.
SUBDIRS = {"openzeppelin-contracts": "contracts", "aave-v3-origin": "src",
           "seaport": "contracts", "v3-core": "contracts", "v4-core": "src",
           "solady": "src", "solmate": "src", "morpho-blue": "src"}

ceilings = json.load(open(CEILINGS)) if os.path.exists(CEILINGS) else {}
measured, failures = {}, []

names = sorted(d for d in os.listdir(ROOT) if os.path.isdir(os.path.join(ROOT, d)))
print(f"{'codebase':<26} {'files':>6} {'findings':>9} {'High':>6} {'Medium':>7}   ceiling")
print("-" * 78)
for name in names:
    path = os.path.join(ROOT, name, SUBDIRS.get(name, ""))
    if not os.path.isdir(path):
        continue
    p = subprocess.run([BIN, "detect", path, "--json"], capture_output=True, text=True)
    objs = [json.loads(l) for l in p.stdout.splitlines() if l.strip().startswith("{")]
    if not objs:
        continue
    c = Counter(f["impact"] for o in objs for f in o["findings"])
    high, medium = c.get("High", 0), c.get("Medium", 0)
    measured[name] = {"high": high, "medium": medium, "files": len(objs)}
    want = ceilings.get(name)
    note = ""
    if want is None:
        note = "  (new, recording)" if UPDATE else "  <- NO CEILING RECORDED"
    elif high > want["high"] or medium > want["medium"]:
        note = f"  <- OVER (was {want['high']}/{want['medium']})"
        failures.append(f"{name}: High {high} > {want['high']}" if high > want["high"]
                        else f"{name}: Medium {medium} > {want['medium']}")
    elif high < want["high"] or medium < want["medium"]:
        note = f"  improved from {want['high']}/{want['medium']}"
    print(f"{name:<26} {len(objs):>6} {sum(o['count'] for o in objs):>9} {high:>6} {medium:>7}{note}")

tot_h = sum(v["high"] for v in measured.values())
tot_m = sum(v["medium"] for v in measured.values())
tot_f = sum(v["files"] for v in measured.values())
print("-" * 78)
print(f"{'TOTAL':<26} {tot_f:>6} {'':>9} {tot_h:>6} {tot_m:>7}")

if UPDATE:
    json.dump(measured, open(CEILINGS, "w"), indent=2, sort_keys=True)
    print(f"\nrecorded {len(measured)} ceilings to {os.path.relpath(CEILINGS)}")
elif failures:
    print("\nfailures:")
    for f in failures:
        print(f"  - {f}")
    sys.exit(1)
