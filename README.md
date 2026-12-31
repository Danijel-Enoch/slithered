# slithered

A smart-contract audit tool in [Blood](https://github.com/anomalyco/blood). One binary, three analyses
over **Solidity, Vyper and deployed bytecode**:

| Command | Does what | Comparable to |
|---|---|---|
| `slithered detect` | 67 static detectors, severity-ranked | Slither |
| `slithered fuzz` | property fuzzing over a whole multi-contract system, with shrinking | Echidna |
| `slithered prove` | bounded symbolic checking with counterexamples | Halmos |

All three run on one parser and one interpreter, so a rule, a fuzz run and a proof all see the same
program.

### Three front ends, one set of rules

| Input | How it is read |
|---|---|
| `.sol` | parsed directly |
| `.vy`, `.vyi` | parsed directly — the indentation is turned into blocks and Vyper's builtins into the call shapes the rules read, so no detector is Vyper-specific |
| `0x…` runtime bytecode, a `.bin` file, or a deployed address | decompiled with [heimdall](https://github.com/Jon-Becker/heimdall-rs), then parsed as Solidity |

The rules do not know which front end they are looking at. `bench/mutations.py` proves it: every
one of the 11 bug patterns is also written in Vyper, and every detector fires on the Vyper twin at
the same severity as the Solidity original. `bench/compare_bytecode.py` proves the other half —
both High findings on the fixture contract are recovered from its runtime bytecode alone.

```sh
./slithered detect contracts/            # a tree of .sol and .vy
./slithered detect Vault.bin             # runtime bytecode
./slithered detect 0xA0b8…eB48 --rpc-url $RPC   # a deployed contract
```

Bytecode input needs `heimdall` on PATH (`--keep-decompiled <dir>` to keep what it produced).
Findings from bytecode carry a note saying the source was decompiled.

## Build

```sh
curl -fsSL https://blood-lang.org/install.sh | sh
export PATH="$HOME/.blood/bin:$PATH"

blood test      # 114 tests
blood lint      # 0 findings
blood build     # -> ./slithered
```

Every command takes files **or directories** — a directory is searched recursively for `.sol`
files, skipping `node_modules`, `lib/forge-std`, `/test/` and `/mocks/` by default
(`--exclude-path` changes that). `--quiet` prints only the files that have something to say.

```sh
./slithered detect contracts/            # a whole tree
./slithered all contracts/ --min medium  # all three analyses, medium and up
```

## detect — static analysis

```sh
./slithered detect examples/VulnerableBank.sol
```

```
High (Medium confidence): State written after an external call
  bank.withdraw at examples/VulnerableBank.sol:24  [reentrancy-eth]
  `withdraw` calls `msg.sender.call` at line 23 and only then writes `balances[msg.sender]`;
  the callee can re-enter before the write lands.

High (High confidence): Anyone can destroy the contract
  bank.Kill at examples/VulnerableBank.sol:32  [suicidal]
  `Kill` is callable by anyone and reaches `selfdestruct`.
...
25 finding(s): 6 high, 2 medium, 3 low, 5 informational, 9 optimization
```

Options: `--json`, `--min <severity>`, `--exclude <rules>`, `--fail-on <severity>`.
`./slithered detectors` prints every rule.

### Rules

67 detectors. The names match Slither's wherever the rule means the same thing, so output is
comparable.

**High** — `reentrancy-eth`, `read-only-reentrancy`, `reentrancy-cross-function`, `suicidal`,
`arbitrary-send-eth`, `arbitrary-send-erc20`, `controlled-delegatecall`, `unchecked-transfer`,
`uninitialized-state`, `uninitialized-storage`, `controlled-array-length`,
`encode-packed-collision`, `weak-prng`, `msg-value-loop`, `shadowing-state`,
`unprotected-critical-write`, `unprotected-initializer`, `unchecked-oracle-staleness`,
`spot-price-oracle`, `missing-slippage-guard`, `fee-on-transfer-accounting`,
`ecrecover-zero-address`, `erc4626-inflation`, `signature-replay`, `duplicate-signers`,
`unvalidated-bridge-message`, `flashloan-governance`

**Medium** — `reentrancy-no-eth`, `unchecked-lowlevel`, `unchecked-send`,
`divide-before-multiply`, `incorrect-equality`, `tx-origin`, `locked-ether`, `tautology`,
`constant-function-asm`, `msg-value-in-nonpayable`, `balance-reliance`, `unsafe-downcast`,
`unbounded-array-growth`

**Low** — `reentrancy-benign`, `reentrancy-events`, `missing-zero-check`, `timestamp`,
`calls-loop`, `shadowing-local`, `shadowing-builtin`, `events-access`, `events-maths`,
`incorrect-modifier`, `unchecked-arithmetic`, `two-step-ownership`, `transfer-gas-stipend`

**Informational / optimization** — `reentrancy-unlimited-gas`, `costly-loop`, `boolean-equal`,
`low-level-calls`, `assembly`, `deprecated-standards`, `dead-code`, `unused-state`,
`unused-event`, `unused-modifier`, `unindexed-event-address`, `block-count-duration`,
`solc-version`, `naming-convention`, `constable-states`, `immutable-states`, `external-function`

Reentrancy is split the way Slither splits it: a write the function already read before the call
is `reentrancy-eth` (ether sent) or `reentrancy-no-eth`; a write it did not read first is
`reentrancy-benign`; through `transfer`/`send`, whose 2300 gas stipend limits what re-entry can
do, it is `reentrancy-unlimited-gas`. Rules that need to know whether a function is guarded count
`only*`/`auth*`/`*owner*` modifiers and a `require(msg.sender == …)` in the body, and inherited
members are resolved for contracts whose bases live in the same file.

## fuzz — property fuzzing

Properties are functions named `echidna_*` or `invariant_*` that take no arguments and return
`bool`, exactly as in Echidna. Failing `assert`s and Solidity 0.8 arithmetic panics are reported
too (Echidna's assertion mode); `--no-assertions` turns that off.

```sh
./slithered fuzz examples/TokenFuzz.sol
```

```
fuzzing Token
  echidna_balance_under_1000: FAILED

property failed: echidna_balance_under_1000
  echidna_balance_under_1000 returned false
  call sequence (shrunk from 5 calls):
    Token.airdrop() from 1
    Token.backdoor(1) from 1
```

Arguments come from a dictionary rather than from uniform 256-bit noise, because a random word
almost never satisfies a `require`. It holds every literal written in the source and each one
±1 (the bound someone meant, and the value just past it), every deployed contract's address, the
sender accounts, and — as runs go by — the values the contracts have actually been seen to hold,
so an amount that only exists because an earlier call created it can be named by a later one. An
address argument is the calling account a third of the time, which is what makes `mint(me, n)`
followed by spending it a reachable pair.

How often a sequence repeats its previous call is drawn per sequence rather than fixed. One
sequence in four is nearly monotone, which is the only way a guard like `if (counter == 17)` is
ever reached — nothing on the way to it covers a new statement, so no amount of corpus guidance
helps. The other three vary their calls, which is what a bug needing several *different* calls
wants. A single rate in the middle serves neither.

Each run deploys the contract fresh, sends a random sequence of transactions from three addresses,
and checks every property after each one. A failing sequence is then shrunk — steps are dropped and
arguments driven toward zero — until the shortest sequence that still breaks the property is left.
Reverted transactions roll storage and balances back, as a real transaction would.

A sequence is kept when it reaches a statement nothing else has reached, **or** when it leaves
the contracts with a set of populated storage slots no run has produced before. The second signal
is what keeps the corpus learning: statement coverage saturates within a few dozen runs, and a
pool keyed on it alone then freezes around whatever the first runs happened to find. When the
pool is full a new entry replaces a random one rather than being dropped, for the same reason.

Only the prefix that earned a sequence its place is stored — the padding after it is what makes a
short budget unwinnable, because a four-step entry leaves no slot for the call it is still
missing. Later runs take an entry and fill the remaining slots fresh; an entry that already fills
the budget instead has a step or two changed, preferring a call the sequence does not yet make.

### Invariants across contracts

Every contract in the file is deployed, each at its own address and with its own storage, and the
fuzzer calls functions on **all** of them — the equivalent of Echidna's `allContracts: true`. A
property can therefore read state from more than one contract, and the call that breaks it can
land on a contract other than the one holding the property:

```solidity
contract Harness {
    Token public token;
    Vault public vault;
    constructor() { token = new Token(); vault = new Vault(token); }

    function echidna_vault_is_solvent() public view returns (bool) {
        return token.balanceOf(address(vault)) >= vault.totalDeposits();
    }
}
```

```
property failed: echidna_vault_is_solvent
  call sequence (shrunk from 2 calls):
    Vault.deposit(1) from 3
```

The wiring is inferred: a state variable or constructor parameter whose declared type is another
contract in the file resolves to that contract's instance, so a harness works whether or not it
spells out the deployments. External calls run the callee's real code against its own storage, a
reverting callee rolls back and takes its caller with it, and a plain `call{value: x}` runs the
receiver's `receive`/`fallback` — which is what lets an attacker contract re-enter:

```
property failed: echidna_victim_is_still_payable
  call sequence (shrunk from 3 calls):
    Harness.victimDeposits() from 3 with value 1
    Attacker.attack() from 2 with value 1
```

`bench/cross/` holds these cases and `python3 bench/compare_cross.py` runs them against echidna.

Options: `--runs`, `--seq`, `--seed` (runs are fully reproducible), `--no-shrink`, `--contract`,
`--json`.

## prove — bounded symbolic checking

Functions named `check_*` or `prove_*` are checked with symbolic arguments, following Halmos'
convention. `require` is an assumption; a failing `assert` or an arithmetic panic is a
counterexample.

```sh
./slithered prove examples/Checks.sol
```

```
checking Checks
  check_never_42: COUNTEREXAMPLE
    assertion failed
    x = 42
    explored 2 path(s)
  check_window: COUNTEREXAMPLE
    assertion failed
    x = 150
    explored 3 path(s)
  check_increment_grows: holds on all 2 reachable path(s)
  check_cannot_empty: COUNTEREXAMPLE
    assertion failed
    amount = 10
    explored 2 path(s)
```

`check_window` is the point of the mode: `x = 150` sits behind `require(x > 100)` and
`require(x < 200)`, and no amount of random fuzzing finds it.

The engine is **concolic**, not SMT-backed. Every value carries a linear form over the symbolic
inputs. Each comparison the run crosses is recorded; to reach the other side of a branch the solver
computes the input that puts the comparison on its boundary, and the candidate is then **replayed
concretely**. So every counterexample it prints is a real execution, verified — never a solver
artifact. Paths whose conditions are not linear (`x * y`, hashes, division by a variable) are
covered by random probes instead.

Options: `--max-paths` (default 256), `--probes`, `--seed`, `--contract`, `--json`.

## Exit codes

`0` clean · `1` findings or counterexamples · `2` bad usage or unreadable input. `detect` fails the
build at Low and above by default; change it with `--fail-on`.

## Measured against slither, echidna and halmos

Full numbers, corpora, method and caveats: **[BENCHMARKS.md](BENCHMARKS.md)**. Every High
finding on audited code was read against its source and given a verdict:
**[bench/VERDICTS.md](bench/VERDICTS.md)**. Findings on a real audit target were turned into
runnable `check_*` proofs: **[bench/poc/](bench/poc/README.md)**. Reproduce with
`./bench/run_all.sh`.

| benchmark | their tool | slithered |
|---|---|---|
| **mutation robustness** — same bug in four positions | — | **1.00** (was 0.59) |
| **detect** vs slither — 10 contracts, Solidity 0.8 | 50 findings, 4.0 s | 66 findings, 0.005 s |
| **detect** vs slither — [`not-so-smart-contracts`](https://github.com/crytic/not-so-smart-contracts), 25 files, Solidity 0.4 | 385 findings, 21.2 s, 4 files failed to compile | 600 findings, 0.14 s, 0 failed |
| **fuzz** vs echidna — 4 property contracts | 3/4 correct, 17.8 s | 4/4 correct, 0.08 s |
| **prove** vs halmos — 11 symbolic checks | 10/11 correct, 2.6 s | 11/11 correct, 0.01 s |
| false positives on 8 audited codebases, 744 files | — | 12 High, 61 Medium |

On both detect corpora there is **no detector class slither reports that slithered misses**.

Read [BENCHMARKS.md](BENCHMARKS.md) before quoting any of that. The short version: slither
compiles and runs real cross-file taint analysis where slithered parses one file, so most of the
speed gap is that difference rather than better engineering, and slithered is still narrower on
`arbitrary-send-eth` and `controlled-array-length`. halmos is a genuine SMT prover; the one case
slithered gets right and halmos does not is a hash-modelling artifact. Where slithered does win
on merit — finding a deep-state bug echidna reports as passing at its default budget — it is
because the comparison forced a coverage-guided corpus and bisection shrinking into the tool.

## How it is put together

| File | Job |
|---|---|
| `lex.blood` | Solidity tokenizer |
| `ast.blood` | node types; expressions and statements live in per-file arenas |
| `parse.blood` | contracts, state, functions, modifiers, statements, full expression precedence |
| `vyper.blood` | Vyper front end: indentation to blocks, decorators to visibility and mutability, builtins to the call shapes the rules read |
| `bytecode.blood` | recognises bytecode and addresses, shells out to heimdall, hands back Solidity |
| `flow.blood` | per-function facts: calls, writes, reads, loops, guards, in walk order |
| `detect.blood` | the 67 rules |
| `interp.blood` | 256-bit interpreter: storage, balances, modifiers, 0.8 overflow panics, rollback |
| `fuzz.blood` | sequence generation, property checking, shrinking |
| `prove.blood` | path exploration, branch flipping, counterexample models |
| `report.blood` | console and JSON output |
| `main.blood` | CLI |

`detect` needs only a parse, so it works on any file any front end can read. `fuzz` and `prove` execute the
contract, so they need the subset below.

## What it does not do

Worth knowing before you trust a green result:

- **One file at a time.** `import` is skipped. Bases *are* resolved when the parent is declared in
  the same file, so inherited state, modifiers and functions are visible; a parent in another file
  is not. This is the main reason `dead-code` and `uninitialized-state` are suppressed for
  libraries and abstract contracts — "nothing here uses it" proves nothing about other files.
- **A Solidity subset executes.** State variables, mappings, modifiers, `require`/`assert`,
  control flow, arithmetic and low-level calls run. Structs, enums, dynamic arrays, `assembly`,
  `try`/`catch` and `using … for` are parsed and skipped — a skipped statement is reported as "not
  modelled" rather than silently treated as a no-op.
- **No Vyper module imports.** Vyper 0.4's `from .. import access_control` is recorded but not
  followed, so a guard whose revert happens in another module is invisible. On snekmate this
  costs exactly one false positive, recorded in `bench/VERDICTS.md`. Following imports means
  merging two expression arenas, which is the next real piece of work on the Vyper side.
- **No EVM and no gas.** Bytecode input is decompiled to Solidity and then read as source — what
  heimdall could not recover, slithered cannot see. A call to an address outside the unit still
  returns success without running anything, because there is nothing to run.
- **Gas is not metered.** `transfer`/`send` are treated as unable to call back (the 2300-gas
  stipend) and a low-level `call` as able to; nothing finer than that is modelled.
- **`int256` is modelled as unsigned.** Signed comparisons and signed overflow are wrong.
- **`prove` searches, it does not prove.** Its output says so: "no counterexample in N path(s)".
  The search is exact for linear integer comparisons, uses the function's own constants as a
  dictionary for non-linear and bitwise ones, and falls back to random probing beyond that. A
  constraint with nothing to latch onto is simply not covered. For an actual proof, use Halmos.
- **Deployment is inferred, not scripted.** Every contract in the file is deployed once, and
  anything typed as one of them — a state variable or a constructor parameter — is wired to that
  instance. There is no way to deploy two of the same contract, or to deploy contracts from
  separate files together.
- **A very short `--seq` is still only likely, not certain.** Every fuzz case is found by all 200
  seeds at the shipped defaults. Squeezed to `--seq 4` — one spare slot for a bug that needs
  three particular calls — `bench/cross/OpenAllowance.sol` is found by 38 seeds in 50. Measure any
  budget with `python3 bench/search_power.py <runs> <seq> <seeds>`.
- **Sequence shape is drawn, not steered.** How often a sequence repeats its previous call is
  picked per sequence from four fixed rates. It is not adapted to the contract, so a program
  wanting some other shape gets no help beyond the four.

## License

MIT.
