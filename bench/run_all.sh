#!/bin/sh
# Runs every head-to-head benchmark. Needs slither, echidna, halmos, forge and solc-select
# on PATH, plus a built ./slithered (run `blood build` first).
set -eu
cd "$(dirname "$0")/.."

CORPUS_EXTRA="${1:-}"   # optional: a third-party tree of .sol files

echo "=============================================================="
echo " 0. mutation robustness — is a bug still found when it moves?"
echo "=============================================================="
python3 bench/mutations.py

echo
echo "=============================================================="
echo " 1. detect vs slither — purpose-built 0.8 corpus"
echo "=============================================================="
SOLC=0.8.20 python3 bench/compare_detect.py bench/corpus

if [ -n "$CORPUS_EXTRA" ]; then
  echo
  echo "=============================================================="
  echo " 2. detect vs slither — $CORPUS_EXTRA"
  echo "=============================================================="
  python3 bench/compare_corpus.py "$CORPUS_EXTRA" 0.4.25
fi

if [ -n "${FP_CORPUS:-}" ]; then
  echo
  echo "=============================================================="
  echo " 2b. false-positive gate — audited production code"
  echo "=============================================================="
  python3 bench/fp_gate.py "$FP_CORPUS"
fi

echo
echo "=============================================================="
echo " 2c. Vyper front end — snekmate"
echo "=============================================================="
if [ -n "${VYPER_CORPUS:-}" ]; then
  python3 bench/compare_vyper.py "$VYPER_CORPUS"
else
  echo "set VYPER_CORPUS=<a tree of .vy files> to run this step"
fi

echo
echo "=============================================================="
echo " 2d. bytecode front end — does a finding survive decompilation?"
echo "=============================================================="
python3 bench/compare_bytecode.py

echo
echo "=============================================================="
echo " 3. fuzz vs echidna"
echo "=============================================================="
solc-select use 0.8.20 >/dev/null 2>&1 || true
TEST_LIMIT="${TEST_LIMIT:-200000}" RUNS="${RUNS:-400}" python3 bench/compare_fuzz.py

echo
echo "=============================================================="
echo " 3b. fuzz vs echidna — invariants that span two contracts"
echo "=============================================================="
python3 bench/compare_cross.py

echo
echo "--- search power: hit rate over 200 seeds at shipped defaults ---"
python3 bench/search_power.py 200 100 200

echo
echo "--- search power: the same cases on a four-call budget ---"
python3 bench/search_power.py 12500 4 50 || true

echo
echo "=============================================================="
echo " 4. prove vs halmos"
echo "=============================================================="
python3 bench/compare_prove.py
