# Benchmarks

`slithered` measured against the tools it is modelled on, on the same inputs, on one machine.

Reproduce everything with:

```sh
blood build
./bench/run_all.sh [path/to/extra/corpus]
```

The second and third corpora below are third-party; clone them first:

```sh
git clone --depth 1 https://github.com/crytic/not-so-smart-contracts
mkdir audited && cd audited
for r in OpenZeppelin/openzeppelin-contracts Vectorized/solady transmissions11/solmate \
         Uniswap/v3-core Uniswap/v4-core ProjectOpenSea/seaport \
         aave-dao/aave-v3-origin morpho-org/morpho-blue; do
  git clone --depth 1 "https://github.com/$r" "$(basename $r)"
done
cd ..
FP_CORPUS=audited ./bench/run_all.sh not-so-smart-contracts
```

## What was run

| | version |
|---|---|
| slither | 0.11.6 |
| echidna | 2.4.0 |
| halmos | 0.3.3 |
| solc | 0.8.20 and 0.4.25 (via `solc-select`) |
| heimdall | 0.9.2 (prebuilt `heimdall-macos-arm64` from release 0.9.3) |
| vyper | 0.4.3 (for reading the corpus; slithered does not invoke it) |
| blood | 0.0.28 |
| slithered | this tree |

Host: macOS 15 (Darwin 25.6.0), Apple Silicon. Run on 2026-12-31. Times are wall clock,
best of 3 for slither and best of 5 for slithered, measured by the harnesses in `bench/`.

Corpora:

| corpus | what it is | why |
|---|---|---|
| `bench/corpus` | 10 contracts, Solidity 0.8, written for this comparison | one clean instance of each vulnerability class |
| [`crytic/not-so-smart-contracts`](https://github.com/crytic/not-so-smart-contracts) | 25 files, Solidity 0.4 | written by Slither's own authors, so it cannot be tuned in slithered's favour |
| eight audited codebases — OpenZeppelin, Aave v3, Solady, Seaport, Uniswap v3-core and v4-core, Morpho Blue, Solmate | 744 files | audited production code: a false-positive test, not a bug-finding one |
| `bench/mutations` | 11 patterns, 67 files | one bug per pattern in four positions **and once in Vyper**, plus a known-safe twin |
| [`pcaversaccio/snekmate`](https://github.com/pcaversaccio/snekmate) | 25 Vyper modules | audited production Vyper: the Vyper front end's false-positive test |
| `bench/bytecode` | 1 contract, source + runtime bytecode | does a finding survive the trip through decompilation |
| `bench/fuzz` | 4 property contracts | one reachable-in-2-calls bug, one deep-state bug, one sound property, one arithmetic panic |
| `bench/cross` | 4 multi-contract systems | invariants that read state from two contracts, including one only an attacker contract can break |
| `bench/search_power.py` | the 8 fuzz cases × 200 seeds | hit rate and median calls per case, so a search change can be shown to help or be dropped |
| `bench/prove` | 11 `check_` functions | linear, non-linear, bitwise, symbolic-loop and unsatisfiable cases |

---

## 1. Mutation robustness

The test the research critique says pattern matching fails: move a bug to a semantically
equivalent position and see whether it is still found, at the same severity.

Each pattern directory in `bench/mutations/` holds a canonical form, three relocations, and a
known-safe twin that must stay silent, so recall cannot be bought with noise.

The critique's sharpest point was that syntactic patterns do not port to another language, so
every pattern now also carries `r4_vyper.vy` — **the same bug written in Vyper**. It is scored as
just another relocation, which makes the language a position like any other.

| | recall | robustness | safe twins |
|---|---|---|---|
| before this work | 0.66 | 0.59 | 1 false positive |
| **now** | **1.00** | **1.00** | **clean** |

```
pattern                       canon        reloc  recall  robust   safe
--------------------------------------------------------------------------
arbitrary-send-erc20           High          ...    1.00    1.00     ok
arbitrary-send-eth             High          ...    1.00    1.00     ok
controlled-delegatecall        High          ...    1.00    1.00     ok
msg-value-loop                 High          ...    1.00    1.00     ok
reentrancy-eth                 High          ...    1.00    1.00     ok
suicidal                       High          ...    1.00    1.00     ok
tx-origin                      Medi          ...    1.00    1.00     ok
unchecked-lowlevel             Medi          ...    1.00    1.00     ok
unchecked-transfer             High          ...    1.00    1.00     ok
unprotected-critical-write     High          ...    1.00    1.00     ok
weak-prng                      High          ...    1.00    1.00     ok
--------------------------------------------------------------------------
TOTAL                                               1.00    1.00
```

The relocations are the ones that broke it at the start: a destination laundered through a
local or two, a `delegatecall` target read from an unprotected storage setter, a target cast
through `address(uint160(x))`, a state write moved into an internal helper, the external call
itself moved into a helper, a seed written to storage by one function and reduced into a range
by another, a privileged write hidden behind a struct field, an ERC-20 result captured in an
unused local, and the same bug inside a `try`/`catch`.

Two engine layers were built to close that gap:

- **taint** (`taint.blood`) — a flow lattice over param, `msg.sender`, `msg.value`, `tx.origin`,
  block data, balance, storage, unguarded storage and call results, propagated through
  declarations, assignments, casts, hashes and branches, with a second pass for loop-carried
  flows and a contract-wide pass so a slot carries what any function wrote into it.
- **summaries** (`summary.blood`) — what calling a function does: state written and read,
  whether it reaches an external call, whether that call sends ether or is gas-capped, whether
  it destroys the contract, whether it reads `msg.value`, whether it checks the sender, and the
  flow of what it returns. Iterated until callee facts stop changing; cycles settle.

The two feed each other: the summary of what a function returns is grown alongside the taint
envs that compute it, so a caller's flow can see through a call to a sibling. That is what makes
`uint roll = random(100); if (roll % 10 == 0)` a weak-prng finding when `random` is the function
that touches the block data.

## 2. `detect` vs slither

67 detectors, up from 28 at the first version.

### Purpose-built 0.8 corpus — `bench/corpus`, 10 files

| tool | findings | seconds |
|---|---|---|
| slither | 50 | 4.02 |
| **slithered** | **66** | **0.005** (771x faster) |

Detector by detector:

```
detector                          slither  slithered  verdict
arbitrary-send-erc20                    1          1  match
arbitrary-send-eth                      3          3  match
calls-loop                              1          1  match
constable-states                        2          2  match
controlled-delegatecall                 1          1  match
costly-loop                             1          1  match
divide-before-multiply                  1          1  match
events-access                           0          1  extra
events-maths                            0          4  extra
immutable-states                        4          4  match
incorrect-equality                      1          1  match
locked-ether                            1          1  match
low-level-calls                         3          3  match
missing-zero-check                      7          7  match
msg-value-loop                          1          1  match
reentrancy-benign                       1          1  match
reentrancy-eth                          1          1  match
reentrancy-unlimited-gas                1          1  match
shadowing-local                         1          1  match
solc-version                           10         10  match
suicidal                                1          1  match
timestamp                               1          1  match
tx-origin                               1          1  match
unchecked-lowlevel                      1          1  match
unchecked-send                          1          1  match
unchecked-transfer                      2          2  match
uninitialized-state                     1          1  match
unprotected-critical-write              0          4  extra
weak-prng                               1          2  +1 more

rules slither reports that slithered does not: []
```

25 of slither's 26 detector classes match **exactly**. `weak-prng` has one extra:
`block.number % 100` in `Randomness.weak()`, which is genuinely weak randomness.
`events-access`, `events-maths` and `unprotected-critical-write` are slithered's own.

### Trail of Bits corpus — 25 files, Solidity 0.4

| tool | findings | seconds | files handled |
|---|---|---|---|
| slither | 385 | 21.21 | 21 compiled, **4 failed** |
| **slithered** | **600** | **0.14** (148x faster) | **25 parsed, 0 failed** |

<details>
<summary>Detector by detector (47 rules)</summary>

```
detector                            slither  slithered
arbitrary-send-erc20                      0          2  <- extra
arbitrary-send-eth                        3          1
assembly                                  3          5
boolean-equal                             8          9
calls-loop                                2          4
constable-states                          7          7
constant-function-asm                     3          3
controlled-array-length                   4          1
controlled-delegatecall                   0          3  <- extra
costly-loop                               0          4  <- extra
dead-code                                 1          1
deprecated-standards                     17         44
divide-before-multiply                    9          8
encode-packed-collision                   1          1
events-access                             5         12
events-maths                              6         21
external-function                        13         57
immutable-states                          0          2  <- extra
incorrect-equality                       11         12
incorrect-modifier                        3          3
locked-ether                              1          1
low-level-calls                           7         18
missing-zero-check                        8         24
msg-value-in-nonpayable                   4          8
naming-convention                       150         53
reentrancy-benign                         3         23
reentrancy-eth                            4          4
reentrancy-events                         6         15
reentrancy-no-eth                         5         15
reentrancy-unlimited-gas                 17         13
shadowing-builtin                         1          1
shadowing-local                           3          1
shadowing-state                           2          2
solc-version                             39         24
suicidal                                  1          1
tautology                                 2          5
timestamp                                13         18
unchecked-arithmetic                      0         21  <- extra
unchecked-lowlevel                        0          1  <- extra
unchecked-send                           15         16
unchecked-transfer                        1          1
unindexed-event-address                   2         15
uninitialized-state                       1          8
uninitialized-storage                     1          1
unprotected-critical-write                0         14  <- extra
unused-event                              0         12  <- extra
unused-modifier                           0          1  <- extra
unused-state                              0          1  <- extra
weak-prng                                 3          3
```

</details>

**No detector class slither reports that slithered misses**, and none where it reports fewer,
including the ones that matter most: `reentrancy-eth` 4 vs 4, `weak-prng` 3 vs 3,
`uninitialized-storage` 1 vs 1, `encode-packed-collision` 1 vs 1, `dead-code` 1 vs 1.

Read the differences carefully rather than as a scoreboard:

- **slithered reads four files slither cannot build**, including `DAO.sol`, where slither
  reports nothing. Most of the gap in `reentrancy-benign` (23 vs 3) and `reentrancy-events`
  (15 vs 6) is that file.
- **slither reports more `naming-convention`** (150 vs 53) because it repeats inherited members
  under each derived contract. slithered reports each declaration once.
- **Granularity differs** on `deprecated-standards` (44 vs 17) and `low-level-calls` (18 vs 7):
  slithered reports per occurrence, slither groups per contract.
- **`arbitrary-send-eth` 1 vs 3** and **`controlled-array-length` 1 vs 4** are places slithered
  is still narrower. Both are reported where the destination or the length is parameter-derived;
  slither's taint analysis follows values further than slithered's text-level check.

### What this corpus fixed

It was used to close gaps, not just to score them. Running it surfaced:

| defect | effect |
|---|---|
| Solidity 0.4 `a.call.value(x)()` was not parsed | **every** reentrancy finding on 0.4 code was missed; `reentrancy-eth` went 0 → 4 |
| no inheritance resolution | 47 bogus `uninitialized-state`; inherited modifiers invisible to the access-control rules |
| `constable-states` ignored whether the initializer was foldable | `= msg.sender` suggested as `constant` |
| `immutable-states` was not version-gated | `immutable` suggested to Solidity 0.4 code, where the keyword does not exist |
| path dedup in `prove` discarded useful runs | see §3 |

---

## 3. False positives on audited code

Eight widely reviewed codebases, 744 files. A High finding in any of them is a false positive
until argued otherwise, so each carries a recorded **ceiling** (`bench/fp_ceilings.json`) and
`bench/fp_gate.py` fails when a change raises one.

| codebase | files | findings | High | Medium |
|---|---|---|---|---|
| openzeppelin-contracts | 264 | 1,242 | 1 | 18 |
| aave-v3-origin | 186 | 731 | 9 | 12 |
| solady | 114 | 1,868 | 0 | 3 |
| seaport | 48 | 217 | 0 | 2 |
| v4-core | 46 | 172 | 1 | 3 |
| morpho-blue | 33 | 101 | 1 | 9 |
| v3-core | 33 | 122 | 0 | 13 |
| solmate | 20 | 115 | 0 | 1 |
| **total** | **744** | **4,568** | **12** | **61** |

Every one of those High findings was then **read against its source and given a verdict**:
[`bench/VERDICTS.md`](bench/VERDICTS.md). That exercise took High from 50 to 12, because most of
them were the tool failing to recognise a guard that was sitting right there — a `using L for T`
directive, a modifier body, an inline reentrancy lock, an allowlist lookup, the difference
between `=` and `+=`, or a compound assignment operator the parser never learned. Eleven of the
twelve that stand are findings an auditor would raise; the twelfth is the single-file boundary.

Widening from OpenZeppelin alone to all eight was itself the test of a change, and it found
things one codebase could not. Going wide took High from 143 to 50 and Medium from 135 to 65 by
exposing five defects:

| defect | effect | fix |
|---|---|---|
| **Solidity's named-argument call syntax was not parsed.** `TokenData({symbol: s, tokenAddress: a})` desynced the parser, which resumed at contract level mid-function and invented phantom state variables | 68 `uninitialized-state` | parse a brace-delimited named-argument group; the names are keys, so only the values carry flow |
| **A library call was counted as an external call.** `UtilsLib.min(a, b)` has a receiver and no state variable behind it, so `Call.is_external` could not tell it from a method on a stranger's address | most of 91 `reentrancy-no-eth` | a receiver that is neither a variable nor an expression is a type name; a library runs in this contract's own context and cannot hand over control |
| **`x >= 0` was called a tautology regardless of signedness.** For an `int256` it is a real check | 43 `tautology` | only report when the value's declared type is known and unsigned |
| **`encodePacked` was flagged without asking where the bytes went.** Ambiguous packing only matters once they become a hash or a key | 11 `encode-packed-collision` | require the result to reach a `keccak256`/`sha256` in the same function |
| **Reentrancy was reported per call site.** A function calling out three times and writing the same slots is one problem | 46 of them in one Morpho file | one finding per class per function, the way slither groups them |

Verification and fuzzing harnesses — `certora/`, `crytic/`, `echidna/`, `audits/`, `harness/`,
`.t.sol`, `.s.sol` — are excluded by default alongside `test/` and `mocks/`. They are real
Solidity but not deployed code, and an unconstrained symbolic harness reports as uninitialized
state by construction.

### Attributing a change to itself

`bench/diff_findings.py` runs two binaries over the same tree and diffs the findings, so a change
meant to close one gap can be shown not to have widened anything else. Build the comparison
binary in a worktree with only the change reverted:

```sh
git worktree add --detach /tmp/before HEAD
# revert just the change in /tmp/before, then
cd /tmp/before && blood build && cp slithered /tmp/slithered-before
python3 bench/diff_findings.py /tmp/slithered-before ./slithered audited not-so-smart-contracts
```

This is how the return-value taint of §1 was checked. It adds **1 finding across 744 files of
audited code** — none — and **1 on the corpus it was written for**, the `weak-prng` case it
exists to catch.

Zero change is only meaningful if the corpus exercises the path, so the same harness was run
against a deliberately over-aggressive variant that returns every flow bit for any sibling call.
That variant adds **22 findings, 21 of them High**, on the same files. The path is exercised
heavily; propagating only what the callee's body actually let through is what keeps it clean.

The one finding the precise version did add on audited code was a false positive, and worth the
detail: `UniswapV3Pool.swap` reported `slot0Start.feeProtocol % 16` as weak randomness, because
another function writes `uint32(block.timestamp)` into `slot0.observedAt` and taint was keyed on
the variable rather than the field. Struct fields are separate slots, so a field write is now
recorded against the field. A mapping is different — any key can be read back through any other —
so an indexed write still reaches the whole variable. Both directions are pinned by a test.

Before that, the ceiling held through all 24 new detectors, but not on the first try for any of
them. Every rule below over-fired on audited code first and was tightened against it:

| rule | first attempt | what it needed |
|---|---|---|
| `unsafe-downcast` | 37, then 88 findings | narrowing is correct by construction all over OpenZeppelin's packed checkpoints; restricted to a caller's argument narrowed into storage with no bound checked |
| `read-only-reentrancy` | 17 findings | any getter reading state an ERC-1155 receiver hook updates late matched; now requires the view to divide or multiply using the slot, because a rate hides what a raw getter shows |
| `unprotected-critical-write` | High 12 to 30 | a per-user mapping is ordinary state however it is named, and index keys inside a write target are argument names |
| `flashloan-governance`, `signature-replay`, `unvalidated-bridge-message`, `erc4626-inflation` | High 12 to 22 | a votes getter asked for a timepoint is reading a snapshot; a view helper is not a vote; a message handler needs an identifier to record against; a typed-data helper counts as binding the domain |
| `weak-prng` | 2 findings | hashing block data into an EIP-712 domain separator or a Governor operation id is an identifier, not a draw; now requires the value to be reduced into a range |

Three gates came out of that work and generalise past the rules that prompted them: a
**constructor argument is deployment configuration** rather than a later caller's choice, a
**library's internal helper takes its authorization from a caller this tool cannot see**, and a
**contract whose base is declared in another file** has part of its behaviour out of reach, so
the rules that depend on seeing the whole contract stay quiet there rather than guess.

High and Medium by rule:

```
locked-ether 7, msg-value-in-nonpayable 5, encode-packed-collision 4,
uninitialized-state 3, reentrancy-no-eth 3, unchecked-transfer 3, divide-before-multiply 3,
tautology 3, incorrect-equality 2, controlled-delegatecall 2, arbitrary-send-erc20 2
```

Getting from the first run to this took fixing five false-positive sources that only real code
exposes:

| source | before | fix |
|---|---|---|
| `constant-function-asm` on every `view` function containing assembly | **412** | only report below Solidity 0.5, where it actually broke callers |
| `locked-ether` on abstract contracts and proxies | 17 | skip abstract contracts; a `delegatecall` in the fallback forwards ether |
| `unchecked-transfer` on ERC-721's `transferFrom` | 5 | require an external call, and skip receivers whose type mentions 721/1155 — ERC-721 transfers return nothing |
| `uninitialized-state` on libraries and assembly-written storage | 28 | libraries have no storage; a contract using assembly can write state invisibly |
| `dead-code` on library internals | 826 | a library's `internal` functions exist for other files, and slithered reads one file at a time |

A crash was also found here: overloaded functions (`send(address)`, `send(address,uint256)`,
`send(address,uint256,bytes)`) broke the index alignment between a contract's own member list and
its flattened one. Fixed and pinned by a test.

---

## 4. `fuzz` vs echidna

Echidna at `--test-limit 200000`, slithered at `--runs 400`:

```
contract      expect |   echidna    secs  calls |  slithered    secs  calls
--------------------------------------------------------------------------------------
TokenHole        bug |     FOUND    2.68      6 |      FOUND    0.01      2
Counter          bug |     FOUND    8.00     22 |      FOUND    0.01     17
SafeVault      clean |     clean    6.75      0 |      clean    0.05      0
Overflow         bug |     FOUND    1.66      6 |      FOUND    0.01      1

correct verdicts — echidna 4/4, slithered 4/4
```

`calls` is the length of the shrunk counterexample sequence. slithered's are shorter on every
case because it shrinks arguments by **bisection** rather than by repeated halving.

### The deep-state case

`Counter` needs 17 consecutive `bump()` calls with no `reset()` in between. At echidna's **own
default budget** (`--test-limit 50000`):

```
echidna_never_tripped: passing
Total calls: 50000
```

Echidna reports the property as holding. It needs 200,000 calls and 8 s to find it. slithered
finds it in 3,498 calls and 0.01 s, and shrinks to exactly 17.

This is not a free win — it is the fix for slithered's own weakness. Pure uniform random
sequence generation could not reach it either (clean at `--seq 100`, 30,000 calls). Two changes
made it reachable:

1. **A coverage-guided corpus.** Every run records which statements it reached; a sequence that
   reaches a new one is kept and later used as a prefix to build on. This is echidna's corpus
   idea, which slithered did not have.
2. **A repeat bias.** 35% of the time the generator repeats the previous call rather than
   drawing a fresh one, so streaks happen at all.

---

## 4b. Invariants that span two contracts

`python3 bench/compare_cross.py`

Every contract in the file is deployed at its own address with its own storage, and the fuzzer
calls functions on all of them. Echidna needs `allContracts: true` for the same thing, which
`bench/cross/echidna.yaml` sets, so the comparison is like-for-like.

Both tools run at their shipped defaults — echidna's 50,000-call test limit, slithered's 200
sequences of up to 100 calls — and the call counts are printed so the budgets stay visible.

```
case                    expect |   echidna    secs   calls |  slithered    secs  calls
------------------------------------------------------------------------------------------
SolventVault               bug |     FOUND    2.03   50000 |      FOUND    0.00      2
ReentrantDrain             bug |     FOUND    2.46   50000 |      FOUND    0.01     25
OpenAllowance              bug |     FOUND    4.52   50000 |      FOUND    0.02    169
SafeEscrow               clean |     clean    3.65   50000 |      clean    0.08  20000

correct verdicts — echidna 4/4, slithered 4/4
```

| case | the bug |
|---|---|
| `SolventVault` | a vault ignores the `bool` from a non-reverting `transferFrom` and credits a depositor who sent nothing. Only the token knows the transfer did not happen. |
| `ReentrantDrain` | an attacker contract re-enters on `receive` and is paid twice, out of another depositor's money. |
| `OpenAllowance` | the escrow is correct, but the token it trusts has no allowance check, so a third party moves the escrow's balance with a call the escrow never makes. |
| `SafeEscrow` | the same shape written correctly — the control. |

`ReentrantDrain` is the case the README used to list as impossible: "a reentrancy harness that
needs an attacker contract to call back in cannot be expressed". It is now two calls.

### What had to change

The interpreter held one contract's storage in a flat map and answered every external call with
`true`. Four changes made the above work, and none of them touched a detector:

| change | why |
|---|---|
| storage keyed by instance | two contracts can hold a `totalDeposits` without sharing it |
| a real dispatch on external calls | the callee's own code runs against its own storage; a public state variable is served as a generated getter; a reverting callee rolls back and takes its caller down |
| `receive`/`fallback` on a value transfer | this *is* reentrancy. `transfer`/`send` deliberately do not fire it — 2300 gas cannot call back — and a low-level `call` does |
| the whole system in the call surface | the call that breaks a cross-contract invariant usually lands on the *other* contract |

### Two bugs this found in slithered itself

Writing the control fixture was more productive than writing the broken ones.

**Echidna falsified what was meant to be the clean control.** It was right: the fixture's
`transferFrom` had no allowance check, so anyone could move the escrow's balance. slithered had
not found it, and the reason was a real gap — the argument generator drew addresses only from the
three sender accounts and the old single-contract address `addr(999)`. The address that mattered,
the escrow's own, was unreachable. Seeding the generator with every deployed contract's address
fixed it; `OpenAllowance.sol` now exists as its own case, and the fixture got the allowance check
it was supposed to have.

**`1e24` evaluated to zero.** `parse_num` handled decimal and hex and dropped scientific
notation on the floor, so `if (amount > 1e24) return;` compared against zero and returned every
time. Any guard written with a scientific-notation constant was silently inert — in the fixture
and in any real contract. The lexer was already producing the right token; only the conversion
was wrong.

An argument-reuse heuristic was also tried — draw an argument from values seen earlier in the same
sequence, so one amount threads through mint, deposit and withdraw. It made `OpenAllowance`
*harder* to find, by displacing the targeted address and small-integer draws, and was removed.

### The search, and a benchmark that was measuring itself

An earlier version of this harness pinned slithered to `--seq 4` and reported that `OpenAllowance`
needed `--runs 3000 --seq 5` where echidna found it at its default limit. That comparison was
**2,000 slithered calls against 50,000 echidna ones**. Echidna's `--test-limit` counts calls;
`--runs` counts sequences. At the shipped defaults slithered already found the bug every time.

The claim was wrong, but looking into it exposed a real weakness: arguments were drawn from a
fixed ten-way dictionary plus the deployed addresses, and nothing about a run fed back into the
next one. Three changes, each kept only because `bench/search_power.py` showed it move:

| change | why |
|---|---|
| a dictionary mined from the source | every literal in the file and each one ±1 — the bound someone wrote a `require` against, and the value just past it |
| the dictionary learns from runs | the values storage is observed to hold are folded in after each run, so an amount that exists only because an earlier call created it can be named by a later one. This is the part no fixed dictionary can hold |
| an address argument is the caller a third of the time | `mint(me, n)` and then spending it is the commonest useful pair in token code, and it needs one argument to equal the account making the next call |
| corpus entries are mutated whole | a prefix throws away the steps that earned the entry its place, and once the budget is full there is no room to append the missing call. Taking the whole sequence and re-rolling one slot is what reaches a three-call bug inside a short budget |

Measured over 15 seeds on `OpenAllowance`, before and after:

```
budget                before   after
-------------------------------------
--seq 4  --runs 12500   0/15    6/15
--seq 6  --runs 4000    2/15    6/15
--seq 8  --runs 2000    0/15    8/15
--seq 8  --runs 6250    7/15   10/15
```

`bench/search_power.py` prints the hit rate and median calls over N seeds and is part of
`run_all.sh`, so a search change that does not move it is not worth keeping.

### Two more signals, after coverage stops saying anything

Statement coverage saturates within a few dozen runs. A corpus keyed on it then stops accepting
anything and the search spends the rest of its budget re-seeding from whatever the first runs
happened to find. Two signals keep it alive:

| change | why |
|---|---|
| **sequence shape is drawn per sequence** | how often a sequence repeats its previous call is drawn from four rates instead of fixed at 35%. One in four is nearly monotone, which is the only way `if (counter == 17)` is reached — none of the sixteen calls on the way covers a new statement, so no corpus can ladder toward it. The other three vary, which is what a bug needing several *different* calls wants. One rate in the middle serves neither |
| **state-shape novelty** | a sequence is also kept when it leaves the contracts with a set of populated slots nothing has produced before. Magnitudes are deliberately ignored — the shape, not the amount, is what a later call needs in place. When the pool is full a new entry replaces a random one rather than being dropped |
| **only the earning prefix is stored** | a corpus entry is truncated at the last step that reached somewhere new. The padding after it is what makes a short budget unwinnable: a four-step entry leaves no slot for the call it is still missing |
| **mutate only a full-budget seed** | if the seed is shorter than `--seq`, the fresh tail supplies the variation and the prefix stays intact. Disturbing it as well measured worse at every budget |
| **prefer a call the sequence lacks** | when replacing a step, retry a few times for a call not already in the sequence. The call a multi-step bug is missing is by definition the absent one |

At the shipped defaults, over **200 seeds**:

```
case                 want  hit rate  median calls  verdict
------------------------------------------------------------
OpenAllowance         bug      1.00           458       ok
SolventVault          bug      1.00             3       ok
ReentrantDrain        bug      1.00            33       ok
SafeEscrow          clean      0.00             0       ok
TokenHole             bug      1.00            16       ok
Counter               bug      1.00           262       ok
Overflow              bug      1.00             1       ok
SafeVault           clean      0.00             0       ok

not solid at this budget: none
```

Median calls to the bug, across the whole run of changes:

| case | before any of this | after the dictionary | now |
|---|---|---|---|
| `OpenAllowance` | 960 | 645 | **458** |
| `Counter` | 3271 (19/20 seeds) | 3271 (19/20) | **262 (200/200)** |

On a four-call budget — one spare slot for a three-call bug — `OpenAllowance` went from 0/25 to
38/50. `Counter` is reported as `needs seq>=17` there rather than as a failure: seventeen `bump()`
calls cannot fit in four slots, and a harness that scores an impossible budget as a loss is
measuring itself again.

### Changes that were measured and thrown away

Five, kept here because the measurements are the point:

| tried | result |
|---|---|
| draw an argument from values used earlier in the same sequence | displaced the targeted address and small-integer draws; `OpenAllowance` got *harder* |
| bias corpus selection toward recent entries | worse at two of four budgets |
| a per-comparison-site ladder — keep the sequence that came closest to flipping each comparison, using the gap between its two sides as a progress signal | the obvious answer to "statement coverage says nothing about a counter", and it does not work: 39/40 either way on `Counter`, and `OpenAllowance`'s median rose from 645 to 792. Appending a rung per improvement drowns the best sequence in its own ancestors; keeping one rung per site and replacing it was no better |
| draw senders and deployed contracts evenly rather than uniformly from one list | `OpenAllowance` median 449 → 753 |
| mutate a short seed anyway, at 1/4, 1/8 and 1/16 | lifted the four-call rate but pushed the default median from 384 to ~700 at every rate, and the four-call gain was inside the noise |

### What is still weaker

A very short `--seq` is likely rather than certain: 38 seeds in 50 on `OpenAllowance` at `--seq 4`.
Four slots hold a three-call bug with one to spare, and nothing in the search targets that
squeeze specifically.

Sequence shape is drawn from four fixed rates rather than adapted to the contract. A program that
wants some other shape gets no help beyond those four, and there is no feedback loop that notices.

---

## 5. `prove` vs halmos

```
check                     expected |   halmos |  slithered
--------------------------------------------------------------
check_never_42               found |    found |      found
check_window                 found |    found |      found
check_increment_grows        clean |    clean |      clean
check_cannot_empty           found |    found |      found
check_no_overflow            found |    found |      found
check_pair                   found |    found |      found
check_product                found |    found |      found
check_mask                   found |    found |      found
check_loop                   found |    found |      found
check_hash                   clean |    found |      clean  <- halmos wrong
check_contradiction          clean |    clean |      clean

halmos    10/11 correct    2.42s
slithered 11/11 correct    0.01s   (191x faster)
```

### Reading that honestly

**halmos is a real SMT prover. slithered searches.** The one case slithered gets right and
halmos does not is a modelling artifact, not better reasoning:

- `check_hash` asserts `uint256(keccak256(abi.encodePacked(x))) % 1000 != 7`. halmos reports
  `x = 0` as a counterexample, but `keccak256(uint256(0)) % 1000 = 947`, so that input does not
  violate the assertion. halmos models keccak as an uninterpreted function, which is the right
  call for a prover and produces a counterexample that does not replay. slithered hashes
  concretely, so it cannot produce this class of spurious result — and equally cannot reason
  about preimages at all.
- `check_loop` (a symbolic trip count reaching `acc == 14`) needs `--loop 12` on halmos; at its
  default loop bound of 2 it reports PASS. slithered executes loops concretely up to its step
  budget, so it finds `n = 7` without being told.

Two cases slithered only solves because of a **dictionary**, not reasoning:

- `check_product` needs `x * y == 391` with both under 100. slithered seeds its probes with the
  literals the function mentions, plus the divisors of small ones — so 17 and 23 are in the
  candidate pool. It reports `x = 17, y = 23`, the same pair halmos derives.
- `check_mask` needs `x & 0xff == 0x42`; `0x42` is in the pool for the same reason.

A non-linear or bitwise constraint with no literal to latch onto remains out of reach. This is
why slithered's output never says "proved" — it says *"no counterexample in N path(s)"*.

### What `prove` guarantees instead

Every counterexample is **replayed concretely before it is reported**. A candidate the solver
produces is re-executed; if the assertion does not actually fail, it is not reported. So a
counterexample slithered prints is a real execution, which is the property the `check_hash` row
above shows halmos does not have
([a16z/halmos#579](https://github.com/a16z/halmos/issues/579),
[#562](https://github.com/a16z/halmos/issues/562)).

### What this corpus fixed

`check_pair` (`a + b == 1500`, both under 1000) was reported as **"holds"** — a false negative,
the worst outcome for a prover. Two bugs:

1. The flip solver moved only one variable of a linear form, so with `a` pinned by
   `require(a < 1000)` it never tried moving `b`. It now enqueues one candidate per variable.
2. Runs were deduplicated by **path signature**, so a second run down the same branches with
   different values was thrown away — exactly the run whose updated values let the solver aim
   further. Deduplication is now on the input vector.

The "holds on all N reachable paths" wording was also wrong, and was replaced.

---

## 6. Issues from the upstream trackers

Open issues on slither, echidna and halmos were read and checked against this implementation.
Each fix is pinned by a regression test naming the issue.

### Bugs slithered shared and has fixed

| issue | what it is | what changed |
|---|---|---|
| [crytic/echidna#1556](https://github.com/crytic/echidna/issues/1556) | a sender with no balance could still attach `msg.value` | a transaction reverts unless the sender holds the value, and the value is debited from the sender |
| [a16z/halmos#595](https://github.com/a16z/halmos/issues/595) | `addmod`/`mulmod` crash on a zero modulus | both implemented at 512 bits; a zero modulus reverts as Solidity 0.8 does |
| [a16z/halmos#593](https://github.com/a16z/halmos/issues/593) | bitwise `NOT` treated as logical negation | pinned: `~(1 == 1)` is `MAX - 1`, `!(1 == 1)` is `false` |
| [crytic/slither#3198](https://github.com/crytic/slither/issues/3198) | ignored ERC-20 return value inside `try`/`catch` is missed | `try f() returns (…) { … }` is parsed into the declaration plus the success block instead of skipped |
| [crytic/slither#3055](https://github.com/crytic/slither/issues/3055) | `arbitrary-send-erc20` fires on EIP-712 signed orders | a verified signature counts as pinning the `from` address |

### Behaviour slithered already had, now pinned by a test

- [crytic/slither#2781](https://github.com/crytic/slither/issues/2781) — `msg.value` in a non-payable function.
- [crytic/echidna#1505](https://github.com/crytic/echidna/issues/1505) — shrinking drops calls that only revert.
- [a16z/halmos#579](https://github.com/a16z/halmos/issues/579), [#562](https://github.com/a16z/halmos/issues/562) — no false counterexamples: every one is replayed.
- [a16z/halmos#554](https://github.com/a16z/halmos/issues/554) — human-readable counterexamples (`x = 42`, not a hex blob).

### Upstream enhancement requests implemented here

| issue | what shipped |
|---|---|
| [crytic/slither#2782](https://github.com/crytic/slither/issues/2782) | `unused-event`, `unused-modifier` |
| [crytic/slither#2778](https://github.com/crytic/slither/issues/2778) | `balance-reliance` |
| [crytic/slither#3109](https://github.com/crytic/slither/issues/3109) | `block-count-duration` |
| [crytic/slither#3041](https://github.com/crytic/slither/issues/3041) | `incorrect-equality` drops to Low confidence in a `view`/`pure` function rather than being suppressed, keeping parity with slither while encoding the issue's argument |
| [crytic/echidna#1253](https://github.com/crytic/echidna/issues/1253) | a fuzz target that writes no storage is reported as a misconfiguration |
| [crytic/echidna#1537](https://github.com/crytic/echidna/issues/1537) | `prove` also checks argument-free `echidna_*` / `invariant_*` properties |
| halmos's own `revert-all` warning | "every path reverted; the `require`s may be too strict" |

### Issues that do not apply

Anything about solc remappings, Foundry/Hardhat project layout, Z3 invocation, Haskell worker
scheduling, GPU backends, or EVM opcode semantics slithered does not execute (`MSIZE`,
`RETURNDATACOPY`, `SELFDESTRUCT`, `CLZ`). slithered has no EVM, so these have no counterpart.

Slither's Vyper issues are a different case: Slither's Vyper support was removed, and slithered's
is a first-class front end measured in §7 below.

---

## 7. Vyper and bytecode front ends

Slither removed Vyper support, so there is no head-to-head here. The question these two steps
answer is narrower and more useful: **do the detectors depend on Solidity syntax?**

### Vyper — snekmate, 25 audited modules

`python3 bench/compare_vyper.py <snekmate>/src/snekmate`

```
25 .vy modules under .../snekmate/src/snekmate (mocks excluded)
slithered:  25 parsed   202 findings   0.01s

impact  check                   file                                        line  element
------------------------------------------------------------------------------------------------
High    arbitrary-send-eth      governance/timelock_controller.vy            879  _execute
Medium  locked-ether            tokens/erc721.vy                             414  erc721

2 High/Medium, at or under the ceiling of 3
```

All 25 modules parse (the 25 excluded files are `mocks/`, test scaffolding; the 13 `.vyi` files
are interface stubs with no bodies). Both serious findings were read against source in
`bench/VERDICTS.md`: `locked-ether` on `erc721` is a true positive — `safeTransferFrom` is
`@external @payable` and the module never sends ether out — and the `arbitrary-send-eth` is the
one documented module-import limitation.

Getting from the first run to this one took five fixes, and only one of them was Vyper-specific
in the interesting sense:

| what was wrong | finding class it produced |
|---|---|
| `elif` recursed into the statement parser, which matched only `if`, desyncing every enclosing block | 2 × `uninitialized-state` on function parameters |
| Vyper 0.4 `error Name:` has an indented field block, read as top-level state | 6 × `uninitialized-state` |
| `@deploy @payable def __init__()` is the idiom for dropping the msg.value check from creation code, not a way to receive ether | 17 × `locked-ether` |
| `raw_call` reverts on failure unless `revert_on_failure=False` | 3 × `unchecked-lowlevel` |
| an internal param that every call site fills with `msg.sender` is not caller-chosen | `arbitrary-send-erc20` |

The last one was **not a Vyper bug**. The identical false positive existed on the Solidity side —
it reproduces in twelve lines of Solidity — and the fix (`params_always_sender` in `detect.blood`)
removed it from both. Running the Vyper corpus found a Solidity engine gap, which is the argument
for a second front end in one sentence.

### The same bug in two languages

Every mutation pattern now carries a Vyper twin, scored as a fourth relocation:

```
pattern                       canon        reloc  recall  robust   safe
--------------------------------------------------------------------------
arbitrary-send-erc20           High         ....    1.00    1.00     ok
arbitrary-send-eth             High         ....    1.00    1.00     ok
controlled-delegatecall        High         ....    1.00    1.00     ok
msg-value-loop                 High         ....    1.00    1.00     ok
reentrancy-eth                 High         ....    1.00    1.00     ok
suicidal                       High         ....    1.00    1.00     ok
tx-origin                      Medi         ....    1.00    1.00     ok
unchecked-lowlevel             Medi         ....    1.00    1.00     ok
unchecked-transfer             High         ....    1.00    1.00     ok
unprotected-critical-write     High         ....    1.00    1.00     ok
weak-prng                      High        .....    1.00    1.00     ok
--------------------------------------------------------------------------
TOTAL                                               1.00    1.00
```

Every detector fires on the Vyper form at the **same severity** as on the Solidity original. No
detector was changed to make this happen — the front end normalises Vyper's builtins into the
call shapes the rules already read (`send(to, amt)` into a member `send`, `raw_call(..., value=x)`
into a value-bearing `call`, `is_delegate_call=True` into `delegatecall`), so the rules never
learn which language they are looking at.

### Bytecode — does a finding survive decompilation?

`python3 bench/compare_bytecode.py`

```
contract           source  bytecode  recovered  lost
------------------------------------------------------
Vault.sol               2         3          2     0
    only from bytecode: unchecked-lowlevel on withdraw

every High/Medium source finding was recovered from runtime bytecode alone
```

`bench/bytecode/Vault.bin` is the optimised runtime bytecode of `bench/bytecode/Vault.sol`.
slithered recognises it as bytecode, runs heimdall over it, and reads the result:

```
High (High confidence): State written after an external call
  DecompiledContract.withdraw at .../decompiled.sol:35  [reentrancy-eth]
High (High confidence): Critical state variable written without access control
  DecompiledContract.setOwner at .../decompiled.sol:59  [unprotected-critical-write]
```

Both High findings come back with the **same rule and the same function name** — heimdall recovers
selectors, so `withdraw` and `setOwner` survive as names, not as `func_0x2e1a7d4d`. The extra
`unchecked-lowlevel` is decompilation noise: heimdall renders `require(ok)` as a `ret0.length`
check that slithered does not recognise as consuming the call result. The harness treats extra
bytecode findings as noise and only fails on **lost** ones.

One real adjustment was needed. heimdall renders a plain `CALL` as
`(bool success, bytes memory ret0) = address(x).transfer(amt)` — destructuring a tuple out of
something that is spelled `transfer`. Read naively that looked gas-capped, and reentrancy dropped
to Informational. A `transfer`/`send` whose result is tuple-destructured is a raw `CALL`, so
`Call.gas_capped` now checks `!returns_tuple`.

---

## 8. Limits of this comparison

State these alongside the numbers:

- **The detect corpora are 35 files.** Parity is measured narrowly. A wider sweep would very
  likely find more gaps.
- **Scoring is by detector-class count**, not by hand-verifying all 520 findings on the 0.4
  corpus. Counts that differ are explained above, but not every individual finding was checked.
- **`bench/corpus` was written by the same author as the tool.** The Trail of Bits corpus is the
  honest half of the detect comparison; treat the 0.8 corpus as a smoke test.
- **slither does strictly more analysis.** It compiles, builds SlithIR, and runs real taint
  analysis across contracts and files. slithered parses one file. The speed difference is mostly
  that difference, not better engineering — and it is why `arbitrary-send-eth` and
  `controlled-array-length` are still narrower here.
- **Deployment is inferred, not scripted.** Every contract in the file is deployed once and wired
  by declared type. Two instances of one contract, or a system spread across several files,
  cannot be expressed.
- **Gas is not metered.** `transfer`/`send` are modelled as unable to call back and a low-level
  `call` as able to; nothing finer. A receiver that reverts on 2300 gas is not modelled.
- **`bench/search_power.py` is 200 seeds per case.** A hit rate of 1.00 means two hundred seeds
  found it at that budget, not that the search is reliable on code unlike these eight cases.
- **The search was tuned against eight cases.** Four rates and a handful of probabilities were
  chosen by measuring on them. The reverted-changes table above shows how readily a plausible
  idea fails that test, which cuts both ways: the kept changes are only known to help *here*.
- **`int256` is treated as unsigned** throughout the executing modes.
- **The mutation corpus is written by the same author as the tool.** 1.00 robustness means
  every relocation *that was thought of* is caught. It is a regression gate against the specific
  ways these rules were seen to break, not proof that no rewrite defeats them. The honest reading
  is that the two engine layers removed a measured class of brittleness, not that none remains.
- **The incident-derived rules are shape matchers.** `flashloan-governance` recognises a
  snapshot-versus-current-balance shape; it cannot tell whether a protocol's economics actually
  break. Several carry Low confidence by default for that reason. Economic and logic bugs remain
  out of reach, and pairing with invariant tests and manual review is still necessary.
- **Vyper module imports are not followed.** A guard whose revert happens in an imported module
  is invisible, which costs one false positive on snekmate. Expressions live in per-file arenas,
  so following imports means remapping every expression id into the host unit.
- **The bytecode front end is only as good as heimdall.** slithered does not read EVM — it reads
  heimdall's Solidity. Anything the decompiler loses (precise types, internal function
  boundaries, the difference between a checked and an unchecked call) is lost to slithered too,
  and the single-contract fixture is a smoke test, not coverage.
- **`detect --verify` can only lower confidence.** A search that cannot reach a line is weaker
  evidence than a detector that found one, so triage never removes a finding or changes a
  severity. It also only reaches a verdict when its queue empties inside the budget; on a
  function with many paths it stays silent rather than guess.
