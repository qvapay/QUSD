// SPDX-License-Identifier: ISC
pragma solidity 0.8.28;

import {Test} from "forge-std/src/Test.sol";
import {Ownable} from "@openzeppelin-contracts/access/Ownable.sol";
import {ERC1967Utils} from "@openzeppelin-contracts/proxy/ERC1967/ERC1967Utils.sol";
import {Initializable} from "@openzeppelin-contracts-upgradeable/proxy/utils/Initializable.sol";
import {UUPSUpgradeable} from "@openzeppelin-contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import {QUSD} from "../src/QUSD.sol";
import {QUSDProxy} from "./utils/QUSDProxy.sol";

/// Stand-in for a future version: same storage, one variable appended.
contract QUSDV2Mock is QUSD {
    uint256 public addedInV2;

    function setAddedInV2(uint256 value) external onlyOwner {
        addedInV2 = value;
    }
}

/// Logic with no upgrade function: pointing the proxy at it would lock the token forever.
contract NotUpgradeable {
    function decimals() external pure returns (uint8) {
        return 8;
    }
}

contract QUSDTest is Test {
    uint256 constant ONE = 1e8; // 1 QUSD (8 decimals)

    QUSD token;
    address owner = makeAddr("owner");
    address minter = makeAddr("minter");
    address cco = makeAddr("cco");
    address vault = makeAddr("blocked-property");
    address alice = makeAddr("alice");
    address bob = makeAddr("bob");
    address carol = makeAddr("carol");

    function setUp() public {
        token = QUSDProxy.deploy(owner);
        vm.startPrank(owner);
        token.setMinter(minter);
        token.setMintAllowance(1_000_000 * ONE);
        token.setComplianceOfficer(cco);
        token.setBlockedPropertyAccount(vault);
        vm.stopPrank();
    }

    function _mint(address to, uint256 amount) internal {
        vm.prank(minter);
        token.mint(to, amount);
    }

    function _block(address who) internal {
        vm.prank(cco);
        token.blockAccount(who, "CASE-1");
    }

    // --- metadata and roles ---------------------------------------------------------------

    function test_identity() public view {
        assertEq(token.name(), "QvaPayUSD");
        assertEq(token.symbol(), "QUSD");
        assertEq(token.decimals(), 8);
        assertEq(token.totalSupply(), 0);
    }

    function test_deployerOwnerHoldsEveryRoleAtDeploy() public {
        QUSD fresh = QUSDProxy.deploy(owner);
        assertEq(fresh.owner(), owner);
        assertEq(fresh.minter(), owner);
        assertEq(fresh.complianceOfficer(), owner);
        assertEq(fresh.blockedPropertyAccount(), owner);
        assertFalse(fresh.paused());
        assertEq(fresh.mintAllowance(), 0); // nothing can be minted until the owner allows it
    }

    // --- issuance -------------------------------------------------------------------------

    function test_minterMintsAndEventCarriesMemo() public {
        vm.expectEmit();
        emit QUSD.Mint(alice, ONE, bytes32("ledger-1"), minter);
        vm.prank(minter);
        token.mintMemo(alice, ONE, bytes32("ledger-1"));
        assertEq(token.balanceOf(alice), ONE);
        assertEq(token.totalSupply(), ONE);
    }

    function test_onlyMinterMints_ownerIncluded() public {
        vm.expectRevert(QUSD.MinterOnly.selector);
        vm.prank(owner);
        token.mint(alice, ONE);
        vm.expectRevert(QUSD.MinterOnly.selector);
        vm.prank(cco);
        token.mint(alice, ONE);
    }

    function test_mintRefusesZeroBlockedRecipientAndPause() public {
        vm.expectRevert(QUSD.InvalidParameters.selector);
        vm.prank(minter);
        token.mint(alice, 0);

        _block(alice);
        vm.expectRevert(abi.encodeWithSelector(QUSD.AccountBlocked.selector, alice));
        vm.prank(minter);
        token.mint(alice, ONE);

        vm.prank(cco);
        token.pause();
        vm.expectRevert(QUSD.TokenPaused.selector);
        vm.prank(minter);
        token.mint(bob, ONE);
    }

    function test_minterBurnsOnlyItsOwnBalance_evenWhilePaused() public {
        _mint(minter, 5 * ONE);
        _mint(alice, 5 * ONE);
        vm.prank(cco);
        token.pause();

        vm.expectEmit();
        emit QUSD.Burn(minter, 2 * ONE, bytes32("ledger-2"), minter);
        vm.prank(minter);
        token.burnMemo(2 * ONE, bytes32("ledger-2"));
        assertEq(token.balanceOf(minter), 3 * ONE);
        assertEq(token.balanceOf(alice), 5 * ONE); // there is no way to name another holder
        assertEq(token.totalSupply(), 8 * ONE);

        vm.expectRevert(QUSD.MinterOnly.selector);
        vm.prank(alice);
        token.burn(ONE);
    }

    // --- transfers ------------------------------------------------------------------------

    function test_transferRefusedWhenSenderRecipientOrOperatorIsBlocked() public {
        _mint(alice, 10 * ONE);
        _mint(bob, 10 * ONE);
        vm.prank(alice);
        token.approve(bob, ONE); // granted while bob was still clean

        _block(bob);
        vm.expectRevert(abi.encodeWithSelector(QUSD.AccountBlocked.selector, bob));
        vm.prank(alice);
        token.transfer(bob, ONE); // blocked recipient
        vm.expectRevert(abi.encodeWithSelector(QUSD.AccountBlocked.selector, bob));
        vm.prank(bob);
        token.transfer(alice, ONE); // blocked sender

        // a blocked operator cannot move a clean holder's funds through an older allowance
        vm.expectRevert(abi.encodeWithSelector(QUSD.AccountBlocked.selector, bob));
        vm.prank(bob);
        token.transferFrom(alice, carol, ONE);

        vm.prank(cco);
        token.unblockAccount(bob);
        vm.prank(bob);
        token.transferFrom(alice, carol, ONE);
        assertEq(token.balanceOf(carol), ONE);
    }

    function test_pauseStopsTransfers_unpauseRestores() public {
        _mint(alice, ONE);
        vm.prank(cco);
        token.pause();
        vm.expectRevert(QUSD.TokenPaused.selector);
        vm.prank(alice);
        token.transfer(bob, ONE);
        vm.prank(cco);
        token.unpause();
        vm.prank(alice);
        token.transfer(bob, ONE);
        assertEq(token.balanceOf(bob), ONE);
    }

    function test_transferToTheTokenContractIsRefused() public {
        _mint(alice, ONE);
        vm.expectRevert(QUSD.InvalidParameters.selector);
        vm.prank(alice);
        token.transfer(address(token), ONE);
    }

    // --- compliance -----------------------------------------------------------------------

    function test_onlyComplianceBlocks_ownerIsBackstop_minterIsNot() public {
        vm.expectRevert(QUSD.ComplianceOnly.selector);
        vm.prank(minter);
        token.blockAccount(alice, "X");

        vm.prank(owner);
        token.blockAccount(alice, "CASE-OWNER");
        assertTrue(token.isBlocked(alice));
        assertEq(token.blockedSince(alice), block.timestamp);

        vm.expectRevert(QUSD.ComplianceOnly.selector);
        vm.prank(alice);
        token.unblockAccount(alice);
    }

    function test_blockedPropertyAccountCanNeverBeBlocked() public {
        vm.expectRevert(QUSD.InvalidParameters.selector);
        vm.prank(cco);
        token.blockAccount(vault, "X");

        _block(alice);
        vm.expectRevert(abi.encodeWithSelector(QUSD.AccountBlocked.selector, alice));
        vm.prank(owner);
        token.setBlockedPropertyAccount(alice);
    }

    function test_unblockRequiresAPriorBlock() public {
        vm.expectRevert(abi.encodeWithSelector(QUSD.AccountNotBlocked.selector, alice));
        vm.prank(cco);
        token.unblockAccount(alice);
    }

    function test_seizeNeedsABlock_movesToVault_supplyUnchanged_worksWhilePaused() public {
        _mint(alice, 10 * ONE);
        vm.expectRevert(abi.encodeWithSelector(QUSD.AccountNotBlocked.selector, alice));
        vm.prank(cco);
        token.seize(alice, ONE, "ORDER-1");

        _block(alice);
        vm.prank(cco);
        token.pause();

        vm.expectEmit();
        emit QUSD.Seized(alice, 4 * ONE, vault, "ORDER-1", cco);
        vm.prank(cco);
        token.seize(alice, 4 * ONE, "ORDER-1");
        assertEq(token.balanceOf(alice), 6 * ONE);
        assertEq(token.balanceOf(vault), 4 * ONE);
        assertEq(token.totalSupply(), 10 * ONE);

        vm.expectRevert(QUSD.ComplianceOnly.selector);
        vm.prank(minter);
        token.seize(alice, ONE, "ORDER-1");
    }

    function test_burnByOrderNeedsABlock_reducesSupply_worksWhilePaused() public {
        _mint(alice, 10 * ONE);
        vm.expectRevert(abi.encodeWithSelector(QUSD.AccountNotBlocked.selector, alice));
        vm.prank(cco);
        token.burnByOrder(alice, ONE, "ORDER-2");

        _block(alice);
        vm.prank(cco);
        token.pause();
        vm.expectEmit();
        emit QUSD.BurnedByOrder(alice, 3 * ONE, "ORDER-2", cco);
        vm.prank(cco);
        token.burnByOrder(alice, 3 * ONE, "ORDER-2");
        assertEq(token.balanceOf(alice), 7 * ONE);
        assertEq(token.totalSupply(), 7 * ONE);
    }

    // --- governance -----------------------------------------------------------------------

    function test_ownershipIsTwoStepAndCannotBeRenounced() public {
        vm.prank(owner);
        token.transferOwnership(alice);
        assertEq(token.owner(), owner); // nothing changes until the new owner accepts
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, bob));
        vm.prank(bob);
        token.acceptOwnership();
        vm.prank(alice);
        token.acceptOwnership();
        assertEq(token.owner(), alice);

        vm.expectRevert(QUSD.RenounceDisabled.selector);
        vm.prank(alice);
        token.renounceOwnership();
    }

    function test_onlyOwnerRotatesRoles() public {
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, cco));
        vm.prank(cco);
        token.setMinter(cco);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, minter));
        vm.prank(minter);
        token.setComplianceOfficer(minter);

        vm.prank(owner);
        token.setMinter(alice);
        vm.expectRevert(QUSD.MinterOnly.selector); // the old minter is out at once
        vm.prank(minter);
        token.mint(bob, ONE);
        vm.prank(alice);
        token.mint(bob, ONE);
    }

    // --- sponsored approval ---------------------------------------------------------------

    function test_permitLetsARelayerPayForTheApproval() public {
        (address holder, uint256 pk) = makeAddrAndKey("holder");
        uint256 deadline = block.timestamp + 1 hours;
        bytes32 structHash = keccak256(
            abi.encode(
                keccak256("Permit(address owner,address spender,uint256 value,uint256 nonce,uint256 deadline)"),
                holder,
                bob,
                5 * ONE,
                token.nonces(holder),
                deadline
            )
        );
        (uint8 v, bytes32 r, bytes32 s) =
            vm.sign(pk, keccak256(abi.encodePacked("\x19\x01", token.DOMAIN_SEPARATOR(), structHash)));

        assertEq(holder.balance, 0); // the holder never needs BNB
        vm.prank(carol); // any relayer
        token.permit(holder, bob, 5 * ONE, deadline, v, r, s);
        assertEq(token.allowance(holder, bob), 5 * ONE);
    }

    // --- controls beyond qusd-v2 ----------------------------------------------------------

    function test_mintIsCappedByTheAllowanceOnlyTheOwnerSets() public {
        vm.prank(owner);
        token.setMintAllowance(10 * ONE);

        _mint(alice, 7 * ONE);
        assertEq(token.mintAllowance(), 3 * ONE);
        vm.expectRevert(abi.encodeWithSelector(QUSD.MintAllowanceExceeded.selector, 4 * ONE, 3 * ONE));
        vm.prank(minter);
        token.mint(alice, 4 * ONE); // a stolen minter key stops here
        _mint(alice, 3 * ONE);
        assertEq(token.totalSupply(), 10 * ONE);
        assertEq(token.mintAllowance(), 0);
    }

    function test_burningDoesNotGiveTheAllowanceBack_andTheMinterCannotRaiseIt() public {
        vm.prank(owner);
        token.setMintAllowance(5 * ONE);
        _mint(minter, 5 * ONE);
        vm.prank(minter);
        token.burn(5 * ONE);
        assertEq(token.mintAllowance(), 0);

        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, minter));
        vm.prank(minter);
        token.setMintAllowance(1_000 * ONE);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, cco));
        vm.prank(cco);
        token.setMintAllowance(1_000 * ONE);

        vm.expectEmit();
        emit QUSD.MintAllowanceSet(2 * ONE, owner);
        vm.prank(owner);
        token.setMintAllowance(2 * ONE);
    }

    function test_blockedMinterCannotBurn_frozenTokensOnlyLeaveUnderAnOrder() public {
        _mint(minter, 5 * ONE);
        _block(minter);
        vm.expectRevert(abi.encodeWithSelector(QUSD.AccountBlocked.selector, minter));
        vm.prank(minter);
        token.burn(ONE);

        vm.prank(cco);
        token.burnByOrder(minter, ONE, "ORDER-3");
        assertEq(token.balanceOf(minter), 4 * ONE);
    }

    function test_blockedAccountCannotApproveNorBeApproved_bySignatureEither() public {
        _block(bob);
        vm.expectRevert(abi.encodeWithSelector(QUSD.AccountBlocked.selector, bob));
        vm.prank(bob);
        token.approve(alice, ONE); // frozen holder
        vm.expectRevert(abi.encodeWithSelector(QUSD.AccountBlocked.selector, bob));
        vm.prank(alice);
        token.approve(bob, ONE); // frozen spender

        (address holder, uint256 pk) = makeAddrAndKey("holder");
        uint256 deadline = block.timestamp + 1 hours;
        bytes32 structHash = keccak256(
            abi.encode(
                keccak256("Permit(address owner,address spender,uint256 value,uint256 nonce,uint256 deadline)"),
                holder,
                alice,
                ONE,
                token.nonces(holder),
                deadline
            )
        );
        (uint8 v, bytes32 r, bytes32 s) =
            vm.sign(pk, keccak256(abi.encodePacked("\x19\x01", token.DOMAIN_SEPARATOR(), structHash)));
        _block(holder);
        vm.expectRevert(abi.encodeWithSelector(QUSD.AccountBlocked.selector, holder));
        token.permit(holder, alice, ONE, deadline, v, r, s); // a signature made before the block is dead too
    }

    // --- upgradeability -------------------------------------------------------------------

    function _logic() internal view returns (address) {
        return address(uint160(uint256(vm.load(address(token), ERC1967Utils.IMPLEMENTATION_SLOT))));
    }

    function _upgrade(address newLogic) internal {
        vm.prank(owner);
        token.upgradeToAndCall(newLogic, "");
    }

    function test_logicContractCannotBeInitialized_andTheProxyOnlyOnce() public {
        QUSD logic = QUSD(_logic());
        vm.expectRevert(Initializable.InvalidInitialization.selector);
        logic.initialize(bob); // nobody can take over the logic contract
        assertEq(logic.owner(), address(0));

        vm.expectRevert(Initializable.InvalidInitialization.selector);
        token.initialize(bob); // nor re-run the setup of the live token
        assertEq(token.owner(), owner);
    }

    function test_onlyTheOwnerUpgrades_notTheMinterNorTheComplianceOfficer() public {
        address v2 = address(new QUSDV2Mock());
        address[3] memory others = [minter, cco, alice];
        for (uint256 i = 0; i < others.length; i++) {
            vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, others[i]));
            vm.prank(others[i]);
            token.upgradeToAndCall(v2, "");
        }

        address v1 = _logic();
        vm.expectRevert(UUPSUpgradeable.UUPSUnauthorizedCallContext.selector);
        vm.prank(owner);
        QUSD(v1).upgradeToAndCall(v2, ""); // only through the proxy

        _upgrade(v2);
        assertEq(_logic(), v2);
    }

    function test_upgradeKeepsBalancesRolesBlocklistAndSignatures_evenWhilePaused() public {
        _mint(alice, 10 * ONE);
        vm.prank(alice);
        token.approve(carol, 3 * ONE);
        _block(bob);
        vm.prank(cco);
        token.pause();
        bytes32 domain = token.DOMAIN_SEPARATOR();
        uint256 allowanceLeft = token.mintAllowance();

        _upgrade(address(new QUSDV2Mock()));

        assertEq(token.name(), "QvaPayUSD");
        assertEq(token.decimals(), 8);
        assertEq(token.balanceOf(alice), 10 * ONE);
        assertEq(token.totalSupply(), 10 * ONE);
        assertEq(token.allowance(alice, carol), 3 * ONE);
        assertEq(token.owner(), owner);
        assertEq(token.minter(), minter);
        assertEq(token.complianceOfficer(), cco);
        assertEq(token.blockedPropertyAccount(), vault);
        assertEq(token.mintAllowance(), allowanceLeft);
        assertTrue(token.isBlocked(bob));
        assertTrue(token.paused());
        assertEq(token.DOMAIN_SEPARATOR(), domain); // signed permits stay valid

        // the new logic is live, and the old rules still hold
        vm.prank(owner);
        QUSDV2Mock(address(token)).setAddedInV2(7);
        assertEq(QUSDV2Mock(address(token)).addedInV2(), 7);
        vm.prank(cco);
        token.unpause();
        vm.expectRevert(abi.encodeWithSelector(QUSD.AccountBlocked.selector, bob));
        vm.prank(alice);
        token.transfer(bob, ONE);
    }

    function test_upgradeToLogicThatCannotUpgradeAgainIsRefused() public {
        address dead = address(new NotUpgradeable());
        vm.expectRevert(abi.encodeWithSelector(ERC1967Utils.ERC1967InvalidImplementation.selector, dead));
        vm.prank(owner);
        token.upgradeToAndCall(dead, "");
    }

    /// A new version may only append variables. If this test fails, the layout moved and an
    /// upgrade would corrupt the live token.
    function test_storageLayoutIsPinned() public {
        _block(bob);
        vm.prank(cco);
        token.pause();
        address proxy = address(token);

        assertEq(vm.load(proxy, bytes32(uint256(0))), bytes32(uint256(uint160(minter))));
        assertEq(vm.load(proxy, bytes32(uint256(1))), bytes32(uint256(uint160(cco))));
        assertEq(vm.load(proxy, bytes32(uint256(2))), bytes32((uint256(1) << 160) | uint256(uint160(vault)))); // paused sits above the address
        assertEq(vm.load(proxy, bytes32(uint256(3))), bytes32(token.mintAllowance()));
        assertEq(vm.load(proxy, keccak256(abi.encode(bob, uint256(4)))), bytes32(uint256(token.blockedSince(bob))));
    }
}
