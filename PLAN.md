# Plan: making slithered find more real bugs

**Status: proposal, awaiting review. Nothing here is implemented yet.**

Grounded in the research critique, in the three head-to-heads already in `BENCHMARKS.md`, and in
a mutation experiment run against slithered itself (§0). Ordered so that the engine work that
*unblocks* detectors comes before the detectors.

---

## 0. What the measurement says

Eight semantically-equivalent relocations of bugs slithered already catches in canonical
position (`/tmp/mut`, to be moved into `bench/mutations/`):

| mutation | canonical verdict | laundered verdict |
|---|---|---|
| `tx.origin` auth inside a modifier | Medium | Medium ✅ |
| `tx.origin` auth behind an internal helper | Medium | Medium ✅ |
| `tx.origin` copied into a local first | Medium | Medium ✅ |
| `delegatecall` target read from storage an unprotected setter writes | High / High | **Medium / Low** |
| `delegatecall` target laundered through a local | High / High | **Medium / Low** |
| arbitrary-send destination laundered through a local | High / Medium | **nothing** |
| reentrancy where the state write sits in an internal function | High / Medium | **nothing** |
| low-level call result stored in a struct field, never read | Medium | Medium ✅ |

**Two false negatives and two severity collapses.** One root cause: `param_derived()` compares
the *text* of an expression against parameter names, and the reentrancy matcher compares write
names against state names, with no def-use chain and no interprocedural reach. This is exactly
the brittleness the mutation study reports for Slither, and it is measurable here.

That makes the ordering obvious: **dataflow first, detectors second.** Roughly 60% of the hack
patterns in §2 are unreachable without it.

---

## 1. Engine work

### E1 — Intra-procedural def-use and taint (the unblocker)

Today `Flow` records *that* a name was read or written. It needs to record *what flowed into it*.

- Add a per-function `Taint` map: local or storage key → set of `Source`
  (`Param(i)`, `Sender`, `Value`, `BlockData`, `Storage(name)`, `CallReturn(fn)`, `Const`).
- Propagate across `VarDecl`, `Assign`, and expression evaluation, with a fixpoint over loop
  bodies (two passes is enough for the shapes Solidity produces; cap and record if not).
- Replace every `param_derived(f, text)` and `mentions_name(...)` call site with
  `taint_of(expr).contains(.Param)`.

Fixes M05 and M07 outright and restores M04's severity. Touches: `flow.blood` (new module
`taint.blood`), and ~12 call sites in `detect.blood`.

**Risk:** the taint map changes the input to nearly every rule at once. Mitigated by E1's
differential gate (§3) — the existing corpora must produce byte-identical output except on the
mutation set.

### E2 — Interprocedural summaries (1–2 hops)

Per function, compute a summary once, then let callers inherit it:

```
Summary { writes_state: Set<str>, reads_state: Set<str>, external_calls: bool,
          sends_value: bool, has_sender_guard: bool, reverts_always: bool,
          returns_taint: Set<Source> }
```

Resolve direct internal calls (already resolvable — `find_func`), iterate to a fixpoint with a
depth cap of 3 and recursion detection. Then:

- reentrancy sees a state write inside a callee (fixes M06);
- `has_access_control` sees a guard inside a helper, not only a modifier;
- `unchecked-transfer` sees a wrapper like SafeERC20's `_callOptionalReturn`.

### E3 — Cross-contract resolution within a file

Resolve `IERC20(token).transfer(...)` to the interface declaration already parsed in the same
file: argument counts, return types, and `view`-ness. Needed by most of §2 and it removes the
ERC-721-vs-ERC-20 heuristic that currently guesses from the type name.

### E4 — Reachability triage via the existing prover

The Slither authors proposed symbolic execution over SlithIR. slithered **already has a concolic
executor** (`prove`), so the cheap version is: for each candidate finding, ask the prover whether
the dangerous statement is reachable at all. Reachable → keep the confidence; provably
unreachable within bounds → downgrade or drop; bound hit → keep and mark.

This is the differentiator worth building, and it is maybe 150 lines given what exists. Do it
*after* E1–E3, as a confidence filter rather than a gate, so a prover limitation can never
suppress a true finding.

### Explicitly not doing

- ~~**Vyper / language-agnostic IR.** A second front end for a tool this size is not worth it.~~
  **Reversed and done.** `vyper.blood` reads `.vy`/`.vyi` by turning indentation into blocks and
  Vyper's builtins into the call shapes the existing rules already read, so no detector is
  language-specific. Measured by a Vyper twin of all 11 mutation patterns: every detector fires
  at the same severity as on the Solidity original.
- ~~**No bytecode layer.**~~ **Reversed and done.** `bytecode.blood` recognises runtime bytecode,
  a `.bin` file or a deployed address and shells out to heimdall, then parses the result as
  Solidity. `bench/compare_bytecode.py` gates on every High/Medium source finding being
  recovered from bytecode alone.
- **A real SMT backend.** `BENCHMARKS.md` already says halmos wins here and why; competing is
  not the goal.
- **Full cross-file import resolution.** Large, and the single-file limitation is documented
  and understood.

### Cross-contract invariants — done

The interpreter now deploys every contract in a file at its own address with its own storage,
runs external calls for real, and fires `receive`/`fallback` on a value transfer, so an invariant
that reads two contracts can be falsified and an attacker contract can re-enter. `fuzz` drives the
whole system, matching echidna's `allContracts`. Measured in `bench/compare_cross.py`: 4/4 against
echidna's 4/4, and §4b of `BENCHMARKS.md` records the two bugs it exposed in slithered itself
(unreachable contract addresses in the argument generator, and `1e24` evaluating to zero).

Still open on this axis: deployment is inferred rather than scripted (one instance per contract,
one file).

Coverage saturation is closed. A sequence now also earns a corpus place by leaving the contracts
in a configuration of populated slots nothing has produced before, and sequence shape is drawn
per sequence so one in four runs is nearly monotone. All eight fuzz cases are found by 200 of 200
seeds at shipped defaults, `Counter` included — it was 19/20. A per-comparison-site ladder was
built for this and measured *worse*; §4b of `BENCHMARKS.md` records it alongside four other
reverted attempts.

The argument dictionary that was open here is done: it mines every literal in the source and each
one ±1, holds every deployed address and sender, and folds in the values storage is observed to
hold as runs go by. With a matching bias — an address argument is the calling account a third of
the time — and corpus entries being mutated whole rather than rebuilt from a prefix, the
three-call cross-contract bug went from unreachable at short budgets to found in 169 calls at
shipped defaults. §4b of `BENCHMARKS.md` has the before/after.

### Vyper module imports — the one known gap

Vyper 0.4 modules (`from ..auth import access_control`, `uses: access_control`) are recorded but
not followed. A guard whose revert happens inside the imported module is therefore invisible:
on snekmate, `timelock_controller._execute` is reported as `arbitrary-send-eth` even though its
caller is gated, because the gate ends in `access_control._check_role(role, msg.sender)` in
another file.

Following imports is not a parser change — expressions and statements live in **per-file arenas**,
so merging a module means remapping every expression id in its bodies into the host unit. That is
the next real piece of work on the Vyper side, and it is why the gap is documented rather than
patched with a name-matching heuristic for `_check_role`-shaped calls, which is exactly the
pattern-matching fragility this plan set out to remove.

---

## 2. Detectors from incidents

Each gets a one-line invariant, a severity, and the engine prerequisite. Grouped by what they
need, so the order follows §1. At implementation time each family will be cross-checked against
the installed `contract-audit:*` skill corpora (distilled from thousands of medium-or-above
audit findings) rather than written from memory alone.

### Group A — needs only E1 (taint)

| detector | invariant | sev | incident class |
|---|---|---|---|
| `arbitrary-send-eth` *(hardening)* | a value transfer's destination must not be param-tainted without a guard | High | the M07 miss |
| `controlled-delegatecall` *(hardening)* | a `delegatecall` target must not be param- or unprotected-storage-tainted | High | Parity 2017 |
| `unchecked-oracle-staleness` | if `latestRoundData()` is called, `updatedAt` and `answeredInRound` must be read | High | repeated Chainlink staleness losses |
| `spot-price-oracle` | `getReserves()` / `slot0()` / a `balanceOf` ratio must not flow into a price or a collateral value | High | Mango 2022 ($114M), Polter 2024 |
| `missing-slippage-guard` | a swap's `amountOutMin` must not be a literal `0`, and `deadline` must not be `block.timestamp` | High | routine sandwich losses |
| `unsafe-downcast` | a narrowing cast of a tainted value must be bounds-checked | Medium | several silent-truncation losses |
| `fee-on-transfer-accounting` | credit the measured balance delta, not the requested `amount` | High | repeated rebasing/FoT token losses |
| `ecrecover-zero-address` | `ecrecover`'s result must be compared against `address(0)` before use | High | signature-bypass class |

### Group B — needs E2 (summaries)

| detector | invariant | sev | incident class |
|---|---|---|---|
| `reentrancy-eth` *(hardening)* | the post-call write may live in a callee (the M06 miss) | High | the canonical class |
| `read-only-reentrancy` | a `view` function reading a balance/supply that a mutating path updates *after* an external call | High | Curve/Vyper 2023, Sentiment 2023, dForce 2023 |
| `cross-function-reentrancy` | two functions sharing state where one makes an external call before writing it | High | the class the single-function rule misses |
| `unprotected-initializer` | an `initialize`-shaped function must be guarded, and an implementation must disable initializers | High | Parity 2017, Wormhole implementation 2022 |
| `missing-sender-guard-in-helper` | a guard found only in a callee still counts (precision, not recall) | — | removes FPs E2 creates |

### Group C — needs E3 (cross-contract)

| detector | invariant | sev | incident class |
|---|---|---|---|
| `erc4626-inflation` | share mint must not round to zero; a first deposit needs a virtual offset or dead shares | High | Hundred Finance 2023 ($7M), Onyx 2023 |
| `rounding-direction` | deposits round down in the user's favour and withdrawals round up — the reverse is a leak | Medium | Compound-style precision leaks |
| `signature-replay` | an EIP-712 digest must bind a nonce, a deadline and `chainid` | High | cross-chain replay class |
| `duplicate-signers` | a multi-signature loop must enforce strict address ordering | High | Ronin 2022 ($624M) threshold class |
| `unvalidated-bridge-message` | an inbound message must be marked consumed and its source checked against immutable config | High | Nomad 2022 ($190M), Poly Network 2021 ($611M) |
| `flashloan-governance` | voting power must come from a snapshot, not a current-block balance | High | Beanstalk 2022 ($182M) |
| `storage-gap-missing` | an upgradeable base must reserve a `__gap` | Medium | upgrade collision class |

### Group D — cheap, no prerequisite

`two-step-ownership` (Low), `create2-redeploy` (Medium, Tornado governance 2023),
`transfer-gas-stipend` (Low, post-EIP-1884), `unbounded-array-growth` (Medium).

**Count:** 24 new or hardened detectors, taking slithered from 50 to ~70.

---

## 3. How we test it — the part that decides whether any of this is real

### T1 — `bench/mutations/` becomes a first-class harness

The thing that found §0. Structure: for each pattern, **one canonical file plus ≥3
semantically-equivalent relocations plus ≥1 known-safe twin.**

Two metrics, both printed per detector:

- **recall** = caught / (canonical + relocations)
- **robustness** = caught-in-all-positions / caught-in-canonical — this is the number §0 scores
  0.50 on today, and the number E1/E2 exist to move

The safe twins give a false-positive rate per detector, so recall can never be bought with
noise. Target: **robustness ≥ 0.9 and zero safe-twin findings** before any detector is called
done.

### T2 — The FP budget becomes a hard gate

`BENCHMARKS.md` records 12 High / 25 Medium on OpenZeppelin's 264 files. That becomes a
**ceiling the harness enforces**. Any change that pushes High above 12 fails until either the
finding is shown to be real or the rule is fixed. This is the single most important guard: every
detector in §2 is a plausible FP source, and audited code is the only honest referee.

### T3 — Differential gate for E1/E2

Before and after the dataflow change, run both binaries over all corpora and diff the JSON. The
diff must contain **only** the mutation-set improvements. Anything else is a regression to
explain before merging. This is what makes a rewrite of the taint layer safe.

### T4 — The three head-to-heads stay as regression gates

`./bench/run_all.sh` must keep: no detector class slither reports that slithered misses, 4/4 on
the echidna corpus, 11/11 on the halmos corpora.

### T5 — Unit tests per detector, naming the incident

Every new rule ships with a Blood test built from the **real shape** of the incident it comes
from, plus the fixed version asserting silence. Same convention as the existing upstream-issue
tests.

### T6 — Pair detect with fuzz (closing the loop)

For patterns that are really invariants — `erc4626-inflation`, `rounding-direction`,
`flashloan-governance` — generate the property harness rather than only reporting statically:
`slithered harness <file>` emits an `echidna_*` property that slithered's own fuzzer then tries
to break. A static finding confirmed by a dynamic counterexample is a different grade of
evidence, and it is the "pair static with dynamic" point from the critique made concrete.

---

## 4. Sequencing

| phase | contents | gate to pass |
|---|---|---|
| **1** | T1 harness + mutation corpus, scoring today's 50 detectors | baseline robustness published |
| **2** | E1 taint, rewire existing rules | T3 diff clean; robustness ≥ 0.9 on Group-A shapes |
| **3** | Group A detectors | T1 + T2 + T5 |
| **4** | E2 summaries, reentrancy hardening | T3 clean; M06 caught |
| **5** | Group B detectors | T1 + T2 + T5 |
| **6** | E3 cross-contract, Group C detectors | T1 + T2 + T5 |
| **7** | Group D, E4 reachability triage, T6 harness generation | full `run_all.sh` + FP ceiling |

Phases 1–2 are the ones worth doing first even if the rest is dropped: they convert a measured
weakness into a measured strength and make every later detector cheaper to write correctly.

---

## 5. Honest risks

- **New detectors are FP machines.** `spot-price-oracle` and `rounding-direction` in particular
  will fire on correct code. T2's ceiling is what stops this shipping; expect some rules to end
  up Low-confidence or behind a flag.
- **E1 touches everything.** The taint rewrite changes the input to nearly every rule at once;
  T3 is the only thing making that safe. If the diff is not clean, the phase does not land.
- **Hack-derived patterns are shape-matching, not understanding.** `flashloan-governance`
  recognises a snapshot-vs-current-balance shape; it cannot tell whether a given protocol's
  economics actually break. Economic bugs stay out of reach, and the README should keep saying so.
- **Single-file analysis caps Group C.** `unvalidated-bridge-message` and `storage-gap-missing`
  genuinely want cross-file resolution. Expect partial coverage and say which half is covered.
- **Scope.** This is ~3x the current detector count and two new engine layers. If only part gets
  built, phases 1, 2 and 4 are the ones with lasting value.
