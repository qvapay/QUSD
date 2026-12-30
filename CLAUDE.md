# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

QUSD (`QvaPayUSD`, 8 decimals) is QvaPay, Inc.'s USD stablecoin: 1 QUSD = 1 USD, with the freeze / seize / burn-by-order / pause controls the GENIUS Act asks of an issuer. The repository holds two independent projects that share nothing but the brand kit:

- `evm/` is where work happens now. Since 27 Dec 2026 the DEX-style side of QvaPay (sponsored gas, swap, LP, P2P) targets **BSC**: Foundry, Solidity. The token is on BSC mainnet since 27 Dec 2026 and issuance started on 28 Dec 2026 (UTC) with 100 QUSD; the escrow and the forwarder are not deployed.
- `stacks-old/` is the Stacks side (Clarinet, Clarity), parked on the same date. Its contracts are **live on Stacks mainnet** and its deploy runbook is unfinished, so it is old as a workspace, not dead as a system. It has its own `stacks-old/CLAUDE.md`: read it before touching anything there or running any on-chain call.
- `assets/` is the brand kit used by both READMEs.

The platform side (ledger, treasury bridge TronDealer, relayer, front-end, transparency pages) lives in a separate repo, **qpweb**, not here.

## evm/

Foundry project: Solidity 0.8.28, OpenZeppelin 5.4 and forge-std through Soldeer. `evm/ROADMAP.md` (Spanish) is the ordered plan, phase 1 being the GENIUS-compatible token; tick its boxes as work lands.

```bash
cd evm
forge soldeer install                      # once: fetches dependencies/ (git-ignored)
forge test                                 # 54 unit tests; the fork suites are skipped
forge test --match-test seizeTrade -vvv    # tests whose name matches, with traces
BSC_RPC_URL=https://bsc-dataseed.bnbchain.org forge test --match-path "test/fork/*" -vv   # real PancakeSwap v3 on a mainnet fork
forge fmt                                  # CI runs `forge fmt --check`
forge script script/DeployQUSD.s.sol        # in-memory simulation; needs the QUSD_* variables in its header
script/rehearse-testnet.sh                 # BROADCASTS on BSC testnet (chain 97 only): deploy + every control + an upgrade
```

`forge build` must stay at zero warnings. The linter's false positives are silenced inline with `// forge-lint: disable-next-line(<lint>) -- reason`, and two lints are excluded for the whole project in `foundry.toml`.

- `src/QUSD.sol` is the ERC-20 counterpart of `qusd-v2` on Stacks: same four roles (owner, minter, compliance officer, blocked-property account), 8 decimals, plus EIP-2612 `permit`. It is stricter than `qusd-v2` in three ways: a blocked account cannot approve or be approved (`_approve` override), a blocked minter cannot burn, and minting is capped by `mintAllowance`, which starts at 0 and only the owner sets. `docs/genius-compliance.md` maps each GENIUS obligation to its mechanism and its test: keep it in sync when the compliance surface changes. Every transfer, `transferFrom` and mint goes through the `_update` override (refused while paused or when the caller, sender or recipient is blocked). The compliance actions (`seize`, `burnByOrder`) and the minter's burn call `super._update` on purpose, to bypass those rules: they must keep working while paused and on blocked accounts.
- QUSD is **upgradeable** (UUPS, decided 27 Dec 2026): `src/QUSD.sol` is the logic behind an `ERC1967Proxy`, and the proxy's address is the token. It has no constructor arguments; `initialize(owner)` runs in the transaction that creates the proxy. Only the owner upgrades. Tests build it with `QUSDProxy.deploy(owner)` (`test/utils/QUSDProxy.sol`), never `new QUSD()`. The OpenZeppelin parents use namespaced storage, so QUSD's own variables start at slot 0: a new version may only **append** variables, and `test_storageLayoutIsPinned` fails if the layout moves. The upgradeable package imports `@openzeppelin/contracts/…`, hence the extra line in `remappings.txt`.
- `src/QusdP2PEscrow.sol` holds the seller's QUSD during a fiat P2P trade (`open` → `take` → `markPaid` → `release`, with `cancel`, `dispute`, `resolve`). Invariants the tests rely on: no payout while the seller **or** the buyer is on QUSD's blocklist; the arbiter acts only on trades a party disputed and can only pay the buyer or the seller; `seizeTrade` is the only compliance exit (never `QUSD.seize` on the escrow address, which would leave the other trades short); `token.balanceOf(escrow) == totalLocked`. A trade keeps the fee that was in force when it was opened.
- Gas sponsorship is ERC-2771: users sign, a relayer submits through OpenZeppelin's `ERC2771Forwarder`. Only the escrow trusts the forwarder; the token deliberately does not, so a forwarder bug cannot move anyone's QUSD.
- Swap and LP use PancakeSwap v3 directly (0.01% tier), with no contract of ours. `test/fork/PancakeV3.fork.t.sol` creates the pool, seeds it and swaps both ways; it is skipped unless `BSC_RPC_URL` is set, because public BSC nodes keep only recent state. BSC USDT has 18 decimals and no `permit`, so a sponsored USDT → QUSD swap is not solved yet.
- `script/SeedPancakePool.s.sol` creates the QUSD/USDT pool at exactly 1:1 and mints one position around par in a single `multicall`, so the empty pool is never left open; the signer pays and `POOL_LP_OWNER` receives the position. It refuses a pool that already exists at another price, and the 99% minimum on each side makes the transaction revert in that case. On chain id 56 it always uses the live token. `script/PancakeV3.sol` holds the interfaces, addresses and par price shared with the fork tests. `test/SeedPancakePool.t.sol` checks the payload without a chain; `test/fork/SeedPancakePool.fork.t.sol` runs it against the real PancakeSwap with a fresh QUSD that sorts before USDT like the live one, so it keeps passing once the live pool exists. The pool is not created on mainnet yet. Never call `QUSD.seize` on a pool's address: it takes the liquidity providers' tokens and leaves the pool short.
- `script/DeployQUSD.s.sol` deploys the logic and the proxy, assigns the roles and proposes the cold owner, who must then call `acceptOwnership()`; until then the deployer can still upgrade. On chain id 56 it refuses shared roles. `script/rehearse-testnet.sh` runs the whole life cycle on BSC testnet with six throwaway keystores (`qusd-testnet-*` in `~/.foundry/keystores`, password in `~/.foundry/qusd-testnet.password`); it sends real testnet transactions, so run it only when asked. It ran on 27 Dec 2026: the testnet token is `0x86C10d2007326242C4333F2a2A17Fd9cF3acE2cA`. Tests call `deploy(Roles)` rather than `run()`, because forge runs tests in parallel and environment variables are shared between them.
- The mainnet token is `0x3CeFc72C4d7c07C4158D9BE1c0AE056eF71fF637` (logic `0x5073cFE7C7D03630D85490551AaF71e093214F24`), deployed on 27 Dec 2026 and verified on BscScan and Sourcify; `docs/deployments.md` records every deployment. Its owner is a hardware wallet that Foundry cannot drive: owner calls are sent from the wallet's own app as a transaction to the token with amount 0 and the calldata as hex (`cast calldata` gives it). The minter, compliance-officer and blocked-property addresses are still provisional: the first 100 QUSD were issued with them, and rotating them is pending. Never broadcast to chain 56 unless asked.
- A `--broadcast` run against a local fork that keeps chain id 56 writes recovery files into `cache/DeployQUSD.s.sol/56/`, and the next real broadcast then refuses to start. Run fork rehearsals from a copy of the project.
- Four decisions are still open after the first issuance and listed in `ROADMAP.md`: who holds each role on BSC, who can upgrade and how fast (multisig, timelock), the mint-allowance policy, and the main issuance chain.
- The escrow is open to any wallet (no KYC allow-list), which is also an open decision. Ask before assuming either.

## READMEs

- The root `README.md` is about `evm/`. It hard-codes the test counts (54 unit tests: 26 token, 20 escrow, 3 deploy script, 5 pool script, plus 16 fork tests) in a badge, Quick start and Repository layout, and mirrors the contract surface in its Interface, Events and Errors tables, the roadmap status table and the open decisions. Update it when a test, a public function, an event, an error or a roadmap phase changes.
- It gives the mainnet address, says that issuance on BSC started on 28 Dec 2026 and that the live supply is `totalSupply()`, and warns that any other QUSD on BSC is not QvaPay's. It names only the first issuance (100 QUSD): do not hard-code a current supply, which goes stale with the next mint.
- Its `Try it on a local chain` block was run end to end against anvil; re-run it if the deploy script or the role functions change. It reads the token address from `transactions[1]` of the broadcast file, because the script creates the logic first and the proxy second.
- `stacks-old/README.md` is the Stacks README (mainnet status, roles, verification commands); its paths are relative to `stacks-old/`.
- `docs/litepaper.md` is the project in prose, for readers who will not read the code. It is a dated snapshot: its second line carries the version and the date, and its status tables say "on 28 December 2026". When a roadmap phase, an open decision or the reserve disclosure changes, update it and bump that version and date. Its paths are relative to `docs/`.

## CI

`.github/workflows/test.yml` has two jobs: `clarinet` (`npm ci && npm test` inside `stacks-old/`, Node 22) and `foundry` (`forge soldeer install`, `forge fmt --check`, `forge test` inside `evm/`).
