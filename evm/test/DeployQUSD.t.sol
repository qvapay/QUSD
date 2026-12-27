// SPDX-License-Identifier: ISC
pragma solidity 0.8.28;

import {Test} from "forge-std/src/Test.sol";
import {Ownable} from "@openzeppelin-contracts/access/Ownable.sol";
import {ERC1967Utils} from "@openzeppelin-contracts/proxy/ERC1967/ERC1967Utils.sol";
import {Initializable} from "@openzeppelin-contracts-upgradeable/proxy/utils/Initializable.sol";
import {QUSD} from "../src/QUSD.sol";
import {DeployQUSD} from "../script/DeployQUSD.s.sol";

contract DeployQUSDTest is Test {
    address owner = makeAddr("cold-owner");
    address minter = makeAddr("minter");
    address cco = makeAddr("cco");
    address vault = makeAddr("blocked-property");

    function _roles(address minter_) internal view returns (DeployQUSD.Roles memory) {
        return DeployQUSD.Roles(owner, minter_, cco, vault, 0);
    }

    function test_deployAssignsEveryRole_andTheColdOwnerTakesOverByAccepting() public {
        QUSD token = new DeployQUSD().deploy(_roles(minter));

        assertEq(token.minter(), minter);
        assertEq(token.complianceOfficer(), cco);
        assertEq(token.blockedPropertyAccount(), vault);
        assertEq(token.mintAllowance(), 0);
        assertEq(token.totalSupply(), 0);
        assertEq(token.pendingOwner(), owner);
        address deployer = token.owner();
        assertTrue(deployer != owner);

        vm.prank(owner);
        token.acceptOwnership();
        assertEq(token.owner(), owner);
        address newLogic = address(new QUSD());
        bytes memory notOwner = abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, deployer);
        vm.expectRevert(notOwner); // the deployer is out
        vm.prank(deployer);
        token.setMinter(deployer);
        vm.expectRevert(notOwner); // and can no longer upgrade
        vm.prank(deployer);
        token.upgradeToAndCall(newLogic, "");
    }

    function test_deployedTokenIsAProxy_andItsLogicIsLocked() public {
        QUSD token = new DeployQUSD().deploy(_roles(minter));
        address logic = address(uint160(uint256(vm.load(address(token), ERC1967Utils.IMPLEMENTATION_SLOT))));
        assertTrue(logic != address(0) && logic != address(token));
        vm.expectRevert(Initializable.InvalidInitialization.selector);
        QUSD(logic).initialize(address(this));
    }

    function test_mainnetDeployRefusesSharedRoles() public {
        vm.chainId(56);
        DeployQUSD script = new DeployQUSD();
        vm.expectRevert(abi.encodeWithSelector(DeployQUSD.SharedRole.selector, "minter = owner"));
        script.deploy(_roles(owner)); // minter = owner
    }
}
