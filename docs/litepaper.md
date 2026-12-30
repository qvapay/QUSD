# QUSD on BNB Smart Chain: litepaper

Version 0.2 · draft for comment · 30 December 2026

QUSD is a US dollar stablecoin issued by QvaPay, Inc. that works as the dollar balance of a self-custody account on BNB Smart Chain. Users hold it in their own wallet, swap it against USDT, trade it peer to peer for local money through an on-chain escrow, and never need BNB to pay gas. The token is live on BSC mainnet; the escrow is written and tested but not yet deployed.

> QUSD is not legal tender, not a deposit, not FDIC-insured and not issued or backed by the U.S. government. Holding QUSD earns no interest or yield.

This document explains the project in prose. The contract interface, the commands and the deployment record are in the [README](../README.md).

## Contents

- [The problem](#the-problem)
- [What is live today](#what-is-live-today)
- [How a trade settles](#how-a-trade-settles)
- [The token](#the-token)
- [P2P escrow](#p2p-escrow)
- [Sponsored gas](#sponsored-gas)
- [Swap and liquidity](#swap-and-liquidity)
- [Compliance, reserves and redemption](#compliance-reserves-and-redemption)
- [The account layer](#the-account-layer)
- [Security and known limits](#security-and-known-limits)
- [Roadmap](#roadmap)
- [Open decisions](#open-decisions)
- [About QvaPay](#about-qvapay)

## The problem

People in QvaPay's markets already save and get paid in digital dollars, but those dollars sit on a custodian's ledger, QvaPay's included.

- A custodial balance only moves where the custodian lets it. It cannot be swapped on a DEX or paid to a stranger's wallet.
- Turning digital dollars into local money, and back, runs through platforms that hold the funds while the trade happens.
- On-chain alternatives ask the user to buy a gas token first, a hard first step for someone who only wants dollars.

QUSD on BSC moves the balance to the user's own wallet and keeps what a regulated issuer needs: redemption at par, the ability to freeze and seize under a lawful order, and a full on-chain record.

## What is live today

The token is on BSC mainnet, and the contracts for gasless use and P2P trading are written and tested. The platform services around them are the work ahead.

| Piece | Status on 28 December 2026 |
|---|---|
| QUSD token | Live on BSC mainnet since 27 December 2026 at [`0x3CeFc72C4d7c07C4158D9BE1c0AE056eF71fF637`](https://bscscan.com/address/0x3CeFc72C4d7c07C4158D9BE1c0AE056eF71fF637), source verified on BscScan and Sourcify ([record](../evm/docs/deployments.md)). First 100 QUSD issued on 28 December. Not audited; role keys provisional |
| P2P escrow | Contract and 20 tests written; not deployed |
| Sponsored gas | Built into the token (EIP-2612 `permit`) and the escrow (ERC-2771). Relayer and forwarder not deployed |
| Swap | Pool script rehearsed against PancakeSwap v3 on a fork of BSC mainnet. Pool not created |
| Ramp between a QvaPay balance and a BSC wallet | Not started |
| QUSD on Stacks | In circulation; no new development |

On that date the suite had 54 Foundry tests, plus 16 that run on a fork of BSC mainnet.

## How a trade settles

The QUSD is locked on-chain before any money moves. Neither wallet needs BNB: a relayer pays the gas.

```mermaid
sequenceDiagram
    autonumber
    participant S as Seller wallet
    participant E as QusdP2PEscrow on BSC
    participant B as Buyer wallet
    S->>E: open, locks the QUSD with a signed permit
    B->>E: take, the payment window starts
    B-->>S: pays local money, bank to bank, off-chain
    B->>E: markPaid, the seller can no longer cancel
    S->>E: release
    E->>B: QUSD, amount minus the fee
    Note over S,B: Once a trade is marked paid, either party can dispute.<br/>The arbiter can only send the QUSD to the buyer or back to the seller.
```

The seller's QUSD is locked before the buyer sends any money. Once the buyer marks the trade paid, the seller can no longer cancel: the only options are to release or to dispute. The bank transfer itself never passes through the contract.

## The token

[`QUSD.sol`](../evm/src/QUSD.sol) is an ERC-20 with 8 decimals behind a UUPS proxy, written for a token that has to obey lawful orders and still trade on an AMM.

- **Roles.** A cold owner rotates roles, sets the mint allowance and upgrades the logic. A minter issues up to that allowance and can burn only its own balance. A compliance officer can block, seize, burn under an order and pause. A blocked-property account receives seized tokens.
- **A freeze that holds everywhere.** The rules sit in the transfer hook, so a blocked address cannot send, receive, approve or be approved, whether it acts from a wallet, through an AMM pool or through the escrow.
- **Bounded minting.** The minter can create at most the remaining mint allowance, which starts at zero and only the owner raises.
- **Gasless approvals.** EIP-2612 `permit` lets a holder approve with a signature.
- **Upgradeable on purpose.** The address never changes, and only the owner can point it at new logic. The FinCEN rule on blocking, freezing and rejecting is still a proposal, and an immutable token could not gain a capability later.
- **Auditable from events.** Mints, burns, blocks and seizures emit events with a ledger memo or an order reference.

## P2P escrow

[`QusdP2PEscrow.sol`](../evm/src/QusdP2PEscrow.sol) holds the seller's QUSD while the buyer pays in local money outside the chain.

- **States.** A trade is Open, Taken, Paid and then Released. It can end Cancelled, or go Disputed and end Resolved.
- **The seller cannot pull out after payment.** Once the buyer marks the trade paid, only the buyer can cancel.
- **A narrow arbiter.** It acts only on trades a party disputed, and can only send the QUSD to the buyer or back to the seller.
- **Bounded parameters.** The fee is at most 1% and is taken on release. The payment window runs from 10 minutes to 7 days. The owner sets a cap per trade. A trade keeps the fee in force when it was opened.
- **Always solvent.** The tests hold the invariant that the escrow's QUSD balance equals the total locked in open trades.
- **Closing without hostages.** The owner can stop new trades, and open ones still settle.
- **Terms as evidence.** Each trade stores a hash of the off-chain offer (currency, rate, payment method), which is the reference in a dispute.

## Sponsored gas

Users never need BNB.

- **Approvals** use EIP-2612. `openWithPermit` locks QUSD in the escrow in one sponsored transaction.
- **Escrow calls** use ERC-2771: the user signs, a relayer submits through OpenZeppelin's forwarder, and the escrow reads the signer as the sender.
- **The token does not trust the forwarder.** Only the escrow does, so a forwarder fault cannot move anyone's QUSD.
- **Not solved yet.** USDT on BSC has no `permit`, so a first swap from USDT to QUSD needs BNB once, or a delegated account (EIP-7702).

## Swap and liquidity

QUSD trades against USDT in a PancakeSwap v3 pool in the 0.01% fee tier, with no swap contract of our own.

A [test on a fork of BSC mainnet](../evm/test/fork/PancakeV3.fork.t.sol) creates the pool at par, seeds about 50,000 on each side in a ±0.1% range and swaps 500 in each direction at a total cost of about 0.01%. The same test blocks a user and shows the swap reverting. With a seed of 1,000 on each side, a swap of 500 costs about 0.035%.

The pool does not exist on mainnet yet, and the liquidity policy is not set. The plan is to seed it with QvaPay's own capital, not with reserves.

## Compliance, reserves and redemption

Controls are per address and live in the token, so they follow QUSD into a pool and into the escrow.

- **Freeze and seize.** The compliance officer can block an address, move its balance to the blocked-property account or burn it under an order. Each action records an order reference.
- **In the escrow.** No payout leaves while the seller or the buyer is blocked, and one trade can be seized without touching the others.
- **A known limit.** Inside a third-party contract the token can only freeze the contract as a whole. Blocking a liquidity provider stops withdrawals to that wallet, but not a transfer of the position.
- **Mapping to the GENIUS Act.** [`genius-compliance.md`](../evm/docs/genius-compliance.md) maps each obligation to its mechanism and its test. It is an engineering document that counsel and the compliance officer have not yet reviewed.
- **Redemption.** 1 QUSD is redeemable for 1 USD at par through any enabled withdrawal rail. The policy is published at [qvapay.com/transparency/qusd](https://www.qvapay.com/transparency/qusd).
- **Reserves.** The same page publishes the reserve methodology and commits to a monthly report certified by the CEO and the Chief Compliance Officer. The first report is not yet published, and there is no third-party attestation yet.

Whether the escrow is open to any wallet or only to verified wallets is an open decision.

## The account layer

QUSD on BSC is the base of a self-custody account inside QvaPay Wallet. The ramp, the wallet integration and payments are planned work, not built yet.

- **Balance.** QUSD at the user's own address, with USDT one swap away.
- **Ramp.** A withdrawal moves a QvaPay balance to the user's BSC wallet, and a deposit brings it back. The treasury transfers existing QUSD, so the liability stays matched, and the destination wallet is screened before a withdrawal.
- **Cash in and cash out.** P2P trades through the escrow, against local money.
- **Pay.** A signed `permit` lets a store or a service collect an exact amount with no gas, which fits mobile top-ups, eSIMs, gift cards and store checkout.
- **For other builders.** The contracts, the tests and the integration notes are public. A wallet or dApp on BNB Chain can list QUSD, route through the pool or open trades on the escrow.

## Security and known limits

Neither contract has been audited, and the owner key is a single hardware wallet today.

| Threat | Answer |
|---|---|
| Minter key stolen | It can mint at most the remaining allowance and cannot touch other balances or the blocklist. The owner rotates it. |
| Compliance key stolen | It can block an account and seize or burn its balance. The owner rotates the key and the minter can re-issue, but only after the fact. |
| Owner key stolen | Full control: it can rotate every role and replace the logic. That is why it is a cold key, and why a multisig and a timelock are an open decision. |
| Sanctioned address trades on the DEX or the escrow | The rules run on every transfer, so the swap reverts. The escrow refuses to pay out, and that one trade can be seized. |
| Forwarder or relayer compromised | Only the escrow trusts the forwarder, and a relayer cannot act for a user who did not sign. |

Before issuing at scale: an external audit of the token and the escrow, definitive keys for the minter, the compliance officer and the blocked-property account, and written sign-off from the compliance officer.

## Roadmap

Six phases, each with an exit criterion. A phase does not start on mainnet until the one before it meets its criterion. The full plan, in Spanish, is [`evm/ROADMAP.md`](../evm/ROADMAP.md).

| Phase | Delivers | Status on 28 December 2026 |
|---|---|---|
| 1. Token | QUSD with freeze, seize and pause controls on mainnet | Deployed, verified, first issuance done. Pending: audit, definitive keys, legal review |
| 2. Ramp | Movement between a QvaPay balance and a BSC wallet | Not started |
| 3. Sponsored gas | Relayer and forwarder | Contract side done; relayer pending |
| 4. Swap and liquidity | QUSD/USDT pool on PancakeSwap v3 | Script rehearsed on a fork; pool not created |
| 5. P2P | Escrow on mainnet with a per-trade cap | Contract and tests done. Pending: front-end, indexer, dispute operations, audit |
| 6. Base | The same contracts on Base | After phase 5 |

## Open decisions

Six decisions are still open. The first four should close before issuing at scale, and the last two block the escrow's deployment.

- Who can upgrade the token, and how fast: a multisig owner, a timelock.
- Who holds each role on BSC.
- The mint allowance policy: how much, and how often the owner tops it up.
- The main issuance chain, BSC or Stacks, which defines how the reserve report adds up supply.
- P2P access: any wallet, or verified wallets only.
- Who the arbiter is: a key different from the owner and the compliance officer.

## About QvaPay

QvaPay, Inc. is a U.S. company incorporated in Delaware and registered with FinCEN as a Money Services Business. Since March 2020 it has run a peer-to-peer market for digital dollars and a payments app for the Cuban diaspora, their families and users across Latin America, with about 140,000 users and more than $100M processed.

The code is public under the ISC licence at [github.com/qvapay/QUSD](https://github.com/qvapay/QUSD).
