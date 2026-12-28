# Deployments

## BSC mainnet (chain id 56)

Deployed on 27 Dec 2026 with `script/DeployQUSD.s.sol`, from commit `a262246`. Issuance started on 28 Dec 2026 (UTC) with 100 QUSD: see [First issuance](#first-issuance). Not audited.

| | Address |
|---|---|
| **QUSD (proxy, the token)** | [`0x3CeFc72C4d7c07C4158D9BE1c0AE056eF71fF637`](https://bscscan.com/address/0x3CeFc72C4d7c07C4158D9BE1c0AE056eF71fF637) |
| Logic | [`0x5073cFE7C7D03630D85490551AaF71e093214F24`](https://bscscan.com/address/0x5073cFE7C7D03630D85490551AaF71e093214F24) |
| Owner | `0xFBE3673366717A2b3E6a26C3c7da8A1e818B89d4` (hardware wallet, single key) |
| Minter (provisional) | `0xb481e0ba14534c598B9381197a85cF1eCC40F23C` |
| Compliance officer (provisional) | `0x5c485cfd630C576985670E3275eF2CF17DAa14bb` |
| Blocked-property account (provisional) | `0x18efD3002622A94A805e7D9D2c74EE736a72928B` |
| Deployer (no role since the owner accepted) | `0xe75f988A738B9aB8f9eA8B050A1AdC537de08677` |

The three provisional addresses stand in until the compliance officer and the issuing service have their own keys. The owner rotates them with `setMinter`, `setComplianceOfficer` and `setBlockedPropertyAccount`. The first issuance was made while they were still in place.

| Step | Block | Transaction |
|---|---|---|
| Logic created | 141857754 (20:39 UTC) | `0xb7b6a8c9f5802d81cb5b643f0d7d0c3f09251a6ecd07dd016e39dff772ef9e9d` |
| Proxy created and initialized | 141857759 | `0x2424f0507e046eff07db8b7c7675f89e5d4c315e7044cb39853169475812f45d` |
| `setMinter` | 141857763 | `0x9bbc1e29e76bb6fbac311cadd260b144151e71e6ecaaeb51991b9e308142242e` |
| `setComplianceOfficer` | 141857768 | `0x2b406d4aba0c9b36a4f9fc7c27195fb628e29ee7c52516679f064c9db9567402` |
| `setBlockedPropertyAccount` | 141857772 | `0xf2f2ad440d4666cfbc56305ce5da67ac93b1254f23d1468eddbb387857726136` |
| `transferOwnership` to the owner | 141857776 | `0x4f57027a47dd6c33c89b137a39799c3e1fd3c22a1f8aa85016747c9b3038dd57` |
| `acceptOwnership` by the owner | 141859551 (20:52 UTC) | `0xf00b47303348f1c322a1d377d7bd5d2795c272a71ad0b6fb71f1bbf57be266b8` |

The deploy used 3,014,852 gas (0.00015 BNB). The owner accepted from its hardware wallet's app: a transaction to the token with amount 0 and data `0x79ba5097`.

Checked on chain after the owner accepted:

- Name `QvaPayUSD`, symbol `QUSD`, 8 decimals, supply 0, mint allowance 0, not paused.
- Owner, minter, compliance officer and blocked-property account are the addresses above; no pending owner.
- The proxy's implementation slot holds the logic address, and its ERC-1967 admin slot is empty.
- The logic contract refuses `initialize`.
- The logic's bytecode equals the local build once its own address (a UUPS immutable) is masked; the proxy's bytecode equals the local build.
- The deployer is refused `setMinter`, `setMintAllowance`, `upgradeToAndCall` and `transferOwnership`.

Source verification: exact match on Sourcify for the [token](https://repo.sourcify.dev/56/0x3CeFc72C4d7c07C4158D9BE1c0AE056eF71fF637) and the [logic](https://repo.sourcify.dev/56/0x5073cFE7C7D03630D85490551AaF71e093214F24); verified on BscScan, which shows the token as a proxy of the logic. Compiler 0.8.28, optimizer on with 200 runs, EVM version cancun.

Before the deploy, the 30 OpenZeppelin files compiled into the token and the proxy were compared byte for byte with the official 5.4.0 releases on GitHub, and the deploy plus the owner's acceptance were rehearsed on a local fork of mainnet with these same addresses.

### First issuance

100 QUSD on 28 Dec 2026 (UTC), with the provisional role addresses still in place and before any audit.

| Step | Block | Transaction |
|---|---|---|
| `setMintAllowance(10000000000)` by the owner | 141906309 | `0xa31d078129fbdc94bae737bed6700c6170cdcaddecb3dcb43f3ffe504885491f` |
| `mintMemo` of 100 QUSD by the minter | 141907064 (02:48 UTC) | `0xb488ae00a0d9fcae8492a20ad8ddc5076fa485c7eeff1acaa97cf413c5daa2af` |

Recipient `0x7c585dF40d02a263466800014774266492a2Bc43`, memo `emision-001-2026-12-27`. Checked on chain afterwards: supply 100 QUSD, all of it on the recipient, mint allowance 0, not paused. Later issuances are not listed here: the token's `Mint` events and `totalSupply()` are the record.

## BSC testnet (chain id 97): rehearsal, no value

Deployed and exercised by `script/rehearse-testnet.sh` on 27 Dec 2026 (block 150965736, 18:23 UTC). Every key below is a throwaway keystore on one developer machine: this token is a test fixture, not QUSD.

| | Address |
|---|---|
| **QUSD (proxy, the token)** | [`0x86C10d2007326242C4333F2a2A17Fd9cF3acE2cA`](https://testnet.bscscan.com/address/0x86C10d2007326242C4333F2a2A17Fd9cF3acE2cA) |
| Logic, current (since block 150965890) | `0xa20D2eCC26C5d87A56c071F511571f6896AB2cE8` |
| Logic, first | `0xDA1cce7DF3d77F3bD6210Ed830B7f23B55A44f4C` |
| Owner | `0xC75c7Ae7cFa4Ca60CC311d177809091042145119` |
| Minter | `0x89652a4ED059f60F31c45F1E5b7C5375fc5D3F9a` |
| Compliance officer | `0x0b7293Fd79f3Bf421F9acD88797Bb909DA0Ae058` |
| Blocked-property account | `0x101EadEf97AE4b8E7F0e94FF14364d7485179d02` |
| Deployer | `0xC932ee3ca8aE77Df3C9655911d3651E476461eEA` |

What the rehearsal did on chain, each step checked against the token's state:

1. Deploy: logic, proxy, three role assignments and the ownership proposal. 6 transactions, 3,014,864 gas.
2. The cold-owner stand-in accepted ownership; the deployer was then refused.
3. Mint refused with the allowance at 0 and above the allowance; 100 QUSD minted within it.
4. Transfer between wallets.
5. Block: the holder could not send, receive, approve or be minted to.
6. Pause: transfers refused; 40 QUSD seized to the blocked-property account and 20 QUSD burned under an order while paused; unpause.
7. Unblock: the holder transferred again.
8. The minter minted 5 QUSD to itself and burned them.
9. Upgrade: the compliance officer was refused; the owner deployed new logic and pointed the proxy at it. Supply, balances, owner and name were unchanged, and a transfer went through on the new logic.

State afterwards: supply 80 QUSD (holder 28, blocked-property 40, deployer 12), mint allowance 0, not paused, nobody blocked. The live logic's bytecode equals the local build once the logic's own address (a UUPS immutable) is masked.

The testnet source is not verified on BscScan or Sourcify.
