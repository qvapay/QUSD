// SPDX-License-Identifier: ISC
pragma solidity 0.8.28;

import {Test} from "forge-std/src/Test.sol";
import {IERC20} from "@openzeppelin-contracts/token/ERC20/IERC20.sol";
import {QUSD} from "../../src/QUSD.sol";
import {QUSDProxy} from "../utils/QUSDProxy.sol";
import {SeedPancakePool} from "../../script/SeedPancakePool.s.sol";
import {
    PancakeV3,
    IPancakeV3Factory,
    IPancakeV3Pool,
    IPancakeV3PositionManager,
    IPancakeV3Router
} from "../../script/PancakeV3.sol";

/// Runs `script/SeedPancakePool.s.sol` against the real PancakeSwap v3 on a fork of BSC
/// mainnet, with 1,000 QUSD and 1,000 USDT. It uses a fresh QUSD whose address sorts before
/// USDT, as the live token's does, so the tests keep working once the live pool exists.
/// Skipped unless BSC_RPC_URL is set.
contract SeedPancakePoolForkTest is Test {
    address constant LIVE_QUSD = 0x3CeFc72C4d7c07C4158D9BE1c0AE056eF71fF637;
    IERC20 constant USDT = IERC20(PancakeV3.USDT);
    IPancakeV3PositionManager constant NPM = PancakeV3.NPM;

    uint256 constant QUSD_UNIT = 1e8;
    uint256 constant USDT_UNIT = 1e18;
    uint256 constant PAR = 1e10; // USDT base units per QUSD base unit at 1:1

    SeedPancakePool script;
    QUSD TOKEN;
    address seeder = DEFAULT_SENDER; // the account a script broadcasts from inside a test
    address lpOwner = makeAddr("lp-cold-wallet");
    address user = makeAddr("user");
    address stranger = makeAddr("stranger");
    address treasury = makeAddr("treasury");
    address cco = makeAddr("cco");

    function setUp() public {
        string memory url = vm.envOr("BSC_RPC_URL", string(""));
        if (bytes(url).length == 0) {
            vm.skip(true);
            return;
        }
        vm.createSelectFork(url);
        script = new SeedPancakePool();

        TOKEN = _freshQusd(true);
        vm.startPrank(treasury);
        TOKEN.setComplianceOfficer(cco);
        TOKEN.mint(seeder, 1_000 * QUSD_UNIT);
        TOKEN.mint(user, 1_000 * QUSD_UNIT);
        vm.stopPrank();
        deal(address(USDT), seeder, 1_000 * USDT_UNIT);
        deal(address(USDT), user, 5_000 * USDT_UNIT);
    }

    /// A new QUSD on the wanted side of USDT, owned and minted by the treasury.
    function _freshQusd(bool sortsBeforeUsdt) internal returns (QUSD token) {
        do {
            token = QUSDProxy.deploy(treasury);
        } while ((address(token) < address(USDT)) != sortsBeforeUsdt);
        vm.prank(treasury);
        token.setMintAllowance(2_000 * QUSD_UNIT);
    }

    function _seed() internal view returns (SeedPancakePool.Seed memory) {
        return SeedPancakePool.Seed({
            qusd: address(TOKEN),
            quote: address(USDT),
            lpOwner: lpOwner,
            qusdAmount: 1_000 * QUSD_UNIT,
            quoteAmount: 1_000 * USDT_UNIT,
            halfRange: 10
        });
    }

    function _pool() internal view returns (address) {
        return IPancakeV3Factory(NPM.factory()).getPool(address(TOKEN), address(USDT), PancakeV3.FEE);
    }

    function _swap(address from, IERC20 tokenIn, IERC20 tokenOut, uint256 amountIn) internal returns (uint256 out) {
        vm.startPrank(from);
        tokenIn.approve(address(PancakeV3.ROUTER), amountIn);
        out = PancakeV3.ROUTER
            .exactInputSingle(
                IPancakeV3Router.ExactInputSingleParams({
                    tokenIn: address(tokenIn),
                    tokenOut: address(tokenOut),
                    fee: PancakeV3.FEE,
                    recipient: from,
                    deadline: vm.getBlockTimestamp(),
                    amountIn: amountIn,
                    amountOutMinimum: 0,
                    sqrtPriceLimitX96: 0
                })
            );
        vm.stopPrank();
    }

    function _expectSwapReverts(address from, IERC20 tokenIn, IERC20 tokenOut, uint256 amountIn) internal {
        vm.startPrank(from);
        USDT.approve(address(PancakeV3.ROUTER), amountIn); // QUSD refuses the approval of a blocked holder
        vm.expectRevert();
        PancakeV3.ROUTER
            .exactInputSingle(
                IPancakeV3Router.ExactInputSingleParams(
                    address(tokenIn), address(tokenOut), PancakeV3.FEE, from, block.timestamp, amountIn, 0, 0
                )
            );
        vm.stopPrank();
    }

    /// Removes the whole position and sends both tokens to `to`.
    function _withdrawAll(address from, uint256 tokenId, uint128 liquidity, address to)
        internal
        returns (uint256 amount0, uint256 amount1)
    {
        vm.startPrank(from);
        NPM.decreaseLiquidity(
            IPancakeV3PositionManager.DecreaseLiquidityParams(tokenId, liquidity, 0, 0, block.timestamp)
        );
        (amount0, amount1) =
            NPM.collect(IPancakeV3PositionManager.CollectParams(tokenId, to, type(uint128).max, type(uint128).max));
        vm.stopPrank();
    }

    // --- creation ------------------------------------------------------------------------

    function test_theLiveTokenSortsBeforeUsdt_likeTheOneUnderTest() public view {
        assertLt(uint160(LIVE_QUSD), uint160(address(USDT))); // QUSD is token0 on mainnet
        assertLt(uint160(address(TOKEN)), uint160(address(USDT)));
    }

    function test_seedCreatesThePoolAtPar_andTheLpOwnerHoldsThePosition() public {
        SeedPancakePool.Result memory r = script.seed(_seed());

        assertEq(r.pool, _pool());
        (uint160 price, int24 tick,,,,,) = IPancakeV3Pool(r.pool).slot0();
        assertEq(price, uint160(1e5 << 96)); // exactly 1 QUSD = 1 USDT
        assertEq(tick, PancakeV3.PAR_TICK);
        assertEq(NPM.ownerOf(r.tokenId), lpOwner);
        assertEq(IPancakeV3Pool(r.pool).liquidity(), r.liquidity);

        emit log_named_decimal_uint("QUSD in the pool", r.qusdUsed, 8);
        emit log_named_decimal_uint("USDT in the pool", r.quoteUsed, 18);
        assertGe(r.qusdUsed, 990 * QUSD_UNIT);
        assertGe(r.quoteUsed, 990 * USDT_UNIT);
        assertEq(TOKEN.balanceOf(r.pool), r.qusdUsed);
        assertEq(USDT.balanceOf(r.pool), r.quoteUsed);
        // what did not fit stays with the payer; nothing is left in the position manager
        assertEq(TOKEN.balanceOf(seeder), 1_000 * QUSD_UNIT - r.qusdUsed);
        assertEq(USDT.balanceOf(seeder), 1_000 * USDT_UNIT - r.quoteUsed);
        assertEq(TOKEN.balanceOf(address(NPM)), 0);
    }

    function test_poolCreatedAheadAtPar_isSeededAllTheSame() public {
        vm.prank(stranger);
        address pool = NPM.createAndInitializePoolIfNecessary(
            address(TOKEN), address(USDT), PancakeV3.FEE, PancakeV3.parSqrtPriceX96(true)
        );
        SeedPancakePool.Result memory r = script.seed(_seed());
        assertEq(r.pool, pool);
        assertGe(r.qusdUsed, 990 * QUSD_UNIT);
    }

    /// Anyone can create the empty pool first, at any price. The script refuses, and if the
    /// pool appears between the simulation and the transaction, the transaction reverts.
    function test_poolCreatedAheadAtAnotherPrice_isRefused_andNothingIsSpent() public {
        uint160 par = PancakeV3.parSqrtPriceX96(true);
        uint160[3] memory prices = [par + par / 20_000, par - par / 20_000, par * 2]; // +-1 tick, 4x
        SeedPancakePool.Seed memory s = _seed();
        bytes[] memory payload = script.calls(s, block.timestamp + 1 hours);

        for (uint256 i = 0; i < prices.length; i++) {
            uint256 snapshot = vm.snapshotState();
            vm.prank(stranger);
            address pool =
                NPM.createAndInitializePoolIfNecessary(address(TOKEN), address(USDT), PancakeV3.FEE, prices[i]);

            vm.expectRevert(abi.encodeWithSelector(SeedPancakePool.PoolNotAtPar.selector, pool, prices[i]));
            script.seed(s);

            // the same transaction the script would have sent, had it not looked first
            vm.startPrank(seeder);
            TOKEN.approve(address(NPM), s.qusdAmount);
            USDT.approve(address(NPM), s.quoteAmount);
            vm.expectRevert(bytes("Price slippage check"));
            NPM.multicall(payload);
            vm.stopPrank();

            assertEq(TOKEN.balanceOf(seeder), 1_000 * QUSD_UNIT);
            assertEq(USDT.balanceOf(seeder), 1_000 * USDT_UNIT);
            vm.revertToState(snapshot);
        }
    }

    function test_seedRefusesWithoutTheFunds() public {
        vm.prank(seeder);
        TOKEN.transfer(stranger, 1);
        vm.expectRevert(
            abi.encodeWithSelector(
                SeedPancakePool.InsufficientBalance.selector, address(TOKEN), 1_000 * QUSD_UNIT - 1, 1_000 * QUSD_UNIT
            )
        );
        script.seed(_seed());
    }

    /// The same script with a QUSD whose address sorts after USDT, where every price flips.
    function test_seedWorksWhenQusdIsToken1() public {
        QUSD fresh = _freshQusd(false);
        vm.prank(treasury);
        fresh.mint(seeder, 1_000 * QUSD_UNIT);

        SeedPancakePool.Seed memory s = _seed();
        s.qusd = address(fresh);
        SeedPancakePool.Result memory r = script.seed(s);

        (, int24 tick,,,,,) = IPancakeV3Pool(r.pool).slot0();
        assertApproxEqAbs(tick, -PancakeV3.PAR_TICK, 1);
        assertGe(r.qusdUsed, 990 * QUSD_UNIT);
        assertGe(r.quoteUsed, 990 * USDT_UNIT);
        assertEq(fresh.balanceOf(r.pool), r.qusdUsed);
        assertEq(NPM.ownerOf(r.tokenId), lpOwner);
    }

    // --- trading -------------------------------------------------------------------------

    /// Exit criterion of the roadmap: a 500 QUSD swap costs less than 0.1% in total. Each
    /// direction is measured from par.
    function test_swap500EitherWay_costsLessThanTenBasisPoints() public {
        script.seed(_seed());
        uint256 atPar = vm.snapshotState();

        uint256 usdtOut = _swap(user, IERC20(address(TOKEN)), USDT, 500 * QUSD_UNIT);
        emit log_named_decimal_uint("500 QUSD -> USDT", usdtOut, 18);
        assertGe(usdtOut, 499.5e18);
        assertLt(usdtOut, 500 * USDT_UNIT);

        vm.revertToState(atPar);
        uint256 qusdOut = _swap(user, USDT, IERC20(address(TOKEN)), 500 * USDT_UNIT);
        emit log_named_decimal_uint("500 USDT -> QUSD", qusdOut, 8);
        assertGe(qusdOut, 499.5e8);
        assertLt(qusdOut, 500 * QUSD_UNIT);
    }

    /// Selling and buying back leaves the trader slightly short: the fee stays in the pool.
    function test_roundTripLosesOnlyTheFees() public {
        script.seed(_seed());
        uint256 usdtOut = _swap(user, IERC20(address(TOKEN)), USDT, 500 * QUSD_UNIT);
        uint256 qusdBack = _swap(user, USDT, IERC20(address(TOKEN)), usdtOut);
        emit log_named_decimal_uint("500 QUSD -> USDT -> QUSD", qusdBack, 8);
        assertLt(qusdBack, 500 * QUSD_UNIT);
        assertGe(qusdBack, 499.8e8); // two fees of 0.01%
    }

    /// The worst a buyer can do to the position: take every QUSD in it. It costs them a little
    /// over par, the position ends up all in USDT, and the next seller brings the price back.
    function test_buyingAllTheQusd_paysOverPar_andTheLpEndsWithMoreDollars() public {
        SeedPancakePool.Result memory r = script.seed(_seed());

        uint256 usdtBefore = USDT.balanceOf(user);
        uint256 bought = _swap(user, USDT, IERC20(address(TOKEN)), 5_000 * USDT_UNIT);
        uint256 paid = usdtBefore - USDT.balanceOf(user);
        emit log_named_decimal_uint("QUSD bought", bought, 8);
        emit log_named_decimal_uint("USDT paid", paid, 18);
        (, int24 tick,,,,,) = IPancakeV3Pool(r.pool).slot0();
        emit log_named_int("pool tick once it is empty of QUSD", tick);

        assertApproxEqAbs(bought, r.qusdUsed, 10); // all of it, bar rounding dust
        assertGt(paid, bought * PAR); // above 1:1
        assertLt(paid, bought * PAR * 1002 / 1000); // and below 1.002: it cannot spend the 5,000
        assertGt(tick, PancakeV3.PAR_TICK + 10); // the price leaves the range, where nothing trades

        // selling into the empty side trades at the top of the range, not at the stray price
        uint256 usdtOut = _swap(user, IERC20(address(TOKEN)), USDT, 100 * QUSD_UNIT);
        emit log_named_decimal_uint("100 QUSD -> USDT afterwards", usdtOut, 18);
        assertGe(usdtOut, 100 * USDT_UNIT);
        assertLt(usdtOut, 100.2e18);
        (, tick,,,,,) = IPancakeV3Pool(r.pool).slot0();
        assertGt(tick, PancakeV3.PAR_TICK); // back inside the range, still on the dear side
        assertLt(tick, PancakeV3.PAR_TICK + 10);

        (uint256 qusdBack, uint256 usdtBack) = _withdrawAll(lpOwner, r.tokenId, r.liquidity, lpOwner);
        emit log_named_decimal_uint("LP withdraws QUSD", qusdBack, 8);
        emit log_named_decimal_uint("LP withdraws USDT", usdtBack, 18);
        assertGt(qusdBack * PAR + usdtBack, r.qusdUsed * PAR + r.quoteUsed);
    }

    // --- custody of the position ---------------------------------------------------------

    function test_onlyTheLpOwnerWithdraws_andGetsBackWhatWentIn() public {
        SeedPancakePool.Result memory r = script.seed(_seed());
        IPancakeV3PositionManager.DecreaseLiquidityParams memory all =
            IPancakeV3PositionManager.DecreaseLiquidityParams(r.tokenId, r.liquidity, 0, 0, block.timestamp);

        vm.expectRevert(bytes("Not approved"));
        vm.prank(stranger);
        NPM.decreaseLiquidity(all);
        vm.expectRevert(bytes("Not approved")); // nor the wallet that paid for it
        vm.prank(seeder);
        NPM.decreaseLiquidity(all);
        vm.expectRevert(bytes("Not approved"));
        vm.prank(seeder);
        NPM.collect(IPancakeV3PositionManager.CollectParams(r.tokenId, seeder, type(uint128).max, type(uint128).max));

        (uint256 qusdBack, uint256 usdtBack) = _withdrawAll(lpOwner, r.tokenId, r.liquidity, lpOwner);
        assertApproxEqAbs(qusdBack, r.qusdUsed, 1);
        assertApproxEqAbs(usdtBack, r.quoteUsed, 1);
        assertEq(TOKEN.balanceOf(lpOwner), qusdBack);
        assertEq(USDT.balanceOf(lpOwner), usdtBack);
        assertLe(TOKEN.balanceOf(r.pool), 1);
    }

    // --- compliance controls against a live pool ------------------------------------------

    function test_blockedWalletCannotTrade_andPauseStopsThePool() public {
        SeedPancakePool.Result memory r = script.seed(_seed());
        IERC20 qusd = IERC20(address(TOKEN));

        vm.prank(cco);
        TOKEN.blockAccount(user, "CASE-1");
        _expectSwapReverts(user, USDT, qusd, 10 * USDT_UNIT); // cannot buy
        vm.expectRevert(abi.encodeWithSelector(QUSD.AccountBlocked.selector, user));
        vm.prank(user);
        TOKEN.approve(address(PancakeV3.ROUTER), 10 * QUSD_UNIT); // cannot even start a sale
        vm.prank(cco);
        TOKEN.unblockAccount(user);

        vm.prank(cco);
        TOKEN.pause();
        _expectSwapReverts(user, USDT, qusd, 10 * USDT_UNIT);
        // the LP cannot take its QUSD out either while the token is paused
        vm.startPrank(lpOwner);
        NPM.decreaseLiquidity(
            IPancakeV3PositionManager.DecreaseLiquidityParams(r.tokenId, r.liquidity, 0, 0, block.timestamp)
        );
        vm.expectRevert();
        NPM.collect(IPancakeV3PositionManager.CollectParams(r.tokenId, lpOwner, type(uint128).max, type(uint128).max));
        vm.stopPrank();

        vm.prank(cco);
        TOKEN.unpause();
        vm.prank(lpOwner);
        (uint256 qusdBack,) = NPM.collect(
            IPancakeV3PositionManager.CollectParams(r.tokenId, lpOwner, type(uint128).max, type(uint128).max)
        );
        assertApproxEqAbs(qusdBack, r.qusdUsed, 1);
    }

    /// Blocking the pool's address halts every swap and withdrawal that moves QUSD. Seizing
    /// from it would take the liquidity providers' tokens, not a wrongdoer's.
    function test_blockingThePoolFreezesIt_andSeizingFromItShortsTheLp() public {
        SeedPancakePool.Result memory r = script.seed(_seed());
        IERC20 qusd = IERC20(address(TOKEN));

        vm.prank(cco);
        TOKEN.blockAccount(r.pool, "CASE-2");
        _expectSwapReverts(user, USDT, qusd, 10 * USDT_UNIT);
        vm.startPrank(user);
        qusd.approve(address(PancakeV3.ROUTER), 10 * QUSD_UNIT);
        vm.expectRevert();
        PancakeV3.ROUTER
            .exactInputSingle(
                IPancakeV3Router.ExactInputSingleParams(
                    address(TOKEN), address(USDT), PancakeV3.FEE, user, block.timestamp, 10 * QUSD_UNIT, 0, 0
                )
            );
        vm.stopPrank();

        vm.startPrank(cco);
        TOKEN.seize(r.pool, r.qusdUsed, "ORDER-2");
        TOKEN.unblockAccount(r.pool);
        vm.stopPrank();
        assertEq(TOKEN.balanceOf(r.pool), 0);

        vm.startPrank(lpOwner);
        NPM.decreaseLiquidity(
            IPancakeV3PositionManager.DecreaseLiquidityParams(r.tokenId, r.liquidity, 0, 0, block.timestamp)
        );
        vm.expectRevert(); // the pool owes QUSD it no longer holds
        NPM.collect(IPancakeV3PositionManager.CollectParams(r.tokenId, lpOwner, type(uint128).max, type(uint128).max));
        vm.stopPrank();
    }

    /// A limit of the blocklist: it freezes QUSD held by an address, not a claim on QUSD held
    /// by the pool. A blocked position owner can still send the proceeds to another wallet.
    function test_blockedLpOwnerCanStillCollectToAnotherWallet() public {
        SeedPancakePool.Result memory r = script.seed(_seed());
        vm.prank(cco);
        TOKEN.blockAccount(lpOwner, "CASE-3");

        vm.startPrank(lpOwner);
        NPM.decreaseLiquidity(
            IPancakeV3PositionManager.DecreaseLiquidityParams(r.tokenId, r.liquidity, 0, 0, block.timestamp)
        );
        vm.expectRevert(); // not to itself
        NPM.collect(IPancakeV3PositionManager.CollectParams(r.tokenId, lpOwner, type(uint128).max, type(uint128).max));
        NPM.collect(IPancakeV3PositionManager.CollectParams(r.tokenId, stranger, type(uint128).max, type(uint128).max));
        vm.stopPrank();
        assertApproxEqAbs(TOKEN.balanceOf(stranger), r.qusdUsed, 1);
    }
}
