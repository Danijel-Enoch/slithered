# Verifying the findings on audited code

Every High finding slithered reported on the eight audited codebases was read against its source
and given a verdict. The exercise took **High from 50 to 12** across 744 files, because most of
them turned out to be the tool failing to recognise a guard that was right there.

Reproduce the list with `python3 bench/fp_gate.py <corpus>`; the per-codebase ceilings live in
`bench/fp_ceilings.json`.

## What the 38 dismissed findings were

Grouped by what the tool was getting wrong, not by rule.

### It could not see state being written

| finding | why it was wrong |
|---|---|
| 12 × `uninitialized-state` on Uniswap v3 `ticks`/`tickBitmap`/`positions`, v4 `_pools`, Aave `_stataTokens`, Seaport `helpers`, solmate `getUserRoles` | Storage is also changed by **calling a method on it**. `ticks.update(...)`, `arr.push(x)` and `slot.tstore(v)` are not assignments, so nothing recorded a write and the slot looked untouched. |
| (same group) | `getUserRoles[user] \|= mask` — the lexer produced `\|=` but the **parser never recognised it as an assignment**, so solmate's role bitmaps recorded no write either. Same for `&=`, `^=`, `%=`, `<<=`, `>>=`. |

### It could not see a guard

| finding | the guard it missed |
|---|---|
| 4 × `controlled-delegatecall` on Aave's upgradeability proxies | An **admin-gated upgrade is what delegatecall is for**. The rule never consulted `guarded` at all, and fired on constructors. |
| `InitializableUpgradeabilityProxy.initialize` | `require(_implementation() == address(0))` — an emptiness check **through an accessor**. |
| 2 × `unprotected-critical-write` on Seaport's `PausableZone` | The modifier is called `isOperator`, which matches none of the usual words. The rule now **reads the modifier's body** instead of guessing from its name. |
| `SeaportRouter.fulfillAvailableAdvancedOrders` | `_assertSeaportAllowed(...)` — the `_assert*` prefix was missing from the guard-helper convention. |
| 2 × `reentrancy-*` on `UniswapV3Pool.swap` | Uniswap writes its reentrancy lock **inline**: `require(slot0.unlocked)` then `slot0.unlocked = false`. Only a `nonReentrant` modifier was recognised. |
| `arbitrary-send-eth` on an allowlisting router | A destination **looked up in a state mapping** before use is the contract's choice, not the caller's. |

### It mistook a library call for an external one

| finding | why it was wrong |
|---|---|
| `PoolManager.take`, `ProtocolFees.collectProtocolFees` | `currency.transfer(to, amount)` is `CurrencyLibrary.transfer`, not an ERC-20. `using L for T` is now parsed, and a method on a `T` runs in this contract's own context. `transfer` had to be checked against the receiver's type *before* the low-level shortcut, because it names both. |
| most of 91 `reentrancy-no-eth` on Morpho and Aave | `UtilsLib.exactlyOneZero(a, b)` has a receiver and no variable behind it. A library cannot hand control to a stranger. |

### It did not ask what the value was for

| finding | why it was wrong |
|---|---|
| 6 × `encode-packed-collision` in Seaport's `ConsiderationTypeHashes` and ERC-7739 | They pack **string literals** to build an EIP-712 type string. A literal is fixed at compile time, so no argument split is attacker-varied. Constructors are skipped for the same reason. |
| 3 × `unchecked-transfer` on `BridgeERC721`, `ERC721Wrapper` | ERC-721's `transferFrom` **returns nothing**. The receiver was behind an accessor (`token()`, `underlying()`), so the type check never ran; it now resolves the accessor's return type. |
| 2 × `unprotected-critical-write` on `UniswapV3Pool.swap`/`flash` | `feeGrowthGlobal0X128 = state.growth` is an accumulator that happens to be spelled with "fee" in it. A privileged setter **replaces** the value (`=`, not `+=`) and **stores an argument or a constant**, not a computed one. |
| 2 × `unchecked-oracle-staleness` on Aave's `_setPriceFeeds`, `_setRewardOracle` | `require(latestAnswer() > 0)` checks that a feed answers when it is configured. That is not pricing with it. |
| 43 × `tautology` on Morpho's `err < 0` | `>= 0` is only a no-op for an **unsigned** value. On an `int256` it is a real check. |

## The 12 that stand

All at Medium confidence. None is a tool error; the split is between findings an auditor would
raise and findings whose impact depends on context slithered cannot read.

| # | finding | verdict |
|---|---|---|
| 1 | `AaveOracle.getAssetPrice` — `unchecked-oracle-staleness` | **Real.** `latestAnswer()` is deprecated by Chainlink precisely because it carries no timestamp, and this is Aave's live price path. Aave accepts the risk behind a `price > 0` check and a fallback oracle; that is a decision, not a refutation. |
| 2–6 | `UiIncentiveDataProviderV3` ×4, `UiPoolDataProviderV3` ×1 — `unchecked-oracle-staleness` | **Real by the rule, low impact.** Same deprecated call, but in read-only data providers that feed a UI rather than any accounting. Worth knowing, not worth fixing. |
| 7–8 | `WrappedTokenGatewayV3.withdrawETH`, `withdrawETHWithPermit` — `unchecked-transfer` | **Real.** `aWETH.transferFrom(...)` with the return value dropped. Aave marks both with `// forge-lint: disable-next-line(erc20-unchecked-transfer)` and the comment "aWETH is trusted" — the tool is agreeing with Aave's own linter, and the suppression is the argument. |
| 9 | `WrappedTokenGatewayV3._safeTransferETH` — `arbitrary-send-eth` | **Real shape.** The destination is a caller-supplied address with no sender check in the helper. The amount is bounded by the caller's own position, which is why it is safe in practice, but slithered cannot see that bound. |
| 10 | `Morpho.supply` — `reentrancy-cross-function` | **Real shape.** `market` is written after calling out and another entry point decides from it. Morpho is built around callbacks and handles this deliberately; the shape is exactly the one the rule names. |
| 11 | `ERC7739Utils.typedDataSignTypehash` — `encode-packed-collision` | **Borderline.** Two dynamic values are packed, one of them a `string calldata` argument. OpenZeppelin's analysis is that the EIP-712 grammar disambiguates. slithered cannot check that, so it reports the shape. |
| 12 | `ProtocolFees.collectProtocolFees` — `unchecked-transfer` | **A false positive slithered cannot fix.** `currency.transfer(...)` is a library call, but the `using {transfer} for Currency global` that says so lives in `types/Currency.sol` — a different file. The single-file limitation, showing up exactly where it would be expected. |

So: **11 of 12 are findings an auditor would raise or at least check**, and the twelfth is the
documented single-file boundary rather than a rule being wrong.

## What this says about the method

The 38 dismissals were not noise to be filtered. Each was a **specific thing the tool could not
read** — a compound assignment operator, a `using for` directive, a modifier body, an inline
lock, an allowlist, the difference between `=` and `+=`. Every one of them is now a rule that
knows more, and all eleven are pinned by a test built from the real codebase that exposed them,
so none can quietly come back.

Mutation robustness stayed at 1.00 throughout, and no detector class slither reports went
missing, so none of the precision was bought by weakening detection.

## Vyper — snekmate

`python3 bench/compare_vyper.py <snekmate>/src/snekmate` parses all 25 modules (mocks excluded)
in 0.01s and reports 202 findings, of which 2 are High/Medium. Both were read against source.

| finding | verdict |
|---|---|
| `locked-ether` on `erc721` (`tokens/erc721.vy:414`) | **True positive.** `safeTransferFrom` is `@external @payable` and nothing in the module ever sends ether out — no `send`, no `raw_call`, no `self.balance` read. Ether sent with a transfer is stuck. This is the same finding Slither reports on Solidity ERC-721s that mark transfers payable. |
| `arbitrary-send-eth` on `timelock_controller._execute` (`governance/timelock_controller.vy:879`) | **False positive, known limitation.** The caller `execute` is gated by `self._only_role_or_open_role(EXECUTOR_ROLE)`, whose body reverts via `access_control._check_role(role, msg.sender)` — a call into **another module**. slithered analyses one Vyper file at a time, so the guard is invisible. See *Vyper module imports* in `PLAN.md`. |

### Vyper findings that were dismissed, and what was fixed

| finding | why it was wrong |
|---|---|
| 6 × `uninitialized-state` on `timelock_controller` `delay`/`min_delay`/`targets`/`payloads`/`amounts`/`target` | Vyper 0.4 `error Name:` declarations have an indented **field block**, which the parser read as top-level state. `error` is now skipped like `struct` and `flag`. |
| 2 × `uninitialized-state` on `base64` `base64_url`/`data_length` | `elif` recursed into the statement parser, which only matched `if` — so `elif` fell through to an expression statement and **desynced the whole block structure**, leaving function parameters to be read as state. |
| 17 × `locked-ether` on importable modules | `@deploy @payable def __init__()` is the Vyper idiom for **dropping the msg.value check from creation code**; a payable constructor is not a way to receive ether afterwards, and there is no fallback. `locked-ether` now ignores constructors, and counts only externally reachable payable functions — an `@internal @payable` helper is not an entry point. |
| 3 × `unchecked-lowlevel` on `batch_distributor` and `create3` | `raw_call` **reverts on failure by default**. Its result is only unchecked when `revert_on_failure=False` is passed. |
| `arbitrary-send-erc20` on `erc4626._deposit` | `_deposit` is internal and **every call site passes `msg.sender`** for `sender`, so the address is not caller-chosen. The same false positive existed on the Solidity side and was fixed there too (`params_always_sender`). |
