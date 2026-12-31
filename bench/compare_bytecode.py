#!/usr/bin/env python3
"""Does a finding survive the trip through bytecode?

Runs `slithered detect` twice over the same contract — once on its Solidity source, once on
the runtime bytecode it compiles to — and checks that every High/Medium finding from the
source is recovered from the bytecode alone. Needs `heimdall` on PATH.

Exit code 1 if any source finding is lost, so CI can gate on it.
"""
import json, os, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
BIN = os.path.join(HERE, "..", "slithered")
CASES = [("Vault.sol", "Vault.bin")]


def findings(path):
    p = subprocess.run([BIN, "detect", path, "--json"], capture_output=True, text=True)
    if p.returncode == 2:
        print(f"  !! {path}: {p.stderr.strip()}", file=sys.stderr)
        return None
    out = []
    for line in p.stdout.splitlines():
        line = line.strip()
        if line.startswith("{"):
            out += json.loads(line)["findings"]
    return {(f["check"], f["element"]) for f in out if f["impact"] in ("High", "Medium")}


if subprocess.run(["which", "heimdall"], capture_output=True).returncode != 0:
    print("heimdall not on PATH — skipping the bytecode comparison")
    sys.exit(0)

print(f"{'contract':<16} {'source':>8} {'bytecode':>9} {'recovered':>10} {'lost':>5}")
print("-" * 54)
lost_any = []
for src_name, bin_name in CASES:
    src = findings(os.path.join(HERE, "bytecode", src_name))
    dec = findings(os.path.join(HERE, "bytecode", bin_name))
    if src is None or dec is None:
        lost_any.append(src_name)
        continue
    lost = src - dec
    print(f"{src_name:<16} {len(src):>8} {len(dec):>9} {len(src) - len(lost):>10} {len(lost):>5}")
    for check, element in sorted(lost):
        print(f"    lost: {check} on {element}")
    # Extra bytecode findings are decompilation noise, not a failure.
    for check, element in sorted(dec - src):
        print(f"    only from bytecode: {check} on {element}")
    if lost:
        lost_any.append(src_name)

print()
if lost_any:
    print(f"FAIL — findings lost through decompilation: {', '.join(lost_any)}")
    sys.exit(1)
print("every High/Medium source finding was recovered from runtime bytecode alone")
