# Deployments

## BSC mainnet (chain id 56)

Not deployed.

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

The source is not verified on BscScan or Sourcify.
