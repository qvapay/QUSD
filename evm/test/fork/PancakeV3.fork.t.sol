// SPDX-License-Identifier: ISC
pragma solidity 0.8.28;

import {Test} from "forge-std/src/Test.sol";
import {IERC20} from "@openzeppelin-contracts/token/ERC20/IERC20.sol";
import {QUSD} from "../../src/QUSD.sol";
import {QUSDProxy} from "../utils/QUSDProxy.sol";

interface IPancakeV3PositionManager {
    struct MintParams {
        address token0;
        address token1;
        uint24 fee;
        int24 tickLower;
        int24 tickUpper;
        uint256 amount0Desired;
        uint256 amount1Desired;
        uint256 amount0Min;
        uint256 amount1Min;
        address recipient;
        uint256 deadline;
    }

    function createAndInitializePoolIfNecessary(address token0, address token1, uint24 fee, uint160 sqrtPriceX96)
        external
        payable
        returns (address pool);
    function mint(MintParams calldata params)
        external
        payable
        returns (uint256 tokenId, uint128 liquidity, uint256 amount0, uint256 amount1);
}

interface IPancakeV3Router {
    struct ExactInputSingleParams {
        address tokenIn;
        address tokenOut;
        uint24 fee;
        address recipient;
        uint256 deadline;
        uint256 amountIn;
        uint256 amountOutMinimum;
        uint160 sqrtPriceLimitX96;
    }

    function exactInputSingle(ExactInputSingleParams calldata params) external payable returns (uint256 amountOut);
}

/// Swap and LP need no contract of ours: this runs QUSD against the real PancakeSwap v3
/// on a fork of BSC mainnet. Skipped unless BSC_RPC_URL is set:
///   BSC_RPC_URL=https://bsc-dataseed.bnbchain.org forge test --match-path "test/fork/*" -vv
contract PancakeV3ForkTest is Test {
    IPancakeV3PositionManager constant NPM = IPancakeV3PositionManager(0x46A15B0b27311cedF172AB29E4f4766fbE7F4364);
    IPancakeV3Router constant ROUTER = IPancakeV3Router(0x1b81D678ffb9C0263b24A97847620C99d213eB14);
    IERC20 constant USDT = IERC20(0x55d398326f99059fF775485246999027B3197955); // 18 decimals on BSC

    uint24 constant FEE = 100; // 0.01% tier, tick spacing 1
    uint256 constant QUSD_UNIT = 1e8;
    uint256 constant USDT_UNIT = 1e18;
    int24 constant PAR_TICK = 230270; // log_1.0001(1e10): 1 QUSD (1e8 units) = 1 USDT (1e18 units)
    int24 constant HALF_RANGE = 10; // +-0.1% around par

    QUSD qusd;
    address treasury = makeAddr("treasury");
    address cco = makeAddr("cco");
    address user = makeAddr("user");
    address pool;
    bool qusdIsToken0;

    function setUp() public {
        string memory url = vm.envOr("BSC_RPC_URL", string(""));
        if (bytes(url).length == 0) {
            vm.skip(true);
            return;
        }
        vm.createSelectFork(url);

        qusd = QUSDProxy.deploy(treasury);
        vm.startPrank(treasury);
        qusd.setComplianceOfficer(cco);
        qusd.setMintAllowance(51_000 * QUSD_UNIT);
        qusd.mint(treasury, 50_000 * QUSD_UNIT);
        qusd.mint(user, 1_000 * QUSD_UNIT);
        vm.stopPrank();
        deal(address(USDT), treasury, 50_000 * USDT_UNIT);
        deal(address(USDT), user, 1_000 * USDT_UNIT);

        // --- create the pool at 1:1 and seed it, as the treasury would -----------------------
        qusdIsToken0 = address(qusd) < address(USDT);
        (address token0, address token1) =
            qusdIsToken0 ? (address(qusd), address(USDT)) : (address(USDT), address(qusd));
        // sqrt(token1/token0) * 2^96, in raw units: 1e5 when QUSD is token0, 1e-5 otherwise
        uint160 sqrtPriceX96 = qusdIsToken0 ? uint160(1e5 * 2 ** 96) : uint160((uint256(1) << 96) / 1e5);
        int24 mid = qusdIsToken0 ? PAR_TICK : -PAR_TICK;

        vm.startPrank(treasury);
        pool = NPM.createAndInitializePoolIfNecessary(token0, token1, FEE, sqrtPriceX96);
        qusd.approve(address(NPM), type(uint256).max);
        USDT.approve(address(NPM), type(uint256).max);
        NPM.mint(
            IPancakeV3PositionManager.MintParams({
                token0: token0,
                token1: token1,
                fee: FEE,
                tickLower: mid - HALF_RANGE,
                tickUpper: mid + HALF_RANGE,
                amount0Desired: qusdIsToken0 ? 50_000 * QUSD_UNIT : 50_000 * USDT_UNIT,
                amount1Desired: qusdIsToken0 ? 50_000 * USDT_UNIT : 50_000 * QUSD_UNIT,
                amount0Min: 0,
                amount1Min: 0,
                recipient: treasury,
                deadline: block.timestamp
            })
        );
        vm.stopPrank();
    }

    function _swap(address from, IERC20 tokenIn, IERC20 tokenOut, uint256 amountIn) internal returns (uint256 out) {
        vm.startPrank(from);
        tokenIn.approve(address(ROUTER), amountIn);
        out = ROUTER.exactInputSingle(
            IPancakeV3Router.ExactInputSingleParams({
                tokenIn: address(tokenIn),
                tokenOut: address(tokenOut),
                fee: FEE,
                recipient: from,
                deadline: block.timestamp,
                amountIn: amountIn,
                amountOutMinimum: 0,
                sqrtPriceLimitX96: 0
            })
        );
        vm.stopPrank();
    }

    function test_poolIsSeededAtPar() public {
        uint256 q = qusd.balanceOf(pool) / QUSD_UNIT;
        uint256 u = USDT.balanceOf(pool) / USDT_UNIT;
        emit log_named_uint("QUSD in pool", q);
        emit log_named_uint("USDT in pool", u);
        assertGt(q, 40_000);
        assertGt(u, 40_000);
    }

    function test_swapBothWays_costsAboutOneBasisPointPlusSlippage() public {
        uint256 usdtOut = _swap(user, IERC20(address(qusd)), USDT, 500 * QUSD_UNIT);
        emit log_named_decimal_uint("500 QUSD -> USDT", usdtOut, 18);
        assertApproxEqRel(usdtOut, 500 * USDT_UNIT, 0.001e18); // within 0.1% of par

        uint256 qusdOut = _swap(user, USDT, IERC20(address(qusd)), 500 * USDT_UNIT);
        emit log_named_decimal_uint("500 USDT -> QUSD", qusdOut, 8);
        assertApproxEqRel(qusdOut, 500 * QUSD_UNIT, 0.001e18);
    }

    function test_blockedUserCannotSwap_andPauseStopsThePool() public {
        vm.prank(cco);
        qusd.blockAccount(user, "CASE-1");
        vm.startPrank(user);
        USDT.approve(address(ROUTER), 10 * USDT_UNIT);
        vm.expectRevert(); // the pool cannot pay QUSD out to a blocked account
        ROUTER.exactInputSingle(
            IPancakeV3Router.ExactInputSingleParams(
                address(USDT), address(qusd), FEE, user, block.timestamp, 10 * USDT_UNIT, 0, 0
            )
        );
        vm.stopPrank();
        vm.prank(cco);
        qusd.unblockAccount(user);

        vm.prank(cco);
        qusd.pause();
        vm.startPrank(user);
        USDT.approve(address(ROUTER), 10 * USDT_UNIT);
        vm.expectRevert();
        ROUTER.exactInputSingle(
            IPancakeV3Router.ExactInputSingleParams(
                address(USDT), address(qusd), FEE, user, block.timestamp, 10 * USDT_UNIT, 0, 0
            )
        );
        vm.stopPrank();
    }
}
