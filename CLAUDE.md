# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

QUSD (`QvaPayUSD`, 8 decimals) is QvaPay, Inc.'s USD stablecoin: 1 QUSD = 1 USD, with the freeze / seize / burn-by-order / pause controls the GENIUS Act asks of an issuer. The repository holds two independent projects that share nothing but the brand kit:

- `evm/` is where work happens now. Since 27 Dec 2026 the DEX-style side of QvaPay (sponsored gas, swap, LP, P2P) targets **BSC**: Foundry, Solidity. Nothing in it is deployed yet.
- `stacks-old/` is the Stacks side (Clarinet, Clarity), parked on the same date. Its contracts are **live on Stacks mainnet** and its deploy runbook is unfinished, so it is old as a workspace, not dead as a system. It has its own `stacks-old/CLAUDE.md`: read it before touching anything there or running any on-chain call.
- `assets/` is the brand kit used by both READMEs.

The platform side (ledger, treasury bridge TronDealer, relayer, front-end, transparency pages) lives in a separate repo, **qpweb**, not here.

## evm/

Foundry project: Solidity 0.8.28, OpenZeppelin 5.4 and forge-std through Soldeer. There is no deploy script yet.

```bash
cd evm
forge soldeer install                      # once: fetches dependencies/ (git-ignored)
forge test                                 # 37 unit tests; the fork suite is skipped
forge test --match-test seizeTrade -vvv    # tests whose name matches, with traces
BSC_RPC_URL=https://bsc-dataseed.bnbchain.org forge test --match-path "test/fork/*" -vv   # real PancakeSwap v3 on a mainnet fork
forge fmt                                  # CI runs `forge fmt --check`
```

`forge build` must stay at zero warnings. The linter's false positives are silenced inline with `// forge-lint: disable-next-line(<lint>) -- reason`, and two lints are excluded for the whole project in `foundry.toml`.

- `src/QUSD.sol` is the ERC-20 counterpart of `qusd-v2` on Stacks: same four roles (owner, minter, compliance officer, blocked-property account), same rules, 8 decimals, plus EIP-2612 `permit`. Every transfer, `transferFrom` and mint goes through the `_update` override (refused while paused or when the caller, sender or recipient is blocked). The compliance actions (`seize`, `burnByOrder`) and the minter's burn call `super._update` on purpose, to bypass those rules: they must keep working while paused and on blocked accounts.
- `src/QusdP2PEscrow.sol` holds the seller's QUSD during a fiat P2P trade (`open` → `take` → `markPaid` → `release`, with `cancel`, `dispute`, `resolve`). Invariants the tests rely on: no payout while the seller **or** the buyer is on QUSD's blocklist; the arbiter acts only on trades a party disputed and can only pay the buyer or the seller; `seizeTrade` is the only compliance exit (never `QUSD.seize` on the escrow address, which would leave the other trades short); `token.balanceOf(escrow) == totalLocked`. A trade keeps the fee that was in force when it was opened.
- Gas sponsorship is ERC-2771: users sign, a relayer submits through OpenZeppelin's `ERC2771Forwarder`. Only the escrow trusts the forwarder; the token deliberately does not, so a forwarder bug cannot move anyone's QUSD.
- Swap and LP use PancakeSwap v3 directly (0.01% tier), with no contract of ours. `test/fork/PancakeV3.fork.t.sol` creates the pool, seeds it and swaps both ways; it is skipped unless `BSC_RPC_URL` is set, because public BSC nodes keep only recent state. BSC USDT has 18 decimals and no `permit`, so a sponsored USDT → QUSD swap is not solved yet.
- The escrow is open to any wallet (no KYC allow-list), and whether BSC or Stacks is the main issuance chain was still undecided on 27 Dec 2026. Ask before assuming either.

## CI

`.github/workflows/test.yml` has two jobs: `clarinet` (`npm ci && npm test` inside `stacks-old/`, Node 22) and `foundry` (`forge soldeer install`, `forge fmt --check`, `forge test` inside `evm/`).
