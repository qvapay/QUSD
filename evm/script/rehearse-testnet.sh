#!/usr/bin/env bash
# Full rehearsal of QUSD on BSC TESTNET (chain id 97): deploy, hand over the roles, then use
# every control once and upgrade the logic. It refuses to run on any other chain.
#
# It signs with six throwaway Foundry keystores that share one password file:
#   qusd-testnet-deployer   pays for everything (about 12M gas in all); fund it with ~0.01 tBNB
#   qusd-testnet-owner      cold-owner stand-in
#   qusd-testnet-minter     qusd-testnet-cco     qusd-testnet-vault     qusd-testnet-holder
#
#   cd evm && script/rehearse-testnet.sh
#
# TOKEN=0x… script/rehearse-testnet.sh   skips the deploy and rehearses an existing proxy.
set -euo pipefail

RPC=${BSC_TESTNET_RPC_URL:-https://bsc-testnet-dataseed.bnbchain.org}
PWF=${QUSD_TESTNET_PASSWORD_FILE:-$HOME/.foundry/qusd-testnet.password}
ONE=100000000 # 1 QUSD, 8 decimals

[ "$(cast chain-id --rpc-url "$RPC")" = 97 ] || { echo "not BSC testnet: refusing to run" >&2; exit 1; }

addr() { cast wallet address --account "qusd-testnet-$1" --password-file "$PWF"; }
DEPLOYER=$(addr deployer) OWNER=$(addr owner) MINTER=$(addr minter)
CCO=$(addr cco) VAULT=$(addr vault) HOLDER=$(addr holder)

of() { # of <role>   its address
    case $1 in
        deployer) echo "$DEPLOYER" ;; owner) echo "$OWNER" ;; minter) echo "$MINTER" ;;
        cco) echo "$CCO" ;; vault) echo "$VAULT" ;; holder) echo "$HOLDER" ;;
    esac
}

step() { printf '\n== %s\n' "$*"; }

# The public endpoint is load-balanced and a node can lag a block or two behind the one that
# mined our last transaction. So every read is pinned to the block of that transaction and
# retried until the node answering has it, and every send carries an explicit nonce, which
# also makes a retry unable to run the same call twice.
LAST_BLOCK=$(cast block-number --rpc-url "$RPC")

retry() {
    local out
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        if out=$("$@" 2>&1); then echo "$out"; return 0; fi
        sleep 1
    done
    echo "$out" >&2
    return 1
}

mined() { # mined <receipt json>   sets TX_HASH and moves LAST_BLOCK; fails unless status is 1
    local parsed
    parsed=$(echo "$1" | python3 -c '
import json, sys
r = json.load(sys.stdin)
assert r.get("status") in ("0x1", 1, "1"), r
print(r["transactionHash"], int(str(r["blockNumber"]), 0))') || return 1
    TX_HASH=${parsed% *}
    if [ "${parsed#* }" -gt "$LAST_BLOCK" ]; then LAST_BLOCK=${parsed#* }; fi
}

# send <role> <to> <signature> [args…]   one transaction, waits for the receipt
send() {
    local role=$1 to=$2; shift 2
    local nonce out
    nonce=$(retry cast nonce --rpc-url "$RPC" --block "$LAST_BLOCK" "$(of "$role")")
    for attempt in 1 2 3 4; do
        if out=$(cast send --rpc-url "$RPC" --legacy --nonce "$nonce" --account "qusd-testnet-$role" \
            --password-file "$PWF" --json "$to" "$@" 2>&1) && mined "$out" 2>/dev/null; then
            echo "  tx  $TX_HASH  ($role: ${1:-value transfer})"
            return 0
        fi
        sleep 2
    done
    echo "  FAILED  $role ${1:-}: $out" >&2
    exit 1
}

# must_revert <from> <ErrorName(types)> <signature> [args…]   simulated, costs nothing
must_revert() {
    local from=$1 error=$2; shift 2
    local selector out
    selector=$(cast sig "$error")
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        if out=$(cast call --rpc-url "$RPC" --block "$LAST_BLOCK" --from "$from" "$TOKEN" "$@" 2>&1); then
            echo "  FAILED  expected $error, but the call went through" >&2; exit 1
        fi
        if echo "$out" | grep -qiE "${selector#0x}|${error%%(*}"; then
            echo "  ok  refused with ${error%%(*}  ($1)"
            return 0
        fi
        sleep 1 # another error: most likely a node that does not have LAST_BLOCK yet
    done
    echo "  FAILED  other error: $out" >&2; exit 1
}

read_() { retry cast call --rpc-url "$RPC" --block "$LAST_BLOCK" "$TOKEN" "$@" | awk '{print $1}'; }

balance() { retry cast balance --rpc-url "$RPC" --block "$LAST_BLOCK" "$@"; }

expect() { # expect <label> <actual> <wanted>
    local got want
    got=$(echo "$2" | tr 'A-F' 'a-f') want=$(echo "$3" | tr 'A-F' 'a-f')
    [ "$got" = "$want" ] || { echo "  FAILED  $1: got $2, wanted $3" >&2; exit 1; }
    echo "  ok  $1 = $2"
}

logic() {
    retry cast storage --rpc-url "$RPC" --block "$LAST_BLOCK" "$TOKEN" \
        0x360894a13ba1a3210667c828492db98dca3e2076cc3735a920a3ca505d382bbc | sed 's/^0x0\{24\}/0x/'
}

step "balances"
echo "  deployer $DEPLOYER  $(balance --ether "$DEPLOYER") tBNB"

step "gas for the role keys (the vault never signs)"
GAS_PRICE=$(cast gas-price --rpc-url "$RPC")
for role in owner minter cco holder; do
    have=$(balance "$(of $role)")
    gas=$([ $role = owner ] && echo 5000000 || echo 1000000) # the owner also deploys new logic
    need=$(python3 -c "print($GAS_PRICE * $gas)")
    if [ "$(python3 -c "print(int($have < $need))")" = 1 ]; then
        send deployer "$(of $role)" --value "$need"
    else
        echo "  ok  $role already funded"
    fi
done

if [ -z "${TOKEN:-}" ]; then
    step "deploy: logic + proxy, roles assigned, cold owner proposed"
    QUSD_OWNER=$OWNER QUSD_MINTER=$MINTER QUSD_COMPLIANCE_OFFICER=$CCO QUSD_BLOCKED_PROPERTY=$VAULT \
        forge script script/DeployQUSD.s.sol --rpc-url "$RPC" --legacy --slow --broadcast \
        --account qusd-testnet-deployer --password-file "$PWF" --sender "$DEPLOYER" >/dev/null
    deployed=$(python3 -c '
import json
run = json.load(open("broadcast/DeployQUSD.s.sol/97/run-latest.json"))
assert all(int(str(r["status"]), 0) == 1 for r in run["receipts"]), "a deploy transaction failed"
proxy = next(t["contractAddress"] for t in run["transactions"] if t.get("contractName") == "ERC1967Proxy")
print(proxy, max(int(str(r["blockNumber"]), 0) for r in run["receipts"]))')
    TOKEN=${deployed% *} LAST_BLOCK=${deployed#* }
fi
echo "  QUSD (proxy) $TOKEN"
echo "  logic        $(logic)"

step "ownership: the deployer is out once the cold owner accepts"
if [ "$(read_ 'owner()(address)' | tr 'A-F' 'a-f')" != "$(echo "$OWNER" | tr 'A-F' 'a-f')" ]; then
    expect "pending owner" "$(read_ 'pendingOwner()(address)')" "$OWNER"
    send owner "$TOKEN" 'acceptOwnership()'
fi
expect "owner" "$(read_ 'owner()(address)')" "$OWNER"
expect "minter" "$(read_ 'minter()(address)')" "$MINTER"
expect "compliance officer" "$(read_ 'complianceOfficer()(address)')" "$CCO"
expect "blocked-property account" "$(read_ 'blockedPropertyAccount()(address)')" "$VAULT"
must_revert "$DEPLOYER" 'OwnableUnauthorizedAccount(address)' 'setMinter(address)' "$DEPLOYER"
must_revert "$DEPLOYER" 'InvalidInitialization()' 'initialize(address)' "$DEPLOYER"

step "issuance: capped by the allowance only the owner sets"
SUPPLY0=$(read_ 'totalSupply()(uint256)') HOLDER0=$(read_ 'balanceOf(address)(uint256)' "$HOLDER") VAULT0=$(read_ 'balanceOf(address)(uint256)' "$VAULT")
send owner "$TOKEN" 'setMintAllowance(uint256)' 0
must_revert "$MINTER" 'MintAllowanceExceeded(uint256,uint256)' 'mint(address,uint256)' "$HOLDER" $((100 * ONE))
send owner "$TOKEN" 'setMintAllowance(uint256)' $((105 * ONE))
send minter "$TOKEN" 'mintMemo(address,uint256,bytes32)' "$HOLDER" $((100 * ONE)) "$(cast format-bytes32-string ledger-rehearsal-1)"
must_revert "$MINTER" 'MintAllowanceExceeded(uint256,uint256)' 'mint(address,uint256)' "$HOLDER" $((6 * ONE))
must_revert "$OWNER" 'MinterOnly()' 'mint(address,uint256)' "$OWNER" "$ONE"
expect "holder balance" "$(read_ 'balanceOf(address)(uint256)' "$HOLDER")" $((HOLDER0 + 100 * ONE))

step "transfer between wallets"
send holder "$TOKEN" 'transfer(address,uint256)' "$DEPLOYER" $((10 * ONE))

step "freeze: the blocked holder cannot send, receive or approve"
send cco "$TOKEN" 'blockAccount(address,string)' "$HOLDER" REHEARSAL-CASE-1
must_revert "$HOLDER" 'AccountBlocked(address)' 'transfer(address,uint256)' "$DEPLOYER" "$ONE"
must_revert "$DEPLOYER" 'AccountBlocked(address)' 'transfer(address,uint256)' "$HOLDER" "$ONE"
must_revert "$HOLDER" 'AccountBlocked(address)' 'approve(address,uint256)' "$DEPLOYER" "$ONE"
must_revert "$MINTER" 'AccountBlocked(address)' 'mint(address,uint256)' "$HOLDER" "$ONE"
must_revert "$MINTER" 'ComplianceOnly()' 'unblockAccount(address)' "$HOLDER"
must_revert "$CCO" 'InvalidParameters()' 'blockAccount(address,string)' "$VAULT" x

step "pause: nothing moves, but the compliance actions still work"
send cco "$TOKEN" 'pause()'
must_revert "$DEPLOYER" 'TokenPaused()' 'transfer(address,uint256)' "$OWNER" "$ONE"
send cco "$TOKEN" 'seize(address,uint256,string)' "$HOLDER" $((40 * ONE)) REHEARSAL-ORDER-1
send cco "$TOKEN" 'burnByOrder(address,uint256,string)' "$HOLDER" $((20 * ONE)) REHEARSAL-ORDER-2
send cco "$TOKEN" 'unpause()'
expect "blocked-property balance" "$(read_ 'balanceOf(address)(uint256)' "$VAULT")" $((VAULT0 + 40 * ONE))
expect "holder balance" "$(read_ 'balanceOf(address)(uint256)' "$HOLDER")" $((HOLDER0 + 30 * ONE))
expect "total supply" "$(read_ 'totalSupply()(uint256)')" $((SUPPLY0 + 80 * ONE))

step "unblock: the holder moves again"
send cco "$TOKEN" 'unblockAccount(address)' "$HOLDER"
send holder "$TOKEN" 'transfer(address,uint256)' "$DEPLOYER" "$ONE"

step "redemption: the minter burns its own balance"
send minter "$TOKEN" 'mint(address,uint256)' "$MINTER" $((5 * ONE))
send minter "$TOKEN" 'burnMemo(uint256,bytes32)' $((5 * ONE)) "$(cast format-bytes32-string ledger-rehearsal-2)"
expect "mint allowance left" "$(read_ 'mintAllowance()(uint256)')" 0
expect "total supply" "$(read_ 'totalSupply()(uint256)')" $((SUPPLY0 + 80 * ONE))

step "upgrade: new logic behind the same address, state intact"
OLD_LOGIC=$(logic)
must_revert "$CCO" 'OwnableUnauthorizedAccount(address)' 'upgradeToAndCall(address,bytes)' "$OLD_LOGIC" 0x
created=$(forge create src/QUSD.sol:QUSD --rpc-url "$RPC" --legacy --broadcast --json \
    --account qusd-testnet-owner --password-file "$PWF" |
    python3 -c 'import json,sys; r=json.load(sys.stdin); print(r["deployedTo"], r["transactionHash"])')
NEW_LOGIC=${created% *}
mined "$(retry cast receipt --rpc-url "$RPC" --json "${created#* }")"
echo "  new logic deployed at $NEW_LOGIC"
send owner "$TOKEN" 'upgradeToAndCall(address,bytes)' "$NEW_LOGIC" 0x
expect "logic" "$(logic)" "$NEW_LOGIC"
expect "total supply" "$(read_ 'totalSupply()(uint256)')" $((SUPPLY0 + 80 * ONE))
expect "owner" "$(read_ 'owner()(address)')" "$OWNER"
expect "name" "$(retry cast call --rpc-url "$RPC" --block "$LAST_BLOCK" "$TOKEN" 'name()(string)')" '"QvaPayUSD"'
send holder "$TOKEN" 'transfer(address,uint256)' "$DEPLOYER" "$ONE"

step "done"
echo "  QUSD (proxy) $TOKEN"
echo "  logic        $(logic)   (was $OLD_LOGIC)"
echo "  deployer has $(balance --ether "$DEPLOYER") tBNB left"
