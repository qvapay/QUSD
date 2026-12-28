<div align="center">

<img src="../assets/cover.jpg" alt="QUSD — QvaPay USD on Stacks" width="100%" />

# QUSD · QvaPay USD

**The SIP-010 token QvaPay, Inc. uses on Stacks to mirror the customer USD balances it holds in custody. 1 QUSD = 1 USD, redeemable at par.**

[![mainnet](https://img.shields.io/badge/mainnet-qusd--v2%20live-2ea043?logo=stacks&logoColor=white)](https://explorer.hiro.so/txid/SP14CTSJZNKZ7YTR6C84368J2QXRW8RC20GSQ8KS2.qusd-v2?chain=mainnet)
[![tests](https://github.com/qvapay/QUSD/actions/workflows/test.yml/badge.svg)](https://github.com/qvapay/QUSD/actions/workflows/test.yml)
[![Clarity 7](https://img.shields.io/badge/Clarity-7-5546ff?logo=stacks&logoColor=white)](https://docs.stacks.co/clarity)
[![Epoch 4.1](https://img.shields.io/badge/Epoch-4.1-5546ff)](https://docs.stacks.co/concepts/stacks-101/epochs)
[![SIP-010](https://img.shields.io/badge/SIP--010-fungible%20token-f7931a)](https://github.com/stacksgov/sips/blob/main/sips/sip-010/sip-010-fungible-token-standard.md)
[![GENIUS Act](https://img.shields.io/badge/GENIUS%20Act-%C2%A7%204(a)(6)%20ready-2ea043)](https://www.qvapay.com/transparency/genius)
[![28 tests](https://img.shields.io/badge/tests-28%20passing-2ea043)](tests)
[![License: ISC](https://img.shields.io/badge/license-ISC-blue.svg)](#license)

[**Contract (v2)**](https://explorer.hiro.so/txid/SP14CTSJZNKZ7YTR6C84368J2QXRW8RC20GSQ8KS2.qusd-v2?chain=mainnet) ·
[**Token (v1)**](https://explorer.hiro.so/token/SP14CTSJZNKZ7YTR6C84368J2QXRW8RC20GSQ8KS2.QUSD) ·
[**Reserve disclosure**](https://www.qvapay.com/transparency/qusd) ·
[**GENIUS Act compliance**](https://www.qvapay.com/transparency/genius) ·
[**Compliance program**](https://www.qvapay.com/transparency) ·
[**Token metadata**](https://qvapay.com/qusd.json)

</div>

---

> QUSD is not legal tender, not a deposit, not FDIC-insured and not issued or backed by the U.S. government. Holding QUSD earns no interest or yield.

> [!NOTE]
> This folder is the Stacks side of QUSD. Its contracts are live on Stacks mainnet and the runbook here is still in use, but new development happens on BNB Smart Chain: see the [repository README](../README.md).

## Contents

- [At a glance](#at-a-glance)
- [Mainnet status](#mainnet-status)
- [How QUSD fits QvaPay](#how-qusd-fits-qvapay)
- [Why a v2](#why-a-v2)
- [Contract interface](#contract-interface)
- [Events](#events)
- [Errors](#errors)
- [Security model](#security-model)
- [Integrating QUSD](#integrating-qusd)
- [Quick start](#quick-start)
- [Deployment](#deployment)
- [Repository layout](#repository-layout)
- [Documentation](#documentation)

## At a glance

| | |
|---|---|
| Name · symbol · decimals | `QvaPayUSD` · `QUSD` · 8 |
| Standard | [SIP-010](https://github.com/stacksgov/sips/blob/main/sips/sip-010/sip-010-fungible-token-standard.md) (`SP3FBR2AGK5H9QBDH3EEN6DF8EK8JY7RX8QJ5SVTE.sip-010-trait-ft-standard`) + SIP-016 metadata |
| Issuer | QvaPay, Inc. — FinCEN-registered MSB, BSA ID 31000329382692 |
| Peg · redemption | 1 QUSD = 1 USD, at par, through any enabled withdrawal rail |
| v2 | [`SP14CTSJZNKZ7YTR6C84368J2QXRW8RC20GSQ8KS2.qusd-v2`](https://explorer.hiro.so/txid/SP14CTSJZNKZ7YTR6C84368J2QXRW8RC20GSQ8KS2.qusd-v2?chain=mainnet) — GENIUS controls, **live on mainnet since 27 Dec 2026**, supply 0 until the migration |
| v1 | [`SP14CTSJZNKZ7YTR6C84368J2QXRW8RC20GSQ8KS2.QUSD`](https://explorer.hiro.so/token/SP14CTSJZNKZ7YTR6C84368J2QXRW8RC20GSQ8KS2.QUSD) — minimal SIP-010, in circulation until it is retired to zero |
| Asset identifier | v2 `SP14CTSJZNKZ7YTR6C84368J2QXRW8RC20GSQ8KS2.qusd-v2::QUSD` · v1 `SP14CTSJZNKZ7YTR6C84368J2QXRW8RC20GSQ8KS2.QUSD::QUSD` |
| Deployer | mainnet `SP14CTSJZNKZ7YTR6C84368J2QXRW8RC20GSQ8KS2` · testnet `ST14CTSJZNKZ7YTR6C84368J2QXRW8RC20K8V67HB` |
| Outstanding QUSD | published monthly at [qvapay.com/transparency/qusd](https://www.qvapay.com/transparency/qusd), read from `get-total-supply` |

## Mainnet status

`qusd-v2` was published on 27 December 2026. It starts with zero supply and every role on the deployer; v1 stays the token in circulation until the migration below is finished.

| | |
|---|---|
| Contract | [`SP14CTSJZNKZ7YTR6C84368J2QXRW8RC20GSQ8KS2.qusd-v2`](https://explorer.hiro.so/txid/SP14CTSJZNKZ7YTR6C84368J2QXRW8RC20GSQ8KS2.qusd-v2?chain=mainnet) |
| Publish transaction | [`0x06bda72f…cc10e3aa`](https://explorer.hiro.so/txid/0x06bda72f050805472477b1c47e5f6ba8c9327fc233acce179c4c2577cc10e3aa?chain=mainnet) |
| Block · time | Stacks 9,833,902 · Bitcoin 981,777 · 2026-12-27 02:08 UTC |
| Language | Clarity 7, epoch 4.1 |
| Source | [`contracts/qusd-v2.clar`](contracts/qusd-v2.clar), 13,320 bytes |
| Source SHA-256 | `2a3db5fb1062c9b22ca3e95caeee88c740def6ef7f16d6be48cc7517bf3aa168` |

### Migration from v1

- [x] Publish `qusd-v2` (27 Dec 2026)
- [ ] Assign the compliance officer and the blocked-property account
- [ ] Freeze the bridge and take the v1 balance snapshot
- [ ] Retire v1 to zero
- [ ] Mint v2 equal to customer liabilities and re-deliver self-custody balances 1:1 to the same addresses
- [ ] Switch qvapay.com and the treasury bridge to `qusd-v2`
- [ ] Rotate the owner to the cold key

Holders do not have to do anything: balances in self-custody wallets are re-issued in v2 at the same address.

### Roles

| Role | Holder on 27 Dec 2026 | Designated holder |
|---|---|---|
| `contract-owner` | deployer `SP14CTSJ…8KS2` | cold hardware wallet, through `transfer-ownership` → `accept-ownership` |
| `minter` | deployer `SP14CTSJ…8KS2` | unchanged: the treasury bridge key |
| `compliance-officer` | deployer `SP14CTSJ…8KS2` | `SP2J7CQBA1X225FNNQH5JDPXNV9R6J6R5DX5AXHQ9` |
| `blocked-property-account` | deployer `SP14CTSJ…8KS2` | `SP1WFBS3FDQ6PW5QHSS951RY20A4YHFVWC1Q5YNB3` |

### Verify it yourself

The deployed source is byte-for-byte the file in this repository, and every role is readable on-chain without a key:

```bash
# source published on mainnet vs. this repository
curl -s https://api.hiro.so/v2/contracts/source/SP14CTSJZNKZ7YTR6C84368J2QXRW8RC20GSQ8KS2/qusd-v2 | jq -rj .source | shasum -a 256
shasum -a 256 contracts/qusd-v2.clar

# live state
node scripts/call.mjs get-total-supply --read
node scripts/call.mjs get-owner --read
node scripts/call.mjs get-minter --read
node scripts/call.mjs get-compliance-officer --read
node scripts/call.mjs get-blocked-property-account --read
node scripts/call.mjs is-paused --read
```

## How QUSD fits QvaPay

Every credited deposit on qvapay.com **mints** QUSD and every completed withdrawal **burns** it, so that on-chain supply tracks the sum of customer balances. The treasury bridge (TronDealer) is the only caller of `mint` / `burn`; customers hold QUSD on the QvaPay ledger, and can withdraw it to a self-custody Stacks wallet or deposit it back with a plain SIP-010 transfer to or from the treasury.

```mermaid
flowchart LR
    subgraph qvapay["qvapay.com"]
        L[("Ledger<br/>users.balance")]
        Q["qusd_ledger<br/>mint · burn rows"]
        R["/transparency/qusd<br/>monthly reserve report"]
    end
    subgraph treasury["Treasury bridge"]
        T["TronDealer<br/>/stx/mint · /stx/burn"]
    end
    subgraph stacks["Stacks mainnet"]
        C{{"qusd-v2<br/>SIP-010"}}
        B[("blocked-property<br/>account")]
    end
    L -- deposit credited --> Q
    L -- withdrawal paid --> Q
    Q -- signed by minter --> T
    T -- "mint-memo · burn-memo" --> C
    C -- get-total-supply --> R
    CCO(["Compliance officer"]) -- "block · seize · burn-by-order · pause" --> C
    C -- seize --> B
    OWN(["Owner · cold key"]) -- "set-minter · set-compliance-officer · transfer-ownership" --> C
```

## Why a v2

Clarity contracts are immutable. The v1 contract is a textbook SIP-010: open transfers, owner-only mint/burn, one key for everything and no way to rotate it. The [GENIUS Act](https://www.congress.gov/119/plaws/publ27/PLAW-119publ27.htm) (Pub. L. 119-27, § 4(a)(6)) requires a payment stablecoin issuer to have the **technological capability to seize, freeze, burn or prevent the transfer** of its stablecoin under a lawful order. `qusd-v2` adds exactly that and nothing else, and keeps the v1 `mint` / `burn` signatures so the treasury bridge is untouched.

| Capability | `QUSD` (v1) | `qusd-v2` |
|---|:---:|:---:|
| SIP-010 `transfer` | open | refused while paused or when either party is blocked |
| Mint | owner | `minter` role, refused to blocked recipients |
| Burn | owner, from **any** holder | `minter`, only from its **own** balance |
| Freeze (blocklist) | — | `block-principal` / `unblock-principal` |
| Seize | — | `seize` → blocked-property account (31 CFR § 501.603) |
| Burn under lawful order | — | `burn-by-order` (blocked holders only) |
| Pause | — | `pause` / `unpause`; compliance actions keep working |
| Owner rotation | impossible | two-step `transfer-ownership` → `accept-ownership` |
| Separation of duties | one key | owner · minter · compliance-officer · blocked-property-account |
| Ledger reconciliation | — | `mint-memo` / `burn-memo` carry a 34-byte reference |
| Auditability | memo only | structured `print` event on every state change |

Obligation-by-obligation mapping: [docs/genius-compliance.md](docs/genius-compliance.md). Public status page: [qvapay.com/transparency/genius](https://www.qvapay.com/transparency/genius).

## Contract interface

### SIP-010

| Function | Notes |
|---|---|
| `transfer (amount uint) (sender principal) (recipient principal) (memo (optional (buff 34)))` | `tx-sender` must be `sender`; refused while paused or if either party is blocked |
| `get-name` · `get-symbol` · `get-decimals` · `get-balance (who)` · `get-total-supply` · `get-token-uri` | read-only |

### Issuance — `minter`

| Function | Notes |
|---|---|
| `mint (amount) (recipient)` | v1 signature. Refused while paused or to a blocked recipient |
| `mint-memo (amount) (recipient) (memo)` | same, with a ledger reference in the event |
| `burn (amount) (sender)` | v1 signature. `sender` **must be the minter itself** |
| `burn-memo (amount) (sender) (memo)` | same, with reference |

### Compliance — `compliance-officer` (the owner can always act too)

| Function | Notes |
|---|---|
| `block-principal (who) (reason (string-ascii 64))` | freeze in both directions; `reason` is an internal case id, never the order text |
| `unblock-principal (who)` | requires a prior block |
| `seize (who) (amount) (order-ref)` | blocked holder → blocked-property account; supply unchanged |
| `burn-by-order (who) (amount) (order-ref)` | blocked holder only; supply decreases |
| `pause` / `unpause` | stops transfers and minting; seize / burn-by-order keep working |

### Governance — `contract-owner`

| Function | Notes |
|---|---|
| `transfer-ownership (new-owner)` → `accept-ownership` | two-step; a typo never orphans the contract |
| `set-minter (who)` · `set-compliance-officer (who)` | role rotation |
| `set-blocked-property-account (who)` | the account can never be blocked |
| `set-token-uri` · `set-token-name` · `set-token-symbol` | each emits the SIP-016 `token-metadata-update` notification |

### Read-only

`get-owner` · `get-pending-owner` · `get-minter` · `get-compliance-officer` · `get-blocked-property-account` · `is-paused` · `is-blocked (who)` · `get-block-info (who)` → `(optional { since: uint, reason: (string-ascii 64) })`

## Events

Every state change prints a tuple so the ledger, the OFAC blocked-property report and the monthly reserve disclosure can be rebuilt from chain data alone.

| `event` | Payload |
|---|---|
| `mint` · `burn` | `amount`, `account`, `memo`, `by`, `height` |
| `block` | `account`, `reason`, `by`, `height` |
| `unblock` | `account`, `by`, `height` |
| `seize` | `account`, `amount`, `to`, `order-ref`, `by`, `height` |
| `burn-by-order` | `account`, `amount`, `order-ref`, `by`, `height` |
| `pause` · `unpause` | `by`, `height` |
| `ownership-proposed` · `ownership-accepted` · `set-minter` · `set-compliance-officer` · `set-blocked-property-account` | `account`, `by`, `height` |
| `token-metadata-update` | SIP-016 notification `{ contract-id, token-class: "ft" }` |

`transfer` prints the raw memo when one is supplied (SIP-010 convention).

## Errors

| Code | Constant | When |
|---|---|---|
| `u100` | `ERR-OWNER-ONLY` | governance call by a non-owner; wrong principal accepting ownership |
| `u101` | `ERR-NOT-TOKEN-OWNER` | `transfer` where `tx-sender ≠ sender`; minter burning someone else's balance |
| `u102` | `ERR-NOT-ENOUGH-FUND` | reserved (the FT primitives return `u1` on insufficient balance) |
| `u103` | `ERR-INVALID-PARAMETERS` | zero amount; blocking the blocked-property account |
| `u104` | `ERR-MINTER-ONLY` | mint / burn by a non-minter |
| `u105` | `ERR-PAUSED` | transfer or mint while paused |
| `u106` | `ERR-BLOCKED` | a party is on the blocklist |
| `u107` | `ERR-NOT-BLOCKED` | seize / burn-by-order / unblock on a principal that is not blocked |
| `u108` | `ERR-NO-PENDING-OWNER` | `accept-ownership` with no proposal |
| `u109` | `ERR-COMPLIANCE-ONLY` | compliance call by a principal that is neither officer nor owner |

FT primitive errors propagate unchanged: `u1` insufficient balance, `u2` sender = recipient, `u3` zero amount. Codes `u100`–`u103` are identical to v1.

## Security model

| Threat | Answer |
|---|---|
| Operational (hot) key lost or compromised | The minter can only burn its own balance and cannot touch the blocklist. The owner rotates it with `set-minter`. |
| Owner key lost | v1 had no recovery at all. v2 ownership transfer is two-step and the owner key is meant to stay cold. |
| Sanctioned address receives QUSD | `block-principal` freezes it both ways; `seize` moves the property to the blocked-property account without changing supply; the § 501.603(b) report is built from `seize` events. |
| Order to destroy tokens | `burn-by-order` on a blocked holder, with the order reference in the event. |
| Incident | `pause` halts transfers and issuance; lawful-order actions keep working. |
| Mint to a wrong address | `block-principal` + `seize` recovers it into the blocked-property account. |

The 18 v2 tests in [`tests/qusd-v2.test.ts`](tests/qusd-v2.test.ts) exercise every role boundary, both blocklist directions, seize / burn-by-order preconditions, pause semantics and the two-step ownership flow.

## Integrating QUSD

For wallets, explorers and exchanges:

- **Amounts** are integers in base units: 1 QUSD = `u100000000` (8 decimals).
- **Asset identifier** for post-conditions and balance APIs: `SP14CTSJZNKZ7YTR6C84368J2QXRW8RC20GSQ8KS2.qusd-v2::QUSD`.
- **A transfer can be refused.** `(err u105)` means the token is paused and `(err u106)` means the sender or the recipient is blocked. Check `is-paused` and `is-blocked` before crediting a deposit address.
- **Seizures move balances without the holder signing.** Index the `seize` and `burn-by-order` events, not only `transfer`.
- **Metadata** follows SIP-016: `get-token-uri` returns [`https://qvapay.com/qusd.json`](https://qvapay.com/qusd.json).

```js
import { makeContractCall, broadcastTransaction, Cl, Pc, PostConditionMode } from '@stacks/transactions'

const QUSD = 'SP14CTSJZNKZ7YTR6C84368J2QXRW8RC20GSQ8KS2.qusd-v2'
const amount = 150_000_000n // 1.5 QUSD

const tx = await makeContractCall({
	contractAddress: QUSD.split('.')[0],
	contractName: 'qusd-v2',
	functionName: 'transfer',
	functionArgs: [Cl.uint(amount), Cl.principal(sender), Cl.principal(recipient), Cl.none()],
	postConditions: [Pc.principal(sender).willSendEq(amount).ft(QUSD, 'QUSD')],
	postConditionMode: PostConditionMode.Deny,
	senderKey,
	network: 'mainnet',
})
await broadcastTransaction({ transaction: tx, network: 'mainnet' })
```

```bash
# balance of any address, no key needed
node scripts/call.mjs get-balance SP… --read
node scripts/call.mjs is-blocked SP… --read
```

## Quick start

Requires Node.js ≥ 22.12. The test runner ships its own simnet; the `clarinet` CLI (4.3 or later, older releases cannot read the `epoch = "4.1"` manifest) is only needed for `clarinet check` and the console.

```bash
git clone https://github.com/qvapay/QUSD.git && cd QUSD/stacks-old
npm install
npm test               # 28 tests across the three contracts
npm run test:report    # + coverage and cost report
```

```bash
brew install clarinet  # optional, 4.3 or later
clarinet check         # static analysis
clarinet console       # REPL on simnet
```

```clarity
;; in clarinet console — deployer holds every role
(contract-call? .qusd-v2 mint u100000000 tx-sender)                         ;; 1 QUSD
(contract-call? .qusd-v2 block-principal 'ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5 "CASE-1")
(contract-call? .qusd-v2 is-blocked 'ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5)  ;; (ok true)
(contract-call? .qusd-v2 get-total-supply)                                 ;; (ok u100000000)
```

`npm test` regenerates `deployments/default.simnet-plan.yaml` from `Clarinet.toml`; commit that change when you add a contract.

## Deployment

`qusd-v2` is published (see [Mainnet status](#mainnet-status)). The remaining steps, from assigning roles to switching the treasury bridge, are in the runbook: [docs/deploy-v2.md](docs/deploy-v2.md).

The contract was published with [`scripts/publish.mjs`](scripts/publish.mjs). Since Stacks 4.1 the network rejects a publish that pins a Clarity version and gives every new contract Clarity 7, so the script sends the unversioned payload; `clarinet deployments apply` with the saved plans no longer works.

Roles, v1 retirement, the initial mint and the ownership rotation are signed with [`scripts/call.mjs`](scripts/call.mjs):

```bash
node scripts/call.mjs set-compliance-officer SP2J7CQBA1X225FNNQH5JDPXNV9R6J6R5DX5AXHQ9 --wait
node scripts/call.mjs get-total-supply --read --v1            # read v1 amounts live before burning
node scripts/call.mjs burn u<amount> SP<holder> --v1 --wait
node scripts/call.mjs mint-memo u<amount> SP14CTSJZNKZ7YTR6C84368J2QXRW8RC20GSQ8KS2 0x<cut-off reference> --wait
node scripts/call.mjs get-owner --read
```

Both scripts read the signing key from the environment, either `STX_PRIVATE_KEY` (hex) or `STX_MNEMONIC` (the wallet's seed phrase, with `STX_ACCOUNT` for an account other than the first; see [`scripts/key.mjs`](scripts/key.mjs)), and target mainnet unless `--testnet` is passed. Load it with `read -s STX_MNEMONIC && export STX_MNEMONIC` so it never lands in the shell history or in a file. Add `--dry` to build a transaction without broadcasting it, `--wait` to block until it confirms (calls signed by one key must go serially), `--read` for read-only functions and `--contract=<address>` to target a rehearsal deployment. Pause the treasury bridge before any manual transaction from the deployer key: it signs with the same key and nonce.

## Repository layout

```
contracts/
  QUSD.clar              v1 — on mainnet since June 2025, immutable, being retired
  qusd-v2.clar           v2 — GENIUS controls, on mainnet since 27 Dec 2026, immutable
  qusd-notifier.clar     SIP-016 metadata refresh helper (not deployed)
tests/                   vitest + @stacks/clarinet-sdk — 28 tests
deployments/             Clarinet plans: simnet · devnet · testnet · mainnet
scripts/publish.mjs      publish qusd-v2 (unversioned payload, Clarity 7)
scripts/key.mjs          signing key from STX_PRIVATE_KEY or STX_MNEMONIC
scripts/call.mjs         sign & broadcast contract calls from the CLI
docs/
  genius-compliance.md   GENIUS Act obligations ↔ contract mechanisms
  deploy-v2.md           mainnet deployment, step by step
  migration-v1-to-v2.md  retire v1 to zero, initial mint, ledger go-live
../assets/               brand kit — cover, logo in 4 sizes, Pixelmator source (see Brand assets)
qusd.json                token metadata served at https://qvapay.com/qusd.json
```

## Brand assets

| File | Size | Use |
|---|---|---|
| [`assets/cover.jpg`](../assets/cover.jpg) | 1600 × 900 | README banner, social preview |
| [`assets/cover-4096.png`](../assets/cover-4096.png) | 4096 × 2304 | print, press, full-resolution source |
| [`assets/QUSD.png`](../assets/QUSD.png) | 1000 × 1000, square | canonical token image (`qusd.json` → `https://qvapay.com/qusd.png`) |
| [`assets/logo-512-rounded.png`](../assets/logo-512-rounded.png) | 512 × 512, rounded square | app icon, token lists |
| [`assets/logo-512-circle.png`](../assets/logo-512-circle.png) | 512 × 512, circle | explorers and wallets (coin format) |
| [`assets/logo-100-circle.png`](../assets/logo-100-circle.png) | 100 × 100, circle | emoji, chat avatars |
| [`assets/QUSD.pxd`](../assets/QUSD.pxd) | — | Pixelmator Pro source |
| [`assets/QUSD.svg`](../assets/QUSD.svg) | 1000 × 1000 | raster wrapped in SVG, **not a real vector** |
| [`assets/QUSD-icon.svg`](../assets/QUSD-icon.svg) | 32 × 32, circle | real vector, traced from `QUSD.png`: block explorers and token lists that ask for SVG |

Colour: `#6759EF` background, white symbol. QUSD is a QvaPay, Inc. trademark; use the assets to reference the token, never to imply endorsement.

## Documentation

| | |
|---|---|
| [GENIUS Act compliance](https://www.qvapay.com/transparency/genius) | the 22 obligations of Pub. L. 119-27, status of each |
| [Monthly reserve disclosure](https://www.qvapay.com/transparency/qusd) | outstanding QUSD, reserve composition, redemption policy |
| [Compliance program](https://www.qvapay.com/transparency) | BSA/AML, OFAC screening, Travel Rule, SAR |
| [Permitted fund flows](https://www.qvapay.com/fund-flows) | how QUSD is created, moved and burned |
| [SIP-010](https://github.com/stacksgov/sips/blob/main/sips/sip-010/sip-010-fungible-token-standard.md) · [SIP-016](https://github.com/stacksgov/sips/blob/main/sips/sip-016/sip-016-token-metadata.md) | the standards this token implements |
| [Clarinet](https://docs.hiro.so/stacks/clarinet) · [Clarity](https://docs.stacks.co/clarity) | tooling and language |

## License

ISC © QvaPay, Inc.

<div align="center">
<sub>Built by <a href="https://qvapay.com">QvaPay</a> on <a href="https://stacks.co">Stacks</a>, secured by Bitcoin.</sub>
</div>
