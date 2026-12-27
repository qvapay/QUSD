# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

QUSD (`QvaPayUSD`, 8 decimals) is QvaPay, Inc.'s USD stablecoin: 1 QUSD = 1 USD, with the freeze / seize / burn-by-order / pause controls the GENIUS Act asks of an issuer. The repository holds two independent projects that share nothing but the brand kit:

- `evm/` is where work happens now. Since 27 Dec 2026 the DEX-style side of QvaPay (sponsored gas, swap, LP, P2P) targets **BSC**: Foundry, Solidity. Nothing in it is deployed yet.
- `stacks-old/` is the Stacks side (Clarinet, Clarity), parked on the same date. Its contracts are **live on Stacks mainnet** and its deploy runbook is unfinished, so it is old as a workspace, not dead as a system. It has its own `stacks-old/CLAUDE.md`: read it before touching anything there or running any on-chain call.
- `assets/` is the brand kit used by both READMEs.

The platform side (ledger, treasury bridge TronDealer, relayer, front-end, transparency pages) lives in a separate repo, **qpweb**, not here.

## evm/

Foundry project: Solidity 0.8.28, OpenZeppelin 5.4 and forge-std through Soldeer. `evm/ROADMAP.md` (Spanish) is the ordered plan, phase 1 being the GENIUS-compatible token; tick its boxes as work lands.

```bash
cd evm
forge soldeer install                      # once: fetches dependencies/ (git-ignored)
forge test                                 # 43 unit tests; the fork suite is skipped
forge test --match-test seizeTrade -vvv    # tests whose name matches, with traces
BSC_RPC_URL=https://bsc-dataseed.bnbchain.org forge test --match-path "test/fork/*" -vv   # real PancakeSwap v3 on a mainnet fork
forge fmt                                  # CI runs `forge fmt --check`
forge script script/DeployQUSD.s.sol        # in-memory simulation; needs the QUSD_* variables in its header
```

`forge build` must stay at zero warnings. The linter's false positives are silenced inline with `// forge-lint: disable-next-line(<lint>) -- reason`, and two lints are excluded for the whole project in `foundry.toml`.

- `src/QUSD.sol` is the ERC-20 counterpart of `qusd-v2` on Stacks: same four roles (owner, minter, compliance officer, blocked-property account), 8 decimals, plus EIP-2612 `permit`. It is stricter than `qusd-v2` in three ways: a blocked account cannot approve or be approved (`_approve` override), a blocked minter cannot burn, and minting is capped by `mintAllowance`, which starts at 0 and only the owner sets. `docs/genius-compliance.md` maps each GENIUS obligation to its mechanism and its test: keep it in sync when the compliance surface changes. Every transfer, `transferFrom` and mint goes through the `_update` override (refused while paused or when the caller, sender or recipient is blocked). The compliance actions (`seize`, `burnByOrder`) and the minter's burn call `super._update` on purpose, to bypass those rules: they must keep working while paused and on blocked accounts.
- `src/QusdP2PEscrow.sol` holds the seller's QUSD during a fiat P2P trade (`open` → `take` → `markPaid` → `release`, with `cancel`, `dispute`, `resolve`). Invariants the tests rely on: no payout while the seller **or** the buyer is on QUSD's blocklist; the arbiter acts only on trades a party disputed and can only pay the buyer or the seller; `seizeTrade` is the only compliance exit (never `QUSD.seize` on the escrow address, which would leave the other trades short); `token.balanceOf(escrow) == totalLocked`. A trade keeps the fee that was in force when it was opened.
- Gas sponsorship is ERC-2771: users sign, a relayer submits through OpenZeppelin's `ERC2771Forwarder`. Only the escrow trusts the forwarder; the token deliberately does not, so a forwarder bug cannot move anyone's QUSD.
- Swap and LP use PancakeSwap v3 directly (0.01% tier), with no contract of ours. `test/fork/PancakeV3.fork.t.sol` creates the pool, seeds it and swaps both ways; it is skipped unless `BSC_RPC_URL` is set, because public BSC nodes keep only recent state. BSC USDT has 18 decimals and no `permit`, so a sponsored USDT → QUSD swap is not solved yet.
- `script/DeployQUSD.s.sol` deploys the token, assigns the roles and proposes the cold owner, who must then call `acceptOwnership()`. On chain id 56 it refuses shared roles. It has only been simulated: nothing is deployed on BSC testnet or mainnet. Tests call `deploy(Roles)` rather than `run()`, because forge runs tests in parallel and environment variables are shared between them.
- Before mainnet, four decisions are open and listed in `ROADMAP.md`: upgradeable or immutable token, who holds each role on BSC, the mint-allowance policy, and the main issuance chain.
- The escrow is open to any wallet (no KYC allow-list), which is also an open decision. Ask before assuming either.

## READMEs

- The root `README.md` is about `evm/`. It hard-codes the test counts (43 unit tests: 21 token, 20 escrow, 2 deploy script, plus 3 fork tests) in a badge, Quick start and Repository layout, and mirrors the contract surface in its Interface, Events and Errors tables, the roadmap status table and the open decisions. Update it when a test, a public function, an event, an error or a roadmap phase changes.
- It states that nothing is deployed on BSC and carries a warning that any QUSD on BSC is not QvaPay's. Replace both with the address the day the token is deployed, not before.
- Its `Try it on a local chain` block was run end to end against anvil; re-run it if the deploy script or the role functions change.
- `stacks-old/README.md` is the Stacks README (mainnet status, roles, verification commands); its paths are relative to `stacks-old/`.

## CI

`.github/workflows/test.yml` has two jobs: `clarinet` (`npm ci && npm test` inside `stacks-old/`, Node 22) and `foundry` (`forge soldeer install`, `forge fmt --check`, `forge test` inside `evm/`).
