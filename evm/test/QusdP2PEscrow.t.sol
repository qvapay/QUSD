// SPDX-License-Identifier: ISC
pragma solidity 0.8.28;

import {Test} from "forge-std/src/Test.sol";
import {IERC20} from "@openzeppelin-contracts/token/ERC20/IERC20.sol";
import {ERC2771Forwarder} from "@openzeppelin-contracts/metatx/ERC2771Forwarder.sol";
import {QUSD} from "../src/QUSD.sol";
import {QUSDProxy} from "./utils/QUSDProxy.sol";
import {QusdP2PEscrow} from "../src/QusdP2PEscrow.sol";

contract QusdP2PEscrowTest is Test {
    uint256 constant ONE = 1e8;
    uint256 constant AMOUNT = 100 * ONE;
    uint64 constant WINDOW = 30 minutes;
    bytes32 constant TERMS = keccak256("BANK_CUP @ 1200, transfermovil");

    QUSD token;
    ERC2771Forwarder forwarder;
    QusdP2PEscrow escrow;

    address owner = makeAddr("owner");
    address cco = makeAddr("cco");
    address vault = makeAddr("blocked-property");
    address arbiter = makeAddr("arbiter");
    address relayer = makeAddr("relayer");
    address stranger = makeAddr("stranger");
    address seller;
    uint256 sellerKey;
    address buyer;
    uint256 buyerKey;

    function setUp() public {
        (seller, sellerKey) = makeAddrAndKey("seller");
        (buyer, buyerKey) = makeAddrAndKey("buyer");

        token = QUSDProxy.deploy(owner);
        forwarder = new ERC2771Forwarder("QvaPay Forwarder");
        escrow = new QusdP2PEscrow(IERC20(address(token)), address(forwarder), owner, arbiter, 10_000 * ONE);

        vm.startPrank(owner);
        token.setComplianceOfficer(cco);
        token.setBlockedPropertyAccount(vault);
        token.setMintAllowance(1_000 * ONE);
        token.mint(seller, 1_000 * ONE); // owner is still the minter
        vm.stopPrank();

        vm.prank(seller);
        token.approve(address(escrow), type(uint256).max);
    }

    // --- helpers --------------------------------------------------------------------------

    function _open(address buyer_) internal returns (uint256 id) {
        vm.prank(seller);
        id = escrow.open(buyer_, AMOUNT, TERMS, WINDOW);
    }

    /// Open offer taken and marked as paid by the buyer.
    function _paid() internal returns (uint256 id) {
        id = _open(buyer);
        vm.prank(buyer);
        escrow.markPaid(id);
    }

    function _state(uint256 id) internal view returns (QusdP2PEscrow.State) {
        return escrow.getTrade(id).state;
    }

    function _assertSolvent() internal view {
        assertEq(token.balanceOf(address(escrow)), escrow.totalLocked(), "escrow balance != locked");
    }

    function _wrongState(QusdP2PEscrow.State s) internal pure returns (bytes memory) {
        return abi.encodeWithSelector(QusdP2PEscrow.WrongState.selector, s);
    }

    // --- trade flow -----------------------------------------------------------------------

    function test_openOffer_take_markPaid_release() public {
        uint256 id = _open(address(0));
        assertEq(token.balanceOf(address(escrow)), AMOUNT);
        assertEq(uint8(_state(id)), uint8(QusdP2PEscrow.State.Open));

        vm.prank(buyer);
        escrow.take(id);
        QusdP2PEscrow.Trade memory t = escrow.getTrade(id);
        assertEq(t.buyer, buyer);
        assertEq(t.payDeadline, block.timestamp + WINDOW);

        vm.prank(buyer);
        escrow.markPaid(id);

        vm.expectEmit();
        emit QusdP2PEscrow.TradeReleased(id, buyer, AMOUNT, 0);
        vm.prank(seller);
        escrow.release(id);

        assertEq(token.balanceOf(buyer), AMOUNT);
        assertEq(uint8(_state(id)), uint8(QusdP2PEscrow.State.Released));
        _assertSolvent();

        vm.expectRevert(_wrongState(QusdP2PEscrow.State.Released));
        vm.prank(seller);
        escrow.release(id); // never twice
    }

    function test_openForOneBuyer_startsTheWindowAtOnce_andNobodyElseCanTake() public {
        uint256 id = _open(buyer);
        assertEq(uint8(_state(id)), uint8(QusdP2PEscrow.State.Taken));
        vm.expectRevert(_wrongState(QusdP2PEscrow.State.Taken));
        vm.prank(stranger);
        escrow.take(id);
    }

    function test_onlyThePartiesAct() public {
        uint256 id = _open(buyer);
        vm.expectRevert(QusdP2PEscrow.NotParty.selector);
        vm.prank(stranger);
        escrow.markPaid(id);
        vm.expectRevert(QusdP2PEscrow.NotParty.selector);
        vm.prank(buyer);
        escrow.release(id);
        vm.expectRevert(QusdP2PEscrow.NotParty.selector);
        vm.prank(stranger);
        escrow.cancel(id);
    }

    function test_sellerCancels_openAnytime_takenOnlyAfterTheWindow_neverOncePaid() public {
        uint256 a = _open(address(0));
        vm.prank(seller);
        escrow.cancel(a);
        assertEq(token.balanceOf(seller), 1_000 * ONE);

        uint256 b = _open(buyer);
        uint64 deadline = escrow.getTrade(b).payDeadline;
        vm.expectRevert(abi.encodeWithSelector(QusdP2PEscrow.TooEarly.selector, deadline));
        vm.prank(seller);
        escrow.cancel(b);
        vm.warp(deadline);
        vm.prank(seller);
        escrow.cancel(b);
        assertEq(token.balanceOf(seller), 1_000 * ONE);

        uint256 c = _paid();
        vm.warp(block.timestamp + 30 days);
        vm.expectRevert(_wrongState(QusdP2PEscrow.State.Paid));
        vm.prank(seller);
        escrow.cancel(c);
        _assertSolvent();
    }

    function test_buyerCanAlwaysWalkAway_fundsGoBackToTheSeller() public {
        uint256 id = _paid();
        vm.prank(buyer);
        escrow.cancel(id);
        assertEq(token.balanceOf(seller), 1_000 * ONE);
        assertEq(token.balanceOf(buyer), 0);
        _assertSolvent();
    }

    function test_openRules_amountCapWindowSelfDealAndClosedMarket() public {
        vm.startPrank(seller);
        vm.expectRevert(QusdP2PEscrow.InvalidParameters.selector);
        escrow.open(buyer, 0, TERMS, WINDOW);
        vm.expectRevert(QusdP2PEscrow.InvalidParameters.selector);
        escrow.open(buyer, 10_001 * ONE, TERMS, WINDOW);
        vm.expectRevert(QusdP2PEscrow.InvalidParameters.selector);
        escrow.open(seller, AMOUNT, TERMS, WINDOW);
        vm.expectRevert(QusdP2PEscrow.InvalidParameters.selector);
        escrow.open(buyer, AMOUNT, TERMS, 5 minutes);
        vm.expectRevert(QusdP2PEscrow.InvalidParameters.selector);
        escrow.open(buyer, AMOUNT, TERMS, 8 days);
        vm.stopPrank();

        uint256 id = _open(address(0));
        vm.expectRevert(QusdP2PEscrow.InvalidParameters.selector);
        vm.prank(seller);
        escrow.take(id); // the seller cannot take its own offer

        vm.prank(owner);
        escrow.setClosed(true);
        vm.expectRevert(QusdP2PEscrow.MarketClosed.selector);
        vm.prank(seller);
        escrow.open(buyer, AMOUNT, TERMS, WINDOW);
        vm.prank(buyer);
        escrow.take(id); // trades opened before the close still settle
        vm.prank(seller);
        escrow.release(id);
        _assertSolvent();
    }

    // --- disputes -------------------------------------------------------------------------

    function test_arbiterActsOnlyOnDisputedTrades_andOnlyBetweenTheParties() public {
        uint256 id = _paid();
        vm.expectRevert(_wrongState(QusdP2PEscrow.State.Paid));
        vm.prank(arbiter);
        escrow.resolve(id, true); // nobody asked for arbitration yet

        vm.expectRevert(QusdP2PEscrow.NotParty.selector);
        vm.prank(stranger);
        escrow.dispute(id);
        vm.prank(seller);
        escrow.dispute(id);

        vm.expectRevert(QusdP2PEscrow.NotParty.selector);
        vm.prank(owner);
        escrow.resolve(id, true); // the owner is not the arbiter

        vm.prank(arbiter);
        escrow.resolve(id, true);
        assertEq(token.balanceOf(buyer), AMOUNT);
        assertEq(token.balanceOf(arbiter), 0);
        vm.expectRevert(_wrongState(QusdP2PEscrow.State.Resolved));
        vm.prank(arbiter);
        escrow.resolve(id, false);
        _assertSolvent();
    }

    function test_arbiterCanReturnADisputedTradeToTheSeller() public {
        uint256 id = _paid();
        vm.prank(buyer);
        escrow.dispute(id);
        vm.prank(arbiter);
        escrow.resolve(id, false);
        assertEq(token.balanceOf(seller), 1_000 * ONE);
        assertEq(token.balanceOf(buyer), 0);
    }

    function test_disputeIsOnlyPossibleOncePaid_andSellerCanStillRelease() public {
        uint256 id = _open(buyer);
        vm.expectRevert(_wrongState(QusdP2PEscrow.State.Taken));
        vm.prank(seller);
        escrow.dispute(id);
        vm.prank(buyer);
        escrow.markPaid(id);
        vm.prank(buyer);
        escrow.dispute(id);
        vm.prank(seller);
        escrow.release(id); // the seller gives in without waiting for the arbiter
        assertEq(token.balanceOf(buyer), AMOUNT);
    }

    // --- fees -----------------------------------------------------------------------------

    function test_feeIsTakenOnRelease_andATradeKeepsTheFeeItStartedWith() public {
        address treasury = makeAddr("treasury");
        vm.prank(owner);
        escrow.setFee(50, treasury); // 0.5%
        uint256 id = _paid();
        vm.prank(owner);
        escrow.setFee(100, treasury); // raising it later does not touch open trades

        vm.prank(seller);
        escrow.release(id);
        assertEq(token.balanceOf(treasury), AMOUNT / 200);
        assertEq(token.balanceOf(buyer), AMOUNT - AMOUNT / 200);
        _assertSolvent();

        vm.expectRevert(QusdP2PEscrow.InvalidParameters.selector);
        vm.prank(owner);
        escrow.setFee(101, treasury); // capped at 1%
    }

    function testFuzz_releaseSplitsExactly(uint256 amount, uint16 feeBps) public {
        amount = bound(amount, 1, 1_000 * ONE);
        feeBps = uint16(bound(feeBps, 0, 100));
        address treasury = makeAddr("treasury");
        vm.prank(owner);
        escrow.setFee(feeBps, treasury);
        vm.prank(seller);
        uint256 id = escrow.open(buyer, amount, TERMS, WINDOW);
        vm.prank(seller);
        escrow.release(id);
        assertEq(token.balanceOf(buyer) + token.balanceOf(treasury), amount);
        assertEq(token.balanceOf(address(escrow)), 0);
        assertEq(escrow.totalLocked(), 0);
    }

    // --- compliance -----------------------------------------------------------------------

    function test_blockedSellerCannotPushFundsOutToACleanBuyer() public {
        uint256 id = _paid();
        vm.prank(cco);
        token.blockAccount(seller, "CASE-7");

        vm.expectRevert(abi.encodeWithSelector(QusdP2PEscrow.PartyBlocked.selector, seller));
        vm.prank(seller);
        escrow.release(id);
        vm.expectRevert(abi.encodeWithSelector(QusdP2PEscrow.PartyBlocked.selector, seller));
        vm.prank(buyer);
        escrow.cancel(id); // nor get them back through the buyer
        vm.prank(buyer);
        escrow.dispute(id);
        vm.expectRevert(abi.encodeWithSelector(QusdP2PEscrow.PartyBlocked.selector, seller));
        vm.prank(arbiter);
        escrow.resolve(id, true); // nor through the arbiter
        assertEq(token.balanceOf(address(escrow)), AMOUNT);
    }

    function test_blockedAccountsCannotOpenOrTake_andNothingIsReleasedToABlockedBuyer() public {
        uint256 id = _open(address(0));
        vm.prank(cco);
        token.blockAccount(buyer, "CASE-8");
        vm.expectRevert(abi.encodeWithSelector(QusdP2PEscrow.PartyBlocked.selector, buyer));
        vm.prank(buyer);
        escrow.take(id);
        vm.expectRevert(abi.encodeWithSelector(QusdP2PEscrow.PartyBlocked.selector, buyer));
        vm.prank(seller);
        escrow.open(buyer, AMOUNT, TERMS, WINDOW);

        vm.prank(cco);
        token.unblockAccount(buyer);
        vm.prank(buyer);
        escrow.take(id);
        vm.prank(cco);
        token.blockAccount(buyer, "CASE-8");
        vm.expectRevert(abi.encodeWithSelector(QusdP2PEscrow.PartyBlocked.selector, buyer));
        vm.prank(seller);
        escrow.release(id);

        // the trade survives the block: once lifted it settles normally
        vm.prank(cco);
        token.unblockAccount(buyer);
        vm.prank(seller);
        escrow.release(id);
        assertEq(token.balanceOf(buyer), AMOUNT);
    }

    function test_seizeTrade_takesOneTradeAndLeavesTheOthersSolvent() public {
        uint256 dirty = _paid();
        uint256 clean = _open(address(0));

        vm.expectRevert(QusdP2PEscrow.NotBlocked.selector);
        vm.prank(cco);
        escrow.seizeTrade(dirty, "ORDER-9"); // needs a prior block, like QUSD.seize

        vm.prank(cco);
        token.blockAccount(buyer, "CASE-9");
        vm.expectRevert(QusdP2PEscrow.NotParty.selector);
        vm.prank(arbiter);
        escrow.seizeTrade(dirty, "ORDER-9"); // only QUSD's compliance officer or owner
        vm.expectRevert(QusdP2PEscrow.NotBlocked.selector);
        vm.prank(cco);
        escrow.seizeTrade(clean, "ORDER-9"); // an unrelated trade cannot be touched

        vm.expectEmit();
        emit QusdP2PEscrow.TradeSeized(dirty, vault, AMOUNT, "ORDER-9", cco);
        vm.prank(cco);
        escrow.seizeTrade(dirty, "ORDER-9");
        assertEq(token.balanceOf(vault), AMOUNT);
        assertEq(uint8(_state(dirty)), uint8(QusdP2PEscrow.State.Seized));
        _assertSolvent();

        vm.expectRevert(_wrongState(QusdP2PEscrow.State.Seized));
        vm.prank(cco);
        escrow.seizeTrade(dirty, "ORDER-9");

        vm.prank(seller);
        escrow.cancel(clean); // the other trade still pays in full
        _assertSolvent();
    }

    function test_seizeTradeFollowsARotatedComplianceOfficer() public {
        uint256 id = _paid();
        address newCco = makeAddr("new-cco");
        vm.startPrank(owner);
        token.setComplianceOfficer(newCco);
        token.blockAccount(seller, "CASE-10"); // the owner is the backstop
        vm.stopPrank();

        vm.expectRevert(QusdP2PEscrow.NotParty.selector);
        vm.prank(cco);
        escrow.seizeTrade(id, "ORDER-10");
        vm.prank(newCco);
        escrow.seizeTrade(id, "ORDER-10");
        assertEq(token.balanceOf(vault), AMOUNT);
    }

    function test_tokenPause_freezesSettlementUntilUnpaused() public {
        uint256 id = _paid();
        vm.prank(cco);
        token.pause();
        vm.expectRevert(QUSD.TokenPaused.selector);
        vm.prank(seller);
        escrow.release(id);
        vm.expectRevert(QUSD.TokenPaused.selector);
        vm.prank(seller);
        escrow.open(buyer, AMOUNT, TERMS, WINDOW);

        vm.prank(cco);
        token.unpause();
        vm.prank(seller);
        escrow.release(id);
        assertEq(token.balanceOf(buyer), AMOUNT);
    }

    // --- sponsored gas --------------------------------------------------------------------

    function _permit(uint256 key, address holder, uint256 amount)
        internal
        view
        returns (uint256 deadline, uint8 v, bytes32 r, bytes32 s)
    {
        deadline = block.timestamp + 1 hours;
        bytes32 structHash = keccak256(
            abi.encode(
                keccak256("Permit(address owner,address spender,uint256 value,uint256 nonce,uint256 deadline)"),
                holder,
                address(escrow),
                amount,
                token.nonces(holder),
                deadline
            )
        );
        (v, r, s) = vm.sign(key, keccak256(abi.encodePacked("\x19\x01", token.DOMAIN_SEPARATOR(), structHash)));
    }

    /// The user signs the request; anyone (the relayer) can then submit it and pay the gas.
    function _signed(uint256 key, address from, bytes memory data)
        internal
        view
        returns (ERC2771Forwarder.ForwardRequestData memory req)
    {
        req.from = from;
        req.to = address(escrow);
        req.gas = 500_000;
        req.deadline = uint48(block.timestamp + 10 minutes);
        req.data = data;
        bytes32 domain = keccak256(
            abi.encode(
                keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)"),
                keccak256("QvaPay Forwarder"),
                keccak256("1"),
                block.chainid,
                address(forwarder)
            )
        );
        bytes32 structHash = keccak256(
            abi.encode(
                keccak256(
                    "ForwardRequest(address from,address to,uint256 value,uint256 gas,uint256 nonce,uint48 deadline,bytes data)"
                ),
                req.from,
                req.to,
                req.value,
                req.gas,
                forwarder.nonces(from),
                req.deadline,
                keccak256(req.data)
            )
        );
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(key, keccak256(abi.encodePacked("\x19\x01", domain, structHash)));
        req.signature = abi.encodePacked(r, s, v);
    }

    function test_sponsoredTrade_usersNeverHoldBNB() public {
        vm.prank(seller);
        token.approve(address(escrow), 0); // start from no allowance at all
        vm.deal(relayer, 1 ether);
        assertEq(seller.balance, 0);
        assertEq(buyer.balance, 0);

        // seller: one permit signature + one request signature, zero transactions of its own
        (uint256 deadline, uint8 v, bytes32 r, bytes32 s) = _permit(sellerKey, seller, AMOUNT);
        bytes memory openCall =
            abi.encodeCall(QusdP2PEscrow.openWithPermit, (address(0), AMOUNT, TERMS, WINDOW, deadline, v, r, s));
        ERC2771Forwarder.ForwardRequestData memory req = _signed(sellerKey, seller, openCall);
        vm.prank(relayer);
        forwarder.execute(req);

        uint256 id = escrow.lastTradeId();
        assertEq(escrow.getTrade(id).seller, seller); // the escrow sees the signer, not the relayer
        assertEq(token.balanceOf(address(escrow)), AMOUNT);

        req = _signed(buyerKey, buyer, abi.encodeCall(QusdP2PEscrow.take, (id)));
        vm.prank(relayer);
        forwarder.execute(req);
        req = _signed(buyerKey, buyer, abi.encodeCall(QusdP2PEscrow.markPaid, (id)));
        vm.prank(relayer);
        forwarder.execute(req);
        req = _signed(sellerKey, seller, abi.encodeCall(QusdP2PEscrow.release, (id)));
        vm.prank(relayer);
        forwarder.execute(req);

        assertEq(token.balanceOf(buyer), AMOUNT);
        assertEq(seller.balance + buyer.balance, 0);
        _assertSolvent();
    }

    function test_relayerCannotActForAUserWhoDidNotSign() public {
        uint256 id = _paid();
        // a release "from the seller" signed with the buyer's key
        ERC2771Forwarder.ForwardRequestData memory req =
            _signed(buyerKey, seller, abi.encodeCall(QusdP2PEscrow.release, (id)));
        vm.expectPartialRevert(ERC2771Forwarder.ERC2771ForwarderInvalidSigner.selector);
        vm.prank(relayer);
        forwarder.execute(req);

        // and appending an address by hand does nothing when the caller is not the forwarder
        (bool ok,) = address(escrow).call(abi.encodePacked(abi.encodeCall(QusdP2PEscrow.release, (id)), seller));
        assertFalse(ok);
        assertEq(token.balanceOf(address(escrow)), AMOUNT);
    }

    function test_openWithPermit_survivesSomeoneSubmittingThePermitFirst() public {
        vm.prank(seller);
        token.approve(address(escrow), 0);
        (uint256 deadline, uint8 v, bytes32 r, bytes32 s) = _permit(sellerKey, seller, AMOUNT);
        vm.prank(stranger); // front-runs the permit taken from the mempool
        token.permit(seller, address(escrow), AMOUNT, deadline, v, r, s);

        vm.prank(seller);
        uint256 id = escrow.openWithPermit(buyer, AMOUNT, TERMS, WINDOW, deadline, v, r, s);
        assertEq(escrow.getTrade(id).amount, AMOUNT);
    }

    // --- admin ----------------------------------------------------------------------------

    function test_onlyTheOwnerAdministers_andOwnershipCannotBeRenounced() public {
        vm.startPrank(arbiter);
        vm.expectRevert();
        escrow.setArbiter(arbiter);
        vm.expectRevert();
        escrow.setFee(10, arbiter);
        vm.expectRevert();
        escrow.setMaxTradeAmount(1);
        vm.expectRevert();
        escrow.setClosed(true);
        vm.stopPrank();

        vm.expectRevert(QusdP2PEscrow.RenounceDisabled.selector);
        vm.prank(owner);
        escrow.renounceOwnership();
    }
}
