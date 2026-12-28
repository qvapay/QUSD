// SPDX-License-Identifier: ISC
pragma solidity 0.8.28;

import {Script, console} from "forge-std/src/Script.sol";
import {IERC20} from "@openzeppelin-contracts/token/ERC20/IERC20.sol";
import {IERC20Metadata} from "@openzeppelin-contracts/token/ERC20/extensions/IERC20Metadata.sol";
import {QUSD} from "../src/QUSD.sol";
import {PancakeV3, IPancakeV3Factory, IPancakeV3Pool, IPancakeV3PositionManager} from "./PancakeV3.sol";

/// Creates the QUSD/USDT pool on PancakeSwap v3 (0.01% tier) at exactly 1:1 and seeds it with
/// one position around par. The wallet that signs pays both tokens; the position (an NFT that
/// can withdraw the liquidity) goes to POOL_LP_OWNER.
///
///   POOL_LP_OWNER=0x…  POOL_QUSD_AMOUNT=100000000000  POOL_QUOTE_AMOUNT=1000000000000000000000 \
///   forge script script/SeedPancakePool.s.sol --rpc-url <rpc> --account <keystore> --broadcast
///
/// Amounts are in base units: QUSD has 8 decimals, USDT on BSC has 18. On chain id 56 the
/// token is always the live QUSD; elsewhere (a fork with another chain id) set QUSD_TOKEN.
/// Optional: POOL_QUOTE (default: USDT) and POOL_HALF_RANGE (default: 10 ticks, about 0.1%
/// each side of par). Without --broadcast it only simulates.
///
/// Creating the pool and adding the liquidity are one transaction, so nobody can move the
/// price of the empty pool in between. If someone created the pool earlier at another price,
/// the script refuses, and the minimum amounts make the transaction itself revert.
contract SeedPancakePool is Script {
    uint256 constant BSC_MAINNET = 56;
    address constant MAINNET_QUSD = 0x3CeFc72C4d7c07C4158D9BE1c0AE056eF71fF637;

    /// Each token must go in at 99% of what was offered or more, which only holds at par.
    uint256 constant MIN_BPS = 9_900;
    int24 constant MIN_HALF_RANGE = 5;
    int24 constant MAX_HALF_RANGE = 500; // about 5%

    error InvalidSeed(string what);
    error PancakeSwapNotDeployed();
    error PoolNotAtPar(address pool, uint160 sqrtPriceX96);
    error InsufficientBalance(address token, uint256 has, uint256 needs);
    error PositionNotDelivered(uint256 tokenId, address holder);

    struct Seed {
        address qusd;
        address quote;
        address lpOwner;
        uint256 qusdAmount;
        uint256 quoteAmount;
        int24 halfRange;
    }

    struct Result {
        address pool;
        uint256 tokenId;
        uint128 liquidity;
        uint256 qusdUsed;
        uint256 quoteUsed;
    }

    function run() external returns (Result memory) {
        return seed(
            Seed({
                qusd: block.chainid == BSC_MAINNET ? MAINNET_QUSD : vm.envAddress("QUSD_TOKEN"),
                quote: vm.envOr("POOL_QUOTE", PancakeV3.USDT),
                lpOwner: vm.envAddress("POOL_LP_OWNER"),
                qusdAmount: vm.envUint("POOL_QUSD_AMOUNT"),
                quoteAmount: vm.envUint("POOL_QUOTE_AMOUNT"),
                halfRange: int24(vm.envOr("POOL_HALF_RANGE", int256(10)))
            })
        );
    }

    function seed(Seed memory s) public returns (Result memory r) {
        _check(s);
        bool qusdIsToken0 = s.qusd < s.quote;
        uint160 par = PancakeV3.parSqrtPriceX96(qusdIsToken0);

        address existing = IPancakeV3Factory(PancakeV3.NPM.factory()).getPool(s.qusd, s.quote, PancakeV3.FEE);
        if (existing != address(0)) {
            (uint160 price,,,,,,) = IPancakeV3Pool(existing).slot0();
            if (price != 0 && price != par) revert PoolNotAtPar(existing, price);
        }

        vm.startBroadcast();
        (, address seeder,) = vm.readCallers();
        _requireBalance(s.qusd, seeder, s.qusdAmount);
        _requireBalance(s.quote, seeder, s.quoteAmount);

        IERC20(s.qusd).approve(address(PancakeV3.NPM), s.qusdAmount);
        IERC20(s.quote).approve(address(PancakeV3.NPM), s.quoteAmount);
        bytes[] memory results = PancakeV3.NPM.multicall(calls(s, block.timestamp + 1 hours));
        vm.stopBroadcast();

        r.pool = abi.decode(results[0], (address));
        uint256 amount0;
        uint256 amount1;
        (r.tokenId, r.liquidity, amount0, amount1) = abi.decode(results[1], (uint256, uint128, uint256, uint256));
        (r.qusdUsed, r.quoteUsed) = qusdIsToken0 ? (amount0, amount1) : (amount1, amount0);

        // These run in the simulation, before anything is sent: a failure here broadcasts nothing.
        address holder = PancakeV3.NPM.ownerOf(r.tokenId);
        if (holder != s.lpOwner) revert PositionNotDelivered(r.tokenId, holder);
        (uint160 priceNow, int24 tickNow,,,,,) = IPancakeV3Pool(r.pool).slot0();
        if (priceNow != par) revert PoolNotAtPar(r.pool, priceNow);

        console.log("chain id            ", block.chainid);
        console.log("pool                ", r.pool);
        console.log("pool tick           ", tickNow);
        console.log("position (NFT id)   ", r.tokenId);
        console.log("position owner      ", holder);
        console.log("paid by             ", seeder);
        console.log("QUSD in  (8 dec)    ", r.qusdUsed);
        console.log("quote in (18 dec)   ", r.quoteUsed);
        console.log("QUSD left with payer", IERC20(s.qusd).balanceOf(seeder));
    }

    /// The two calls sent to the position manager as one `multicall`: create the pool at par
    /// if it does not exist, then mint the position to the LP owner.
    function calls(Seed memory s, uint256 deadline) public pure returns (bytes[] memory data) {
        bool qusdIsToken0 = s.qusd < s.quote;
        (address token0, address token1) = qusdIsToken0 ? (s.qusd, s.quote) : (s.quote, s.qusd);
        (uint256 amount0, uint256 amount1) =
            qusdIsToken0 ? (s.qusdAmount, s.quoteAmount) : (s.quoteAmount, s.qusdAmount);
        int24 mid = qusdIsToken0 ? PancakeV3.PAR_TICK : -PancakeV3.PAR_TICK;

        data = new bytes[](2);
        data[0] = abi.encodeCall(
            IPancakeV3PositionManager.createAndInitializePoolIfNecessary,
            (token0, token1, PancakeV3.FEE, PancakeV3.parSqrtPriceX96(qusdIsToken0))
        );
        data[1] = abi.encodeCall(
            IPancakeV3PositionManager.mint,
            (IPancakeV3PositionManager.MintParams({
                    token0: token0,
                    token1: token1,
                    fee: PancakeV3.FEE,
                    tickLower: mid - s.halfRange,
                    tickUpper: mid + s.halfRange,
                    amount0Desired: amount0,
                    amount1Desired: amount1,
                    amount0Min: amount0 * MIN_BPS / 10_000,
                    amount1Min: amount1 * MIN_BPS / 10_000,
                    recipient: s.lpOwner,
                    deadline: deadline
                }))
        );
    }

    function _check(Seed memory s) internal view {
        if (s.qusd == address(0) || s.quote == address(0) || s.qusd == s.quote) revert InvalidSeed("tokens");
        if (s.lpOwner == address(0) || s.lpOwner == address(PancakeV3.NPM)) revert InvalidSeed("LP owner");
        if (s.qusdAmount == 0 || s.quoteAmount == 0) revert InvalidSeed("amounts");
        if (s.halfRange < MIN_HALF_RANGE || s.halfRange > MAX_HALF_RANGE) revert InvalidSeed("range");
        if (address(PancakeV3.NPM).code.length == 0) revert PancakeSwapNotDeployed();
        // The par price below is only right for an 8-decimal QUSD against an 18-decimal quote.
        if (IERC20Metadata(s.qusd).decimals() != 8 || IERC20Metadata(s.quote).decimals() != 18) {
            revert InvalidSeed("decimals");
        }
        // A blocked owner could never take the QUSD back out of the position.
        if (QUSD(s.qusd).isBlocked(s.lpOwner)) revert InvalidSeed("LP owner is blocked");
    }

    function _requireBalance(address token, address holder, uint256 needs) internal view {
        uint256 has = IERC20(token).balanceOf(holder);
        if (has < needs) revert InsufficientBalance(token, has, needs);
    }
}
