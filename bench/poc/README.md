# Proof-of-concept checks

Minimal reproductions of findings, written as `check_*` functions so `slithered prove` either
produces a concrete counterexample or reports that the attack is unreachable. Every
counterexample is replayed before it is printed, so a reported one is a real execution.

```sh
for f in bench/poc/*.sol; do ./slithered prove "$f"; done
```

The target is [`audit-comp-polyester`](https://github.com/) — an audit-competition codebase that
records its own ground truth in `audit-notes/11-findings.md`, which is what makes it useful here:
the verdicts below can be checked against a human auditor's.

A PoC is a **minimal reproduction**, not the original contract. `prove` executes a Solidity
subset in a single file, so each one distils the exact path from the real code — the deposit
address is a `uint256` rather than `bytes`, for instance, because the bug is about which map is
consulted, not about address encoding. Where that abstraction could hide something, it is called
out below.

---

## 1. `H9DepositAddressHijack.sol` — confirmed High, found by `prove`, missed by `detect`

The one exploitable finding the human auditor confirmed (`H9`). `ZipperFactoryKey` keeps
deposit-address links in two tiers — per chain and per address family. The resolver reads the
family tier first and falls back to the chain tier, but `_createAddressFamilyDepositAddress`
only checks the tier it writes to. Once a chain joins a family after chain-level links exist,
the same address can be registered a second time to a different account, and the family entry
wins.

```
check_depositAddressCannotBeHijacked: COUNTEREXAMPLE
  chainId = 1, familyId = 1, depositAddress = 0, alice = 2, mallory = 1
  explored 6 path(s)
check_familyFirstIsSafe: every path reverted
```

The second check is the control: when the family exists *first*, Alice's registration lands in
the family tier and Mallory's second attempt reverts on the family-tier check. Every path
reverting is the right answer — the attack is unreachable in that ordering, which is why the bug
needs the migration.

**`slithered detect` does not find this, and neither does Slither** — the repo's own
`audit-notes/08-tool-run.md` records a Slither run on this exact tree with 142 results and the
note "No exploitable finding confirmed yet". It is a cross-tier invariant violation: there is no
pattern to match, only an invariant to state. Stating it took eight lines, and `prove` then found
the input in milliseconds. That is the division of labour between the two modes.

## 2. `FeePayoutDoubleCredit.sol` — real, and a sharper bug than the one reported

`slithered detect` reported `reentrancy-cross-function` on `ZipperFactoryFee.settleWithdrawFee`:
it writes `failedPayoutBalances` after calling out, and `sweepFailedWithdrawFee` decides from the
same slot. Reading the two functions, the ordering is not the problem — **neither clears the
fee's `LOCKED` status on the failure path**, and both credit `failedPayoutBalances` when the
payout transfer returns false.

```
check_feeCreditedAtMostOnce: COUNTEREXAMPLE
  requestId = 0, feeToken = 1, recipient = 1, amount = 1
  explored 4 path(s)
check_successfulPayoutCreditsNothing: no counterexample
```

One fee of `amount` can be credited to the pending-payout pool **twice**. Reachability and
impact, checked against the real code rather than the model:

- **The sequence is a normal protocol path.** `ZipperEndpoint` calls `settleWithdrawFee` at
  lines 553, 613 and 690, and `sweepFailedWithdrawFee` at 639 on the failed-withdraw recovery
  path. A withdrawal whose fee payout fails and which is then recovered walks both.
- **No hostile token is needed.** `_tryTransfer` returns false for any token that reports
  failure by return value, is paused, or blacklists the recipient. The repo's own `H14`
  ("hostile fee token against `_tryTransfer`") was refuted as unreachable; this path does not
  depend on it.
- **The inflated ledger is what bounds payouts.** `resolvePendingPayout` checks
  `amount > failedPayoutBalances[token]` — the over-counted figure — not the contract's actual
  balance. So the over-credit authorises paying out more than was ever locked, drawing on fees
  held for other requests.

**Is it payable?** Extraction needs `RECOVERY_MANAGER_ROLE`, so this is not attacker-to-cash on
its own: an attacker inflates the ledger, and a privileged honest actor is then authorised to
over-pay. Graded conservatively that is a **Medium** — a protocol-solvency accounting error
reachable by any user with an awkward fee token — not a High. The detector pointed at the right
two functions and named the wrong class; reading them is what found the real bug.

## 3. `RepeatCallGuardIsSound.sol` — a false positive, disproved

`detect` reported `incorrect-equality` on `RepeatCallGuard.nonRepeat`:
`_lastCallTxs[msg.sender] == block.number`.

```
check_secondCallInSameBlockIsRefused:        no counterexample
check_nextBlockIsAllowed:                    no counterexample
check_allowRepeatLetsTheSecondCallThrough:   no counterexample
```

The guard does exactly what it claims: a second call in the same block is refused, a later block
goes through, and the escape hatch works. Both sides of that equality move together, so neither
party can force the branch — it is the one-call-per-block idiom, not a fragile comparison.

**The rule was wrong and has been fixed.** `incorrect-equality` now distinguishes
`block.timestamp`, which a validator can nudge, from `block.number`, which it cannot: a recorded
height compared to the current height is skipped, a recorded timestamp compared to the current
one is still reported. A test pins both directions.

---

## What the exercise settled

| finding | verdict |
|---|---|
| H9 deposit-address hijack | **Confirmed High.** Found by `prove` from a stated invariant; invisible to `detect` and to Slither. |
| Fee payout double credit | **Confirmed, Medium.** Reachable without a hostile token; needs a privileged role to extract. The reported rule name was wrong. |
| `RepeatCallGuard` equality | **False positive.** Disproved, and the rule fixed. |
| `unbounded-array-growth` on `upsertChain` | **False positive.** `upsertChain` is `onlyRole(EDITOR_ROLE)`, so "anyone can grow it" is simply untrue. The rule now requires the appending function to be unguarded. |
| `reentrancy-no-eth` on `ZipperEndpoint._executeRequest`, `_fulfillWithdrawRequest` | **False positives.** Every path in is `nonReentrant` — the private workers carry no modifier of their own, and `executeRequestBatchItem` only accepts `msg.sender == address(this)`. Locks now propagate to helpers whose every caller holds one, and a self-call-only function is treated as unable to start a re-entrant sequence. |
| `reentrancy-*` on `ZipperFactoryVault.createVault`, `ZipperFactoryKey.retireDepositAddress` | **Still reported, judged false.** The "external call" is `chain.validateEncodedAddress(...)` — a `view` on a trusted sibling factory, not a re-entry vector. slithered cannot tell a trusted protocol contract from a stranger's address, so these stay on the list; they are the clearest remaining limitation on this target. |

The general lesson: a static finding names a *shape*. Turning it into a `check_*` invariant is
what decides whether the shape is reachable, and twice here it changed the answer — once by
sharpening a finding into a different and more serious bug, once by refuting one outright.
