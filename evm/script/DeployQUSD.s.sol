// SPDX-License-Identifier: ISC
pragma solidity 0.8.28;

import {Script, console} from "forge-std/src/Script.sol";
import {ERC1967Proxy} from "@openzeppelin-contracts/proxy/ERC1967/ERC1967Proxy.sol";
import {QUSD} from "../src/QUSD.sol";

/// Deploys the QUSD logic contract and its proxy (the proxy's address is the token), hands
/// each role to its key and proposes the cold owner.
///
///   QUSD_OWNER=0x…  QUSD_MINTER=0x…  QUSD_COMPLIANCE_OFFICER=0x…  QUSD_BLOCKED_PROPERTY=0x… \
///   forge script script/DeployQUSD.s.sol --rpc-url <rpc> --account <keystore> --broadcast
///
/// Without --broadcast it only simulates. QUSD_MINT_ALLOWANCE (base units, 8 decimals) is
/// optional and defaults to 0: nothing can be minted until the owner sets it.
/// The deployer stays owner, and so keeps the power to upgrade, until QUSD_OWNER calls
/// `acceptOwnership()` from its own wallet.
contract DeployQUSD is Script {
    uint256 constant BSC_MAINNET = 56;

    error SharedRole(string what);

    struct Roles {
        address owner;
        address minter;
        address complianceOfficer;
        address blockedProperty;
        uint256 mintAllowance;
    }

    function run() external returns (QUSD token) {
        return deploy(
            Roles({
                owner: vm.envAddress("QUSD_OWNER"),
                minter: vm.envAddress("QUSD_MINTER"),
                complianceOfficer: vm.envAddress("QUSD_COMPLIANCE_OFFICER"),
                blockedProperty: vm.envAddress("QUSD_BLOCKED_PROPERTY"),
                mintAllowance: vm.envOr("QUSD_MINT_ALLOWANCE", uint256(0))
            })
        );
    }

    function deploy(Roles memory r) public returns (QUSD token) {
        // On mainnet the separation of duties is not optional.
        if (block.chainid == BSC_MAINNET) {
            if (r.minter == r.owner) revert SharedRole("minter = owner");
            if (r.minter == r.complianceOfficer) revert SharedRole("minter = compliance officer");
            if (r.minter == r.blockedProperty) revert SharedRole("minter = blocked-property account");
            if (r.complianceOfficer == r.owner) revert SharedRole("compliance officer = owner");
        }

        vm.startBroadcast();
        (, address deployer,) = vm.readCallers();
        if (block.chainid == BSC_MAINNET && deployer == r.owner) revert SharedRole("deployer = owner");

        address logic = address(new QUSD());
        token = QUSD(address(new ERC1967Proxy(logic, abi.encodeCall(QUSD.initialize, (deployer)))));
        token.setMinter(r.minter);
        token.setComplianceOfficer(r.complianceOfficer);
        token.setBlockedPropertyAccount(r.blockedProperty);
        if (r.mintAllowance != 0) token.setMintAllowance(r.mintAllowance);
        if (r.owner != deployer) token.transferOwnership(r.owner);
        vm.stopBroadcast();

        console.log("chain id            ", block.chainid);
        console.log("QUSD (proxy = token)", address(token));
        console.log("logic contract      ", logic);
        console.log("deployer (owner now)", deployer);
        console.log("pending owner       ", token.pendingOwner());
        console.log("minter              ", token.minter());
        console.log("compliance officer  ", token.complianceOfficer());
        console.log("blocked property    ", token.blockedPropertyAccount());
        console.log("mint allowance      ", token.mintAllowance());
    }
}
