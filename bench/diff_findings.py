#!/usr/bin/env python3
"""Attribute findings to a single change by diffing two binaries over the same tree.

  python3 bench/diff_findings.py <baseline-binary> <candidate-binary> <path...>

Prints what the candidate adds and removes, keyed on (file, rule, contract, element, line),
so a change that was meant to close one gap cannot quietly widen anything else.
"""
import json, subprocess, sys
from collections import Counter

base_bin, cand_bin = sys.argv[1], sys.argv[2]
paths = sys.argv[3:]


def findings(binary, path):
    p = subprocess.run([binary, "detect", path, "--json"], capture_output=True, text=True)
    out = set()
    meta = {}
    for line in p.stdout.splitlines():
        line = line.strip()
        if not line.startswith("{"):
            continue
        d = json.loads(line)
        for f in d["findings"]:
            key = (d["file"], f["check"], f["contract"], f["element"], f["line"])
            out.add(key)
            meta[key] = f
    return out, meta


base_all, cand_all = set(), set()
cand_meta = {}
for path in paths:
    b, _ = findings(base_bin, path)
    c, cm = findings(cand_bin, path)
    base_all |= b
    cand_all |= c
    cand_meta.update(cm)

added = cand_all - base_all
removed = base_all - cand_all
print(f"baseline  {len(base_all)} findings")
print(f"candidate {len(cand_all)} findings")
print(f"added     {len(added)}")
print(f"removed   {len(removed)}")

if added:
    print("\nadded, by rule and severity:")
    for (rule, imp), n in Counter((k[1], cand_meta[k]["impact"]) for k in added).most_common():
        print(f"  {n:4} {imp:13} {rule}")
    print("\nadded High/Medium in full:")
    shown = 0
    for k in sorted(added, key=lambda k: (cand_meta[k]["impact"], k[0])):
        if cand_meta[k]["impact"] not in ("High", "Medium"):
            continue
        shown += 1
        if shown > 40:
            print("  ...")
            break
        f = cand_meta[k]
        print(f"  [{f['impact']}/{f['confidence']}] {f['check']}  {k[0].split('/')[-1]}:{k[4]}  "
              f"{k[2]}.{k[3]}")
if removed:
    print("\nremoved, by rule:")
    for rule, n in Counter(k[1] for k in removed).most_common():
        print(f"  {n:4} {rule}")
