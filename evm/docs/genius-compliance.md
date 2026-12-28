# GENIUS Act — what `QUSD.sol` covers and what it does not

Reference: *Guiding and Establishing National Innovation for U.S. Stablecoins Act*, Pub. L. 119-27 (18 Jul 2025). The Act and the OCC's final rule take effect on **18 Jan 2027**.

A smart contract can only satisfy the *technological* obligations of the Act. "100% compatible" therefore means one precise thing here: every capability the statute requires the token itself to have is in `src/QUSD.sol` and has a test. The licence, the reserves, the disclosures and the AML program are not code and live in the platform (`https://www.qvapay.com/transparency/genius`).

This is an engineering mapping, not legal advice. It has not been reviewed by counsel or by the compliance officer.

## Rulemaking status (checked 27 Dec 2026, secondary sources)

| Rule | Status | What it means for the token |
|---|---|---|
| Statute, § 4(a)(6) | in force 18 Jan 2027 | an issuer may issue only if it can seize, freeze, burn or prevent the transfer of its stablecoin under a lawful order |
| OCC final rule (issued 21 Oct 2026) | effective 18 Jan 2027 | reported not to define "freeze" or "seize" and not to mandate a particular technical design ([summary](https://coti.io/blog/genius-act-final-rule/), [Davis Polk](https://www.davispolk.com/insights/client-update/occ-finalizes-regulatory-framework-implement-genius-act)) |
| FinCEN / OFAC AML and sanctions program rule | **proposed** 10 Apr 2026, no final rule found | the technical ability to block, freeze and reject would reach **secondary-market** transfers, without a duty to monitor them ([NPRM](https://www.fincen.gov/system/files/2026-04/PPSI-AMLCFT-NPRM.pdf)) |

Check the Federal Register before relying on any of these dates. If the final FinCEN rule adds a capability, the token can gain it through an upgrade: see *Upgradeability*.

## Contract-side mapping

| Section | Obligation | `QUSD.sol` mechanism | Test (`test/QUSD.t.sol`) |
|---|---|---|---|
| § 4(a)(6) | **Freeze** | `blockAccount` / `unblockAccount`. A blocked account cannot send, receive, act as operator, approve, be approved or burn | `test_transferRefusedWhenSenderRecipientOrOperatorIsBlocked`, `test_blockedAccountCannotApproveNorBeApproved_bySignatureEither`, `test_blockedMinterCannotBurn_frozenTokensOnlyLeaveUnderAnOrder` |
| § 4(a)(6) | **Seize** | `seize` → blocked-property account; needs a prior block; supply unchanged; works while paused | `test_seizeNeedsABlock_movesToVault_supplyUnchanged_worksWhilePaused` |
| § 4(a)(6) | **Burn** under a lawful order | `burnByOrder`; needs a prior block; works while paused | `test_burnByOrderNeedsABlock_reducesSupply_worksWhilePaused` |
| § 4(a)(6) | **Prevent the transfer** | blocklist check on every transfer, plus global `pause` | `test_pauseStopsTransfers_unpauseRestores` |
| § 4(a)(5) | Block, freeze and **reject** specific transactions | a transfer or a mint to a blocked recipient reverts | `test_mintRefusesZeroBlockedRecipientAndPause` |
| FinCEN NPRM | Reach **secondary-market** transfers | the rules sit in `_update`, which every transfer runs through: wallets, AMM pools, the P2P escrow | `test/fork/PancakeV3.fork.t.sol`: `test_blockedUserCannotSwap_andPauseStopsThePool` |
| 31 CFR § 501.603 | Blocked property in a segregated, reportable account | `blockedPropertyAccount`; it can never be blocked; `Seized` carries the order reference, amount and destination | `test_blockedPropertyAccountCanNeverBeBlocked` |
| § 4(a)(1), § 4(a)(3) | Outstanding stablecoins for the monthly report | `totalSupply()`; `Mint` / `Burn` carry a `bytes32` ledger reference | `test_minterMintsAndEventCarriesMemo` |
| § 4(a)(9) | Name must not suggest U.S. government backing | `QvaPayUSD` / `QUSD` | `test_identity` |
| § 4(a)(11) | No interest or yield for holding | no yield mechanics; supply changes only through mint, burn and `burnByOrder` | — |
| Key management | Separation of duties | owner ≠ minter ≠ compliance officer; two-step ownership that cannot be renounced; only the owner upgrades; the deploy script refuses shared roles on mainnet | `test_onlyOwnerRotatesRoles`, `test_ownershipIsTwoStepAndCannotBeRenounced`, `test_onlyTheOwnerUpgrades_notTheMinterNorTheComplianceOfficer`, `test/DeployQUSD.t.sol` |
| Auditability | Rebuild every state change from chain data | an event on mint, burn, block, unblock, seize, burn-by-order, pause, unpause and every role change | events asserted in the tests above |

## Controls beyond `qusd-v2` on Stacks

| Control | Why |
|---|---|
| A blocked account cannot approve, be approved, or spend an older allowance | a freeze that leaves allowances alive is not a full freeze |
| A blocked minter cannot burn | frozen tokens are only destroyed under an order |
| `mintAllowance`, raised only by the owner | not a statutory requirement. On BSC a stolen minter key could mint unbacked QUSD and sell it into the liquidity pool at once; the allowance caps that loss |
| No name, symbol or URI setters | `permit` signatures are bound to the name; an ERC-20 has no token URI |
| Upgradeable logic | the rules for issuers are not final; see below |

## Upgradeability

Decided on 27 Dec 2026: the token is upgradeable. `QUSD.sol` is the logic behind an ERC-1967 proxy (UUPS), and the proxy's address is the token, so holders, pools and the escrow keep the same address when the logic changes.

| Property | Mechanism | Test (`test/QUSD.t.sol`) |
|---|---|---|
| Only the owner upgrades | `_authorizeUpgrade` is `onlyOwner`; the minter and the compliance officer cannot | `test_onlyTheOwnerUpgrades_notTheMinterNorTheComplianceOfficer` |
| Nobody can take over the logic contract or re-run the setup | `_disableInitializers()` in the constructor; `initialize` runs once, in the transaction that creates the proxy | `test_logicContractCannotBeInitialized_andTheProxyOnlyOnce` |
| An upgrade keeps balances, allowances, roles, blocklist, pause and signed permits | parents use ERC-7201 namespaced storage; QUSD's own variables start at slot 0 and a new version may only append | `test_upgradeKeepsBalancesRolesBlocklistAndSignatures_evenWhilePaused`, `test_storageLayoutIsPinned` |
| The token cannot be upgraded into a dead end | logic without an upgrade function is refused | `test_upgradeToLogicThatCannotUpgradeAgainIsRefused` |

## Deliberately NOT in the contract

| Obligation | Where it lives |
|---|---|
| § 3(a) permitted-issuer licence | Board / counsel |
| § 4(a)(1)(A) reserve composition, § 4(a)(2) no rehypothecation | treasury; monthly disclosure |
| § 4(a)(3) CEO + CFO certification, examination | platform admin + examiner |
| § 4(a)(5) BSA/AML program, CIP, SAR, sanctions screening | qpweb compliance stack |
| Capital and operational backstop (OCC rule) | treasury |
| **Outstanding supply across chains** | the reserve report must add BSC `totalSupply()` to the Stacks supply; neither contract knows about the other |

## Known limits

- **QUSD inside someone else's contract.** The token can only freeze or seize a contract as a whole. The P2P escrow solves this with `seizeTrade`. An AMM pool has no equivalent: blocking a liquidity provider's wallet stops withdrawals *to that wallet*, not a withdrawal to another address or a transfer of the position, so that address has to be blocked as well (`test_blockedLpOwnerCanStillCollectToAnotherWallet`). Blocking the pool's own address halts every swap and withdrawal of QUSD in it. `seize` on a pool takes tokens that belong to its liquidity providers and leaves the pool unable to pay them (`test_blockingThePoolFreezesIt_andSeizingFromItShortsTheLp`), so it is not a tool against one of them. While the token is paused, liquidity providers cannot withdraw their QUSD either. These tests are in `test/fork/SeedPancakePool.fork.t.sol`.
- **Upgrade key.** The owner can replace the whole logic at once: that includes removing every rule above, or minting. There is no timelock, so holders trust that key. It belongs in a multisig, and an upgrade should be rehearsed on a fork first (`test_storageLayoutIsPinned` only guards the layout, not the behaviour of new code).
- **Compliance-officer key.** It can block any account and then burn its balance. The owner can rotate the key, and the minter can re-issue, but only after the fact.
- **Liquidity incentives.** Trading fees earned by liquidity providers are not paid by the issuer. Any reward the issuer pays for holding or providing QUSD has to be checked against § 4(a)(11).

## Open decisions

Issuance on BSC started on 28 Dec 2026 with 100 QUSD while these were still open.

1. **Who can upgrade, and how fast.** Upgradeable was decided on 27 Dec 2026. Still open: whether the owner is a multisig and whether upgrades wait behind a timelock.
2. **Who holds each role on BSC**, and whether the owner is a multisig.
3. **Mint allowance policy**: how much, and how often the cold owner tops it up.
4. **Review** by the compliance officer and by counsel, then an external audit.
