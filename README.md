<div align="center">

<img src="assets/cover.jpg" alt="QUSD — QvaPay USD" width="100%" />

# QUSD · QvaPay USD

**The USD stablecoin of QvaPay, Inc. 1 QUSD = 1 USD, redeemable at par. Now being built for BNB Smart Chain.**

[![tests](https://github.com/qvapay/QUSD/actions/workflows/test.yml/badge.svg)](https://github.com/qvapay/QUSD/actions/workflows/test.yml)
[![BNB Smart Chain](https://img.shields.io/badge/BNB%20Smart%20Chain-live%20on%20mainnet-f0b90b?logo=bnbchain&logoColor=white)](https://bscscan.com/address/0x3CeFc72C4d7c07C4158D9BE1c0AE056eF71fF637)
[![Solidity 0.8.28](https://img.shields.io/badge/Solidity-0.8.28-363636?logo=solidity&logoColor=white)](evm/foundry.toml)
[![ERC-20](https://img.shields.io/badge/ERC--20-EIP--2612%20permit-627eea)](https://eips.ethereum.org/EIPS/eip-2612)
[![GENIUS Act](https://img.shields.io/badge/GENIUS%20Act-%C2%A7%204(a)(6)%20controls-2ea043)](evm/docs/genius-compliance.md)
[![54 tests](https://img.shields.io/badge/forge-54%20tests%20passing-2ea043)](evm/test)
[![Stacks](https://img.shields.io/badge/Stacks-qusd--v2%20live-5546ff?logo=stacks&logoColor=white)](stacks-old/README.md)
[![License: ISC](https://img.shields.io/badge/license-ISC-blue.svg)](#license)

[**Litepaper**](docs/litepaper.md) ·
[**Roadmap**](evm/ROADMAP.md) ·
[**GENIUS Act mapping**](evm/docs/genius-compliance.md) ·
[**Reserve disclosure**](https://www.qvapay.com/transparency/qusd) ·
[**Compliance program**](https://www.qvapay.com/transparency) ·
[**QUSD on Stacks**](stacks-old/README.md)

</div>

---

> QUSD is not legal tender, not a deposit, not FDIC-insured and not issued or backed by the U.S. government. Holding QUSD earns no interest or yield.

> [!IMPORTANT]
> **QUSD on BNB Smart Chain is [`0x3CeFc72C4d7c07C4158D9BE1c0AE056eF71fF637`](https://bscscan.com/address/0x3CeFc72C4d7c07C4158D9BE1c0AE056eF71fF637).** It was deployed on 27 December 2026 and its source is verified on BscScan and Sourcify ([record](evm/docs/deployments.md)). **Issuance on BSC started on 28 December 2026 (UTC)** with a first 100 QUSD; the live supply is `totalSupply()` on the token. The contract is not audited, and its minter, compliance-officer and blocked-property keys are still provisional. Any other token on BSC that uses the QUSD name is not issued by QvaPay. QUSD also circulates on Stacks: see [QUSD on Stacks](#qusd-on-stacks).

## Contents

- [At a glance](#at-a-glance)
- [Why BNB Smart Chain](#why-bnb-smart-chain)
- [How the pieces fit](#how-the-pieces-fit)
- [Roadmap](#roadmap)
- [The token: `QUSD.sol`](#the-token-qusdsol)
- [P2P escrow: `QusdP2PEscrow.sol`](#p2p-escrow-qusdp2pescrowsol)
- [Sponsored gas](#sponsored-gas)
- [Swap and liquidity](#swap-and-liquidity)
- [Security model](#security-model)
- [Quick start](#quick-start)
- [Integrating QUSD](#integrating-qusd)
- [Deployment](#deployment)
- [QUSD on Stacks](#qusd-on-stacks)
- [Repository layout](#repository-layout)
- [Brand assets](#brand-assets)
- [Documentation](#documentation)

## At a glance

| | |
|---|---|
| Name · symbol · decimals | `QvaPayUSD` · `QUSD` · **8** (not 18) |
| Issuer | QvaPay, Inc. — FinCEN-registered MSB, BSA ID 31000329382692 |
| Peg · redemption | 1 QUSD = 1 USD, at par, through any enabled withdrawal rail |
| Target network | BNB Smart Chain, chain id 56 |
| Standards | ERC-20 · EIP-2612 `permit` · UUPS proxy (ERC-1967, ERC-1822) · ERC-2771 meta-transactions (escrow only) |
| Toolchain | Foundry · Solidity 0.8.28 · OpenZeppelin Contracts 5.4 |
| BSC address | [`0x3CeFc72C4d7c07C4158D9BE1c0AE056eF71fF637`](https://bscscan.com/address/0x3CeFc72C4d7c07C4158D9BE1c0AE056eF71fF637) (proxy). Issuance started on 28 December 2026 |
| Stacks | [`SP14CTSJZNKZ7YTR6C84368J2QXRW8RC20GSQ8KS2.qusd-v2`](https://explorer.hiro.so/txid/SP14CTSJZNKZ7YTR6C84368J2QXRW8RC20GSQ8KS2.qusd-v2?chain=mainnet) and [`.QUSD`](https://explorer.hiro.so/token/SP14CTSJZNKZ7YTR6C84368J2QXRW8RC20GSQ8KS2.QUSD) (v1), both live |
| Outstanding QUSD | published monthly at [qvapay.com/transparency/qusd](https://www.qvapay.com/transparency/qusd) |

## Why BNB Smart Chain

QvaPay wants the money side of the platform to behave like a DEX: users hold QUSD in their own wallet, swap it, provide liquidity and trade it peer to peer for fiat, without ever buying a gas token. On 27 December 2026 that work moved from Stacks to BSC.

| | |
|---|---|
| Cost and speed | fees under a cent and sub-second blocks, so a P2P trade settles while the two people are still chatting |
| Liquidity | USDT is where QvaPay's users already are, and a QUSD / USDT pool can be opened on PancakeSwap v3 without asking anyone for a listing |
| Compliance survives the DEX | the freeze and seize rules sit inside the token's transfer hook, so they apply inside an AMM pool and inside the escrow, not only between wallets |
| Sponsored gas | `permit` and ERC-2771 are standard on EVM: users sign, a relayer pays |
| Portability | the same Solidity deploys to Base later (phase 6) |

The peer-to-peer escrow was first designed for Stacks and turned out more complex than the EVM version. Whether BSC also becomes the **main issuance chain**, replacing Stacks, is still an open decision: see [Roadmap](#roadmap).

## How the pieces fit

```mermaid
flowchart LR
    subgraph qvapay["qvapay.com"]
        L[("Ledger")]
        T["Treasury bridge<br/>minter key"]
        RL["Relayer<br/>pays the gas"]
        R["/transparency/qusd<br/>reserve report"]
    end
    subgraph bsc["BNB Smart Chain"]
        C{{"QUSD<br/>ERC-20"}}
        E["QusdP2PEscrow"]
        F["ERC2771Forwarder"]
        P["PancakeSwap v3<br/>QUSD / USDT"]
        B[("blocked-property<br/>account")]
    end
    U(["User wallet<br/>holds no BNB"])
    L -. "deposit credited · withdrawal paid" .-> T
    T -. "mintMemo · burnMemo" .-> C
    U -. "signs" .-> RL
    RL -.-> F
    F --> E
    E -- "locks · releases" --> C
    U -- "swap · add liquidity" --> P
    P --- C
    CCO(["Compliance officer"]) -- "block · seize · burnByOrder · pause" --> C
    CCO -- "seizeTrade" --> E
    C -- "seize" --> B
    OWN(["Owner · cold key"]) -- "roles · mint allowance · upgrade" --> C
    C -. "totalSupply" .-> R
```

Solid lines are contracts in this repository, with tests. Dotted lines are the platform side (treasury bridge, relayer, reserve report): it lives in another repository and is not built for BSC yet.

## Roadmap

Full plan with exit criteria, in Spanish: [`evm/ROADMAP.md`](evm/ROADMAP.md). Status on 27 December 2026:

| Phase | Delivers | Status |
|---|---|---|
| 1 | GENIUS-compatible QUSD token on mainnet | deployed, source verified, first 100 QUSD issued · pending: 4 decisions, definitive role keys, legal review and audit |
| 2 | Ramp between the QvaPay balance and a BSC wallet | not started (platform side) |
| 3 | Sponsored gas | contract side done · relayer pending |
| 4 | Swap and liquidity on PancakeSwap v3 | pool script written and rehearsed on a mainnet fork · pool not created yet · liquidity policy pending |
| 5 | P2P with escrow | contract and tests done · 2 decisions, front-end and dispute operations pending |
| 6 | Base | same code, after phase 5 |

Decisions. The four open ones about the token are still open after the first issuance and should be closed before issuing at scale; the last two block the escrow's deployment:

- [x] **Upgradeable or immutable token**: upgradeable, decided on 27 December 2026. The FinCEN rule on blocking, freezing and rejecting is still a proposal, and an immutable token cannot gain a capability later.
- [ ] **Who can upgrade, and how fast**: whether the owner is a multisig, and whether upgrades wait behind a timelock.
- [ ] **Who holds each role on BSC.**
- [ ] **Mint allowance policy**: how much, and how often the cold owner tops it up.
- [ ] **Main issuance chain**: BSC or Stacks. It defines how the reserve report adds up supply.
- [ ] **P2P access**: open to any wallet, or verified wallets only.
- [ ] **Who the arbiter is**: a key different from the owner and the compliance officer.

## The token: `QUSD.sol`

[`evm/src/QUSD.sol`](evm/src/QUSD.sol) is the ERC-20 counterpart of `qusd-v2` on Stacks: the same four roles and the same rules, plus what a token that trades on an AMM needs. It is the logic behind a UUPS proxy: the proxy's address is the token and never changes, and only the owner can point it at new logic.

| Role | Key | Can do |
|---|---|---|
| `owner` | cold | rotate every role, set the mint allowance, upgrade the logic. Two-step transfer; cannot be renounced |
| `minter` | operational (treasury bridge) | mint up to the allowance; burn **only its own** balance |
| `complianceOfficer` | compliance | block, unblock, seize, burn under an order, pause. The owner can act too |
| `blockedPropertyAccount` | custody | receives seized tokens (31 CFR § 501.603). Holds no permission and can never be blocked |

| Capability | `qusd-v2` (Stacks) | `QUSD.sol` (BSC) |
|---|:---:|:---:|
| Freeze, seize, burn under order, pause | yes | yes |
| Four roles, two-step ownership | yes | yes, and ownership cannot be renounced |
| Blocked account can approve or be approved | n/a (no allowances) | **no**: `approve`, `permit` and older allowances are all refused |
| Blocked minter can burn | yes | **no**: frozen tokens only leave under an order |
| Mint cap | none | `mintAllowance`, starts at 0, only the owner sets it |
| Gasless approval | — | EIP-2612 `permit` |
| Name, symbol or URI setters | yes | none: `permit` signatures are bound to the name |
| Ledger reference on mint and burn | 34-byte memo | `bytes32` memo |
| Can gain a capability later | no: a new contract and a migration | yes: UUPS upgrade, owner only, same address |

### Interface

| Function | Caller | Notes |
|---|---|---|
| `transfer` · `transferFrom` · `approve` · `permit` | holder | refused while paused, or when the caller, sender or recipient is blocked. Sending to the token contract itself is refused |
| `mint(to, amount)` · `mintMemo(to, amount, memo)` | minter | spends `mintAllowance`; refused while paused or to a blocked recipient |
| `burn(amount)` · `burnMemo(amount, memo)` | minter | own balance only; works while paused; refused if the minter is blocked |
| `blockAccount(account, reason)` · `unblockAccount(account)` | compliance | `reason` is an internal case id, never the order text |
| `seize(account, amount, orderRef)` | compliance | blocked account → blocked-property account; supply unchanged; works while paused |
| `burnByOrder(account, amount, orderRef)` | compliance | blocked account only; supply decreases; works while paused |
| `pause()` · `unpause()` | compliance | stops transfers and minting; seizures and burns keep working |
| `setMinter` · `setComplianceOfficer` · `setBlockedPropertyAccount` · `setMintAllowance` | owner | `setMintAllowance` sets the remaining amount, it does not add |
| `transferOwnership(newOwner)` → `acceptOwnership()` | owner, then new owner | two-step; `renounceOwnership` always reverts |
| `upgradeToAndCall(newLogic, data)` | owner | points the proxy at new logic, which must itself be UUPS. Balances, roles, the blocklist and `permit` signatures survive; works while paused |
| `initialize(owner)` | deployer | once, in the transaction that creates the proxy. The logic contract cannot be initialized |

Views: `minter` · `complianceOfficer` · `blockedPropertyAccount` · `paused` · `mintAllowance` · `isBlocked(account)` · `blockedSince(account)` · `owner` · `pendingOwner`, plus the ERC-20 and EIP-2612 getters.

### Events

Every state change emits an event, so the ledger, the OFAC blocked-property report and the monthly reserve disclosure can be rebuilt from chain data alone. Mints, burns, seizures and order burns also emit the standard ERC-20 `Transfer`.

| Event | Payload |
|---|---|
| `Mint` · `Burn` | `account`, `amount`, `memo`, `by` |
| `Blocked` | `account`, `reason`, `by` |
| `Unblocked` | `account`, `by` |
| `Seized` | `account`, `amount`, `to`, `orderRef`, `by` |
| `BurnedByOrder` | `account`, `amount`, `orderRef`, `by` |
| `Paused` · `Unpaused` | `by` |
| `MinterSet` · `ComplianceOfficerSet` · `BlockedPropertyAccountSet` | `account`, `by` |
| `MintAllowanceSet` | `allowance`, `by` |
| `Upgraded` (ERC-1967) | `implementation` |

### Errors

| Error | Selector | When |
|---|---|---|
| `TokenPaused()` | `0xe7792495` | transfer or mint while paused |
| `AccountBlocked(address)` | `0x28e9b385` | the caller, sender, recipient, holder or spender is blocked |
| `AccountNotBlocked(address)` | | seize, burn under order or unblock on an account that is not blocked |
| `MinterOnly()` | | mint or burn by another key, the owner included |
| `ComplianceOnly()` | | compliance call by a key that is neither officer nor owner |
| `MintAllowanceExceeded(requested, available)` | | mint above what the owner approved |
| `InvalidParameters()` | | zero amount, zero address, blocking the blocked-property account, sending to the token |
| `RenounceDisabled()` | | `renounceOwnership` |

OpenZeppelin's own errors (`ERC20InsufficientBalance`, `OwnableUnauthorizedAccount`, `ERC2612ExpiredSignature`, `InvalidInitialization`, `ERC1967InvalidImplementation`…) propagate unchanged.

## P2P escrow: `QusdP2PEscrow.sol`

[`evm/src/QusdP2PEscrow.sol`](evm/src/QusdP2PEscrow.sol) holds the seller's QUSD while the buyer pays in fiat off-chain.

```mermaid
stateDiagram-v2
    [*] --> Open: open, any buyer
    [*] --> Taken: open, named buyer
    Open --> Taken: take
    Open --> Cancelled: seller cancels
    Taken --> Paid: buyer marks paid
    Taken --> Released: seller releases
    Taken --> Cancelled: buyer cancels, or seller after the window
    Paid --> Released: seller releases
    Paid --> Cancelled: buyer cancels
    Paid --> Disputed: either party disputes
    Disputed --> Released: seller releases
    Disputed --> Cancelled: buyer cancels
    Disputed --> Resolved: arbiter pays buyer or seller
    Released --> [*]
    Cancelled --> [*]
    Resolved --> [*]
```

- **The seller cannot pull out once the buyer has paid.** After `markPaid` only the buyer can cancel; the seller's options are to release or to dispute.
- **The arbiter is narrow.** It acts only on trades a party disputed, and can only send the QUSD to the buyer or back to the seller.
- **No payout while a party is blocked.** The escrow checks the seller and the buyer against QUSD's blocklist before every payout.
- **Seizure is per trade.** `seizeTrade(id, orderRef)` moves one trade to the blocked-property account, from any unsettled state, and leaves the others solvent. It is called by QUSD's compliance officer or owner.
- **Bounded parameters.** Fee at most 1%, taken from the buyer's side on release; payment window between 10 minutes and 7 days; a per-trade cap the owner sets. A trade keeps the fee that was in force when it was opened.
- **Always solvent.** `token.balanceOf(escrow) == totalLocked` is the invariant the tests hold.
- **Kill switch without hostages.** `setClosed(true)` stops new trades; open ones still settle.

## Sponsored gas

Users never need BNB.

- **Approvals** use EIP-2612: the holder signs a `permit`, anyone submits it. `openWithPermit` locks QUSD in the escrow in a single sponsored transaction, and survives a third party submitting the same permit first.
- **Escrow calls** use ERC-2771: the user signs, a relayer submits through OpenZeppelin's `ERC2771Forwarder`, and the escrow reads the signer as the sender.
- **The token does not trust the forwarder.** Only the escrow does, so a forwarder bug cannot move anyone's QUSD.
- **Not solved yet:** a sponsored USDT → QUSD swap. USDT on BSC has no `permit`, so the first approval needs BNB or a delegated account (EIP-7702).

## Swap and liquidity

There is no swap contract of ours: QUSD trades against USDT on PancakeSwap v3, in the 0.01% fee tier.

[`evm/test/fork/PancakeV3.fork.t.sol`](evm/test/fork/PancakeV3.fork.t.sol) runs against a fork of BSC mainnet with the real PancakeSwap contracts. It creates the pool at par, seeds it with about 50,000 on each side in a ±0.1% range, and swaps both ways:

| Swap | Received | Total cost |
|---|---|---|
| 500 QUSD → USDT | 499.9475 USDT | about 0.01% |
| 500 USDT → QUSD | 499.9525 QUSD | about 0.01% |

The same test blocks a user and shows the swap reverting, then pauses the token and shows the pool stopping. USDT on BSC has 18 decimals and QUSD has 8, so par is a price of 10¹⁰ in raw units.

[`evm/script/SeedPancakePool.s.sol`](evm/script/SeedPancakePool.s.sol) creates that pool and seeds it. The pool is created at exactly 1:1 and the liquidity is added in the same transaction, so nobody can move the price of the empty pool in between. The wallet that signs pays both tokens, and the position, which is what can withdraw the liquidity, goes to a separate address. If someone has already created the pool at another price, the script refuses and the transaction itself reverts.

[`evm/test/fork/SeedPancakePool.fork.t.sol`](evm/test/fork/SeedPancakePool.fork.t.sol) runs the script on the fork with 1,000 QUSD and 1,000 USDT in the same ±0.1% range:

| Case | Result |
|---|---|
| Liquidity that goes in | 995.60 QUSD and 1,000 USDT; par is not the exact middle of the range, so 4.40 QUSD stay with the payer |
| 500 QUSD → USDT, or 500 USDT → QUSD, from par | 499.82 received: about 0.035% in total |
| A buyer takes every QUSD in the pool | pays 996.20 USDT for 995.60 QUSD; the position ends up all in USDT |
| Withdrawal | only the position's owner, not the wallet that paid |

With this little liquidity, about 1,000 USDT empties the QUSD side. The price the pool reports then leaves the range until someone sells QUSD back, and that sale still trades inside the range. The pool does not exist on mainnet yet.

## Security model

| Threat | Answer |
|---|---|
| Minter key stolen | It can mint at most the remaining `mintAllowance`, which only the cold owner raises, and cannot touch anyone else's balance or the blocklist. The owner rotates it with `setMinter` |
| Compliance key stolen | It can block an account and then seize or burn its balance. The owner rotates the key and the minter can re-issue, but only after the fact |
| Owner key lost | Ownership is two-step and cannot be renounced; the owner key is meant to stay cold. The deploy script refuses shared roles on mainnet |
| Owner key stolen | It can rotate every role and replace the token's logic, which is full control. That is why it is a cold key, and why a multisig and a timelock are an open decision |
| Sanctioned address holds QUSD | `blockAccount` freezes it in full: no sending, receiving, approving or burning. `seize` moves the balance to the blocked-property account without changing supply |
| Sanctioned address trades on the DEX or the escrow | The rules run on every transfer, so the swap reverts; the escrow refuses to pay out and `seizeTrade` takes that one trade |
| Order to destroy tokens | `burnByOrder` on a blocked account, with the order reference in the event |
| Incident | `pause` halts transfers and minting; lawful-order actions keep working |
| Forwarder or relayer compromised | Only the escrow trusts the forwarder, and a relayer cannot act for a user who did not sign |

Known limits, stated plainly:

- **QUSD inside someone else's contract.** The token can only freeze or seize a contract as a whole. The escrow solves it with `seizeTrade`; an AMM pool has no equivalent, so blocking a liquidity provider stops withdrawals to that wallet but not a transfer of the position to another address.
- **Upgrade key.** The owner can replace the whole logic at once, with no timelock and no second signature today, so holders trust that key. It belongs in a multisig: this is one of the open decisions.
- **Not audited.** No external review has been done on either contract.
- **Not legal advice.** The [GENIUS Act mapping](evm/docs/genius-compliance.md) is an engineering document. It has not been reviewed by counsel or by the compliance officer. The Act takes effect on 18 January 2027.

## Quick start

Requires [Foundry](https://getfoundry.sh).

```bash
git clone https://github.com/qvapay/QUSD.git && cd QUSD/evm
forge soldeer install   # dependencies
forge test              # 54 tests: 26 token · 20 escrow · 3 deploy script · 5 pool script
forge fmt --check       # what CI runs

# PancakeSwap v3 on a fork of BSC mainnet: 16 more tests, skipped without an RPC
BSC_RPC_URL=https://bsc-dataseed.bnbchain.org forge test --match-path "test/fork/*" -vv
```

### Try it on a local chain

Deploy the token to [anvil](https://getfoundry.sh/anvil) with five separate keys and walk through a mint, a freeze and a seizure. Nothing leaves your machine.

```bash
anvil &                                   # local chain with unlocked test accounts
export ETH_RPC_URL=http://127.0.0.1:8545

read DEPLOYER OWNER MINTER OFFICER VAULT <<< "$(cast rpc eth_accounts | jq -r '.[0:5] | join(" ")')"

QUSD_OWNER=$OWNER QUSD_MINTER=$MINTER QUSD_COMPLIANCE_OFFICER=$OFFICER QUSD_BLOCKED_PROPERTY=$VAULT \
  forge script script/DeployQUSD.s.sol --rpc-url $ETH_RPC_URL --unlocked --sender $DEPLOYER --broadcast
QUSD=$(jq -r '.transactions[1].contractAddress' broadcast/DeployQUSD.s.sol/31337/run-latest.json)   # [0] is the logic, [1] the proxy: the token

send() { cast send --unlocked "$@" > /dev/null; }
send --from $OWNER   $QUSD "acceptOwnership()"
send --from $OWNER   $QUSD "setMintAllowance(uint256)" 100000000000        # 1,000 QUSD
send --from $MINTER  $QUSD "mint(address,uint256)" $DEPLOYER 150000000     # 1.5 QUSD
send --from $OFFICER $QUSD "blockAccount(address,string)" $DEPLOYER "CASE-1"
cast call $QUSD "isBlocked(address)(bool)" $DEPLOYER                       # true
send --from $OFFICER $QUSD "seize(address,uint256,string)" $DEPLOYER 150000000 "ORDER-1"
cast call $QUSD "balanceOf(address)(uint256)" $VAULT                       # 150000000
cast call $QUSD "totalSupply()(uint256)"                                   # 150000000: a seizure does not change supply
```

## Integrating QUSD

For wallets, explorers, exchanges and anyone building on top. The token is `0x3CeFc72C4d7c07C4158D9BE1c0AE056eF71fF637` on BSC mainnet (chain id 56); issuance started on 28 December 2026.

- **8 decimals.** 1 QUSD = `100000000` base units. Do not assume 18.
- **The address is a proxy.** It never changes; the logic behind it can, and only the owner changes it. Explorers show the functions under "Read as Proxy" and "Write as Proxy". Watch the ERC-1967 `Upgraded` event to know when the logic changed.
- **A transfer can revert for compliance reasons.** `TokenPaused()` and `AccountBlocked(address)` are custom errors; check `paused()` and `isBlocked(account)` before crediting a deposit address.
- **A blocked account loses its allowances too.** A router or vault that holds an approval from a blocked user cannot spend it.
- **Balances can move without the holder signing.** `seize` and `burnByOrder` emit the standard `Transfer`, so balances stay right for any indexer; `Seized` and `BurnedByOrder` carry the order reference.
- **`permit` domain:** name `QvaPayUSD`, version `1`, the chain id and the token address.
- **Minting is bounded.** `mintAllowance()` is public: it is the most the minter key can still create.
- **Supply across chains.** QUSD also exists on Stacks. Neither contract knows about the other; the reserve report adds them.

```bash
cast call $QUSD "decimals()(uint8)"                 # 8
cast call $QUSD "totalSupply()(uint256)"
cast call $QUSD "paused()(bool)"
cast call $QUSD "isBlocked(address)(bool)" 0x…
cast call $QUSD "mintAllowance()(uint256)"
```

## Deployment

QUSD was deployed on BSC mainnet on 27 December 2026 with [`evm/script/DeployQUSD.s.sol`](evm/script/DeployQUSD.s.sol), from commit `a262246`.

| | Address |
|---|---|
| Token (proxy) | [`0x3CeFc72C4d7c07C4158D9BE1c0AE056eF71fF637`](https://bscscan.com/address/0x3CeFc72C4d7c07C4158D9BE1c0AE056eF71fF637) |
| Logic | [`0x5073cFE7C7D03630D85490551AaF71e093214F24`](https://bscscan.com/address/0x5073cFE7C7D03630D85490551AaF71e093214F24) |

Both are verified on BscScan and Sourcify. The cold owner accepted ownership from a hardware wallet and the deployer holds no role. The first 100 QUSD were issued on 28 December 2026 (UTC). The escrow and the forwarder are not deployed.

Earlier the same day the script and every control, an upgrade included, were rehearsed on BSC testnet with throwaway keys; [`evm/script/rehearse-testnet.sh`](evm/script/rehearse-testnet.sh) repeats that run, and the testnet token is a test fixture, not QUSD. Addresses, transactions and checks for both networks: [`evm/docs/deployments.md`](evm/docs/deployments.md).

```bash
cd evm
QUSD_OWNER=0x… QUSD_MINTER=0x… QUSD_COMPLIANCE_OFFICER=0x… QUSD_BLOCKED_PROPERTY=0x… \
  forge script script/DeployQUSD.s.sol                                   # simulation only
# add: --rpc-url <rpc> --account <keystore> --broadcast                  # to deploy
```

- The script deploys the logic contract and its proxy (the proxy is the token), hands each role to its key and **proposes** the cold owner, who must then call `acceptOwnership()` from its own wallet. Until then the deployer is still the owner and can upgrade.
- `QUSD_MINT_ALLOWANCE` is optional and defaults to 0: nothing can be minted until the owner sets it.
- On chain id 56 it refuses a minter that is also the owner, the compliance officer or the blocked-property account, a compliance officer that is also the owner, and a deployer that is also the owner.
- Still pending after the first issuance: the open decisions above, definitive keys for the minter, the compliance officer and the blocked-property account, an external audit and written sign-off from the compliance officer.

## QUSD on Stacks

QUSD was first issued on Stacks, and those contracts are live. The project is parked in [`stacks-old/`](stacks-old) with its own [README](stacks-old/README.md), tests and runbook: no new features, but it is still a running system.

| Contract | Status on 27 December 2026 |
|---|---|
| [`SP14CTSJ…8KS2.qusd-v2`](https://explorer.hiro.so/txid/SP14CTSJZNKZ7YTR6C84368J2QXRW8RC20GSQ8KS2.qusd-v2?chain=mainnet) | published that day (Clarity 7), with the GENIUS controls. Supply 0 and all four roles still on the deployer |
| [`SP14CTSJ…8KS2.QUSD`](https://explorer.hiro.so/token/SP14CTSJZNKZ7YTR6C84368J2QXRW8RC20GSQ8KS2.QUSD) (v1) | the token in circulation. It has no freeze, seize or pause, and has not been retired |

The migration from v1 to v2 is unfinished: roles are not assigned and v1 is not retired. The steps are in [`stacks-old/docs/deploy-v2.md`](stacks-old/docs/deploy-v2.md).

## Repository layout

```
evm/                       QUSD for BNB Smart Chain — active
  src/QUSD.sol             ERC-20 with the GENIUS Act controls, behind a UUPS proxy
  src/QusdP2PEscrow.sol    fiat P2P escrow with sponsored gas
  script/DeployQUSD.s.sol  deploy logic and proxy, assign roles, propose the cold owner
  script/rehearse-testnet.sh  the whole life cycle on BSC testnet, with throwaway keys
  script/SeedPancakePool.s.sol  create the QUSD/USDT pool on PancakeSwap v3 at par and seed it
  script/PancakeV3.sol     the PancakeSwap v3 interfaces and addresses the script and the tests share
  test/                    54 forge tests, plus 16 on a BSC mainnet fork
  docs/genius-compliance.md  GENIUS Act obligations ↔ contract mechanisms ↔ tests
  docs/deployments.md      what is deployed where: BSC mainnet and the testnet rehearsal
  ROADMAP.md               phases, exit criteria and open decisions (Spanish)
stacks-old/                QUSD on Stacks — live on mainnet, no new development
  contracts/               QUSD.clar (v1) · qusd-v2.clar · qusd-notifier.clar
  tests/                   28 vitest tests on simnet
  scripts/                 publish and contract-call CLIs
  docs/                    deploy runbook, v1 → v2 migration, GENIUS mapping
docs/litepaper.md          the project in prose: problem, status, design and roadmap
assets/                    brand kit
.github/workflows/test.yml CI: forge (evm) and vitest (stacks-old)
```

## Brand assets

| File | Size | Use |
|---|---|---|
| [`assets/cover.jpg`](assets/cover.jpg) | 1600 × 900 | README banner, social preview |
| [`assets/cover-4096.png`](assets/cover-4096.png) | 4096 × 2304 | print, press, full-resolution source |
| [`assets/QUSD.png`](assets/QUSD.png) | 1000 × 1000, square | canonical token image |
| [`assets/logo-512-rounded.png`](assets/logo-512-rounded.png) | 512 × 512, rounded square | app icon, token lists |
| [`assets/logo-512-circle.png`](assets/logo-512-circle.png) | 512 × 512, circle | explorers and wallets (coin format) |
| [`assets/logo-100-circle.png`](assets/logo-100-circle.png) | 100 × 100, circle | emoji, chat avatars |
| [`assets/QUSD.pxd`](assets/QUSD.pxd) | — | Pixelmator Pro source |
| [`assets/QUSD.svg`](assets/QUSD.svg) | 1000 × 1000 | raster wrapped in SVG, **not a real vector** |
| [`assets/QUSD-icon.svg`](assets/QUSD-icon.svg) | 32 × 32, circle | real vector, traced from `QUSD.png`: block explorers and token lists that ask for SVG |

Colour: `#6759EF` background, white symbol. QUSD is a QvaPay, Inc. trademark; use the assets to reference the token, never to imply endorsement.

## Documentation

| | |
|---|---|
| [Litepaper](docs/litepaper.md) | the project in prose: the problem, what is live, how a trade settles and the plan |
| [Roadmap](evm/ROADMAP.md) | the six phases, their exit criteria and the open decisions (Spanish) |
| [GENIUS Act mapping](evm/docs/genius-compliance.md) | each obligation of Pub. L. 119-27, its mechanism in `QUSD.sol` and its test |
| [Deployments](evm/docs/deployments.md) | BSC mainnet and the testnet rehearsal: addresses, transactions, checks |
| [QUSD on Stacks](stacks-old/README.md) | the SIP-010 contracts, their interface and the deploy runbook |
| [Monthly reserve disclosure](https://www.qvapay.com/transparency/qusd) | outstanding QUSD, reserve composition, redemption policy |
| [Compliance program](https://www.qvapay.com/transparency) | BSA/AML, OFAC screening, Travel Rule, SAR |
| [EIP-20](https://eips.ethereum.org/EIPS/eip-20) · [EIP-2612](https://eips.ethereum.org/EIPS/eip-2612) · [ERC-2771](https://eips.ethereum.org/EIPS/eip-2771) | the standards the contracts implement |
| [Foundry](https://getfoundry.sh) · [OpenZeppelin Contracts](https://docs.openzeppelin.com/contracts/5.x/) · [PancakeSwap v3](https://github.com/pancakeswap/pancake-v3-contracts) | tooling and dependencies |

## License

ISC © QvaPay, Inc.

<div align="center">
<sub>Built by <a href="https://qvapay.com">QvaPay</a>.</sub>
</div>
