# CLAUDE.md · stacks-old

This file provides guidance to Claude Code (claude.ai/code) when working with the Stacks side of QUSD.

This folder was the whole repository until 27 Dec 2026, when new work moved to BSC (`../evm`, see `../CLAUDE.md`). The folder is called old, the contracts are not: v1 and `qusd-v2` are live on Stacks mainnet and the v2 deploy runbook is unfinished. Run every command below from `stacks-old/`; paths in this file are relative to it. The brand kit stayed at `../assets`.

## What this is

QUSD (`QvaPayUSD`, 8 decimals) is QvaPay, Inc.'s SIP-010 stablecoin on Stacks, managed with Clarinet. v1 is Clarity 3 / epoch 3.1; `qusd-v2` targets Clarity 7 / epoch 4.1, because since Stacks 4.1 (mainnet, December 2026) the network gives every newly published contract Clarity 7. On-chain supply mirrors customer USD balances on qvapay.com: a credited deposit mints, a completed withdrawal burns. The only caller of `mint`/`burn` is the treasury bridge (TronDealer). The platform side (ledger, `qusd_ledger` table, `qusd-sync` cron, transparency pages) lives in a separate repo, **qpweb**, not here.

Docs are in both languages: `README.md`, `docs/migration-v1-to-v2.md` and `docs/genius-compliance.md` are in English; `docs/deploy-v2.md` and the comments in `scripts/call.mjs` are in Spanish.

## Commands

```bash
npm test                                   # vitest on simnet, all contracts (no clarinet binary needed)
npx vitest run tests/qusd-v2.test.ts       # one file
npx vitest run -t "seize"                  # tests whose name matches
npm run test:report                        # + coverage and cost report
clarinet check                             # static analysis; needs Clarinet 4.3+ (3.x cannot parse `epoch = "4.1"` in Clarinet.toml)
clarinet console                           # REPL on simnet; deployer holds every role
```

`clarinet check` covers 4 contracts: the three here plus the SIP-010 trait requirement cached in `.cache/`. Its output has not been re-checked with Clarinet 4.x (20 Dec 2026): the machine still had 3.23.2, which fails on the manifest, so `npm test` is the gate.

The test stack is `@stacks/clarinet-sdk` 4, `vitest` 5 and `vitest-environment-clarinet` 4. `@stacks/transactions` must stay at 7.8 or later: older releases pin a Clarity version when publishing.

`npm test` regenerates `deployments/default.simnet-plan.yaml` from `Clarinet.toml`. Commit that file when you add a contract. CI (`../.github/workflows/test.yml`, job `clarinet`) runs `npm ci && npm test` in this folder on Node 22.

Simnet is re-initialised before **every** test, so each test starts from supply 0 with all roles on the deployer. Tests use `simnet.callPublicFn` / `callReadOnlyFn` with `Cl.*` values and the clarinet-sdk matchers (`toBeOk`, `toBeErr`). Events are checked by string-matching `print_event` payloads. `tests/qusd-v2.test.ts` defines short helpers for this (`ro`, `call`, `mint`, `block`, `balance`, `printed`). Use them for new v2 tests instead of the verbose style in `tests/QUSD.test.ts`.

The test counts are hard-coded: 28 total and 18 for v2 in `README.md` (badge, Security model, Quick start, Repository layout) and `28/28` in `docs/deploy-v2.md`. Update them when you add or remove a test.

## Contracts

- `contracts/QUSD.clar` (v1) is **live on mainnet and immutable**. Its owner can mint and burn from any holder, and it has no key rotation. Editing this file changes nothing on-chain. Keep it identical to what is deployed so the mainnet plan's batch 0 still matches.
- `contracts/qusd-v2.clar` is the GENIUS Act version. It is **published on mainnet** (block 9833902, Clarity 7, source identical to this file; checked 26 Dec 2026) and therefore immutable: editing this file changes nothing on-chain. On that date supply was 0 and all four roles were still on the deployer, so the post-deploy steps of `docs/deploy-v2.md` (roles, v1 burn, initial mint, owner rotation) were still pending. Check the current state with `node scripts/call.mjs get-owner --read` and `get-total-supply --read`. It must compile as Clarity 7: `as-contract` no longer exists there, so the contract uses `current-contract` for its own principal. A rehearsal copy from a disposable key lives on testnet at `STKRC2NREYHKM416HEREGRHQ4W64VP2C64SR3803.qusd-v2`.
- `contracts/qusd-notifier.clar` is a SIP-016 metadata-refresh helper. It is not in the mainnet or testnet plans.

### qusd-v2 design constraints

These invariants are what the tests and the compliance docs rely on. Preserve them:

- **Four roles**, all initialised to the deployer: `contract-owner` (cold key, rotates roles and metadata, two-step `transfer-ownership` → `accept-ownership`), `minter` (hot key, TronDealer), `compliance-officer` (the owner also passes `is-compliance`), and `blocked-property-account` (holds seized funds and can never be blocked).
- `mint`/`burn` keep **v1 signatures** so TronDealer's `/stx/mint` and `/stx/burn` work without changes. They delegate to `mint-memo`/`burn-memo`. The minter can only burn from **its own** balance; destroying someone else's tokens is `burn-by-order`.
- `seize` and `burn-by-order` require the target to be blocked first, and they **still work while paused**. `pause` stops only `transfer` and minting.
- Every state change `print`s a structured tuple (`event`, `account`, `by`, `height`, …). Off-chain reconciliation and the OFAC § 501.603 report are rebuilt from these events, so adding a mutating function means adding an event. The metadata setters are the exception: they emit the SIP-016 `token-metadata-update` notification instead.
- Error codes `u100`–`u103` must stay identical to v1. New codes are appended (currently up to `u109`). FT primitive errors (`u1`–`u3`) propagate unchanged.
- `README.md` documents the public surface in three tables: Contract interface, Events and Errors. Keep them in sync with the contract.
- Mapping to GENIUS Act sections is in `docs/genius-compliance.md`. Update it when the compliance surface changes.

## Deployment and on-chain operations

- Deployer: mainnet `SP14CTSJZNKZ7YTR6C84368J2QXRW8RC20GSQ8KS2`, testnet `ST14CTSJZNKZ7YTR6C84368J2QXRW8RC20K8V67HB` (same key).
- Publish v2 on mainnet with `STX_PRIVATE_KEY=<hex> node scripts/publish.mjs --wait` (`--dry` to preview; `--testnet --trait=<ST…>` for rehearsals). It sends the unversioned publish payload, which is the only form Stacks 4.1 accepts, and refuses to run if the key is not the deployer, the contract already exists or the key has pending mempool transactions. Its default fee is 10 µSTX per source byte (about 0.13 STX).
- **Do not publish with `clarinet deployments apply`.** The saved plans (`default.mainnet-plan.yaml`, `default.testnet-plan.yaml`, `qusd-v2.mainnet-plan.yaml`) pin `clarity-version: 3` for v2, and the node rejects that with `versioned smart-contract deploys are not accepted since Stacks 4.1`. They have not been regenerated with Clarinet 4.x.
- Pause the TronDealer bridge and the `qusd-sync` cron before any manual transaction from the deployer key, including the publish. They share one nonce, and in December 2026 the bridge was signing about 400 v1 transactions a day.
- `settings/Mainnet.toml` / `settings/Testnet.toml` are no longer needed for publishing. They stay git-ignored and must never be committed.
- `deployments/default.devnet-plan.yaml` is stale (v1 only). Nothing uses devnet.
- Role addresses: minter = deployer `SP14…`, compliance officer `SP2J7CQBA1X225FNNQH5JDPXNV9R6J6R5DX5AXHQ9`, blocked-property account `SP1WFBS3FDQ6PW5QHSS951RY20A4YHFVWC1Q5YNB3`. The cold owner is a hardware wallet, so it signs `accept-ownership` from a wallet UI, not with `call.mjs`.
- Post-deploy calls (roles, v1 burns, initial mint, ownership rotation) go through `scripts/call.mjs`:
  `STX_PRIVATE_KEY=<hex> node scripts/call.mjs <fn> [args] [--v1] [--testnet] [--dry] [--wait] [--fee=uSTX] [--contract=ADDR]`, or `node scripts/call.mjs <fn> [args] --read` for read-only functions (no key needed).
  Both scripts take the key from `scripts/key.mjs`: `STX_PRIVATE_KEY` (hex) or, if only the seed phrase is at hand, `STX_MNEMONIC` plus an optional `STX_ACCOUNT` index (default 0). The phrase is derived in memory on `m/44'/5757'/0'/0/<n>` and never written anywhere.
  Arguments are typed by prefix: `u123` uint, `SP…`/`ST…` principal, `0x…` → `(some buff)`, `none`, `utf8:"…"`, and anything else is string-ascii. It uses `PostConditionMode.Allow` on purpose.
- `call.mjs` targets **mainnet** unless `--testnet` is passed, so a call without `--dry` or `--read` broadcasts a real transaction. Exit codes: `1` usage error or missing key, `2` rejected at broadcast, `3` mined but aborted (only with `--wait`).
- Transactions signed by the same key must be sent **serially**. Wait for each confirmation, because Stacks rejects concurrent same-nonce transactions.
- The v1 supply, holder list and burn amounts in `docs/deploy-v2.md` and `docs/migration-v1-to-v2.md` are snapshots from September 2026, and v1 supply has changed since. Before burning v1, read the current values with `get-total-supply --read --v1` and `get-balance <holder> --read --v1` and derive the burn amounts from them.
- The full ordered runbook is `docs/deploy-v2.md`: testnet rehearsal → publish v2 → assign roles → burn v1 to zero → initial mint equal to customer liabilities at the cut-off → rotate owner to the cold key → switch qpweb/TronDealer to `qusd-v2`.
- `qusd.json` is the token metadata served at `https://qvapay.com/qusd.json` (hosted from qpweb). v2's default `token-uri` points there.
