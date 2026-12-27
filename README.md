<div align="center">

<img src="assets/cover.jpg" alt="QUSD — QvaPay USD" width="100%" />

# QUSD · QvaPay USD

**The USD stablecoin of QvaPay, Inc. 1 QUSD = 1 USD, redeemable at par.**

[![tests](https://github.com/qvapay/QUSD/actions/workflows/test.yml/badge.svg)](https://github.com/qvapay/QUSD/actions/workflows/test.yml)

</div>

| Folder | What it is | Status |
|---|---|---|
| [`evm/`](evm) | QUSD for BSC: the ERC-20 token with GENIUS Act controls, the P2P escrow with sponsored gas, and a fork test of swap and liquidity on PancakeSwap v3 | In development. Not deployed, not audited |
| [`stacks-old/`](stacks-old) | QUSD on Stacks: the SIP-010 contracts, tests, deploy scripts and compliance docs ([README](stacks-old/README.md)) | Contracts live on Stacks mainnet. No new development |
| [`assets/`](assets) | Brand kit | |

## evm

Requires [Foundry](https://getfoundry.sh).

```bash
cd evm
forge soldeer install   # dependencies
forge test              # 43 tests
BSC_RPC_URL=https://bsc-dataseed.bnbchain.org forge test --match-path "test/fork/*" -vv   # PancakeSwap v3 on a BSC mainnet fork
```

| Contract | Role |
|---|---|
| [`QUSD.sol`](evm/src/QUSD.sol) | ERC-20, 8 decimals. Four roles (owner, minter, compliance officer, blocked-property account), blocklist, seize, burn under a lawful order, pause, owner-set mint allowance, EIP-2612 `permit`. GENIUS Act mapping: [`evm/docs/genius-compliance.md`](evm/docs/genius-compliance.md) |
| [`QusdP2PEscrow.sol`](evm/src/QusdP2PEscrow.sol) | Holds the seller's QUSD while the buyer pays in fiat off-chain. Disputes go to an arbiter that can only pay one of the two parties. Every call can be sponsored through an ERC-2771 forwarder, so users never need BNB |

Plan and status: [`evm/ROADMAP.md`](evm/ROADMAP.md) (Spanish).

## License

ISC © QvaPay, Inc.
