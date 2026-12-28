// SPDX-License-Identifier: ISC
pragma solidity 0.8.28;

import {Test} from "forge-std/src/Test.sol";
import {SeedPancakePool} from "../script/SeedPancakePool.s.sol";
import {PancakeV3, IPancakeV3PositionManager} from "../script/PancakeV3.sol";

/// What `script/SeedPancakePool.s.sol` sends and what it refuses, without a chain. The run
/// against the real PancakeSwap v3 is in `test/fork/SeedPancakePool.fork.t.sol`.
contract SeedPancakePoolTest is Test {
    address constant LIVE_QUSD = 0x3CeFc72C4d7c07C4158D9BE1c0AE056eF71fF637;
    address lpOwner = makeAddr("lp-cold-wallet");
    SeedPancakePool script = new SeedPancakePool();

    function _seed(address qusd) internal view returns (SeedPancakePool.Seed memory) {
        return SeedPancakePool.Seed({
            qusd: qusd,
            quote: PancakeV3.USDT,
            lpOwner: lpOwner,
            qusdAmount: 1_000e8,
            quoteAmount: 1_000e18,
            halfRange: 10
        });
    }

    function _split(bytes memory data) internal pure returns (bytes4 selector, bytes memory args) {
        selector = bytes4(data);
        args = new bytes(data.length - 4);
        for (uint256 i = 0; i < args.length; i++) {
            args[i] = data[i + 4];
        }
    }

    function test_parPriceIsExactlyOneToOne() public pure {
        // QUSD as token0: (sqrtPrice / 2^96)^2 = 1e18 / 1e8
        assertEq(uint256(PancakeV3.parSqrtPriceX96(true)) ** 2, uint256(1e10) << 192);
        // QUSD as token1: the inverse, rounded down by less than one part in 1e23
        uint256 inverse = uint256(PancakeV3.parSqrtPriceX96(false)) * 1e5;
        assertLe(inverse, uint256(1) << 96);
        assertGt(inverse, (uint256(1) << 96) - 1e5);
    }

    function test_payloadCreatesThePoolAtParAndMintsToTheLpOwner() public view {
        bytes[] memory data = script.calls(_seed(LIVE_QUSD), 1_800_000_000);
        assertEq(data.length, 2);

        (bytes4 selector, bytes memory args) = _split(data[0]);
        assertEq(selector, IPancakeV3PositionManager.createAndInitializePoolIfNecessary.selector);
        (address token0, address token1, uint24 fee, uint160 price) =
            abi.decode(args, (address, address, uint24, uint160));
        assertEq(token0, LIVE_QUSD); // the live token sorts before USDT
        assertEq(token1, PancakeV3.USDT);
        assertEq(fee, 100);
        assertEq(price, uint160(1e5 << 96));

        (selector, args) = _split(data[1]);
        assertEq(selector, IPancakeV3PositionManager.mint.selector);
        IPancakeV3PositionManager.MintParams memory m = abi.decode(args, (IPancakeV3PositionManager.MintParams));
        assertEq(m.token0, LIVE_QUSD);
        assertEq(m.token1, PancakeV3.USDT);
        assertEq(m.fee, 100);
        assertEq(m.tickLower, 230260);
        assertEq(m.tickUpper, 230280);
        assertEq(m.amount0Desired, 1_000e8);
        assertEq(m.amount1Desired, 1_000e18);
        assertEq(m.amount0Min, 990e8); // 99% of each side, which only holds at par
        assertEq(m.amount1Min, 990e18);
        assertEq(m.recipient, lpOwner);
        assertEq(m.deadline, 1_800_000_000);
    }

    function test_payloadFlipsWhenQusdSortsAfterTheQuoteToken() public view {
        address high = address(type(uint160).max);
        bytes[] memory data = script.calls(_seed(high), 1_800_000_000);

        (, bytes memory args) = _split(data[0]);
        (address token0, address token1,, uint160 price) = abi.decode(args, (address, address, uint24, uint160));
        assertEq(token0, PancakeV3.USDT);
        assertEq(token1, high);
        assertEq(price, PancakeV3.parSqrtPriceX96(false));

        (, args) = _split(data[1]);
        IPancakeV3PositionManager.MintParams memory m = abi.decode(args, (IPancakeV3PositionManager.MintParams));
        assertEq(m.tickLower, -230280);
        assertEq(m.tickUpper, -230260);
        assertEq(m.amount0Desired, 1_000e18); // USDT is token0 now
        assertEq(m.amount1Desired, 1_000e8);
        assertEq(m.amount0Min, 990e18);
        assertEq(m.amount1Min, 990e8);
    }

    function test_seedRefusesBadParameters() public {
        SeedPancakePool.Seed memory s = _seed(LIVE_QUSD);
        s.quote = LIVE_QUSD;
        vm.expectRevert(abi.encodeWithSelector(SeedPancakePool.InvalidSeed.selector, "tokens"));
        script.seed(s);

        s = _seed(LIVE_QUSD);
        s.lpOwner = address(0);
        vm.expectRevert(abi.encodeWithSelector(SeedPancakePool.InvalidSeed.selector, "LP owner"));
        script.seed(s);

        s = _seed(LIVE_QUSD);
        s.quoteAmount = 0;
        vm.expectRevert(abi.encodeWithSelector(SeedPancakePool.InvalidSeed.selector, "amounts"));
        script.seed(s);

        s = _seed(LIVE_QUSD);
        s.halfRange = 4; // too narrow for both tokens to go in at 99%
        vm.expectRevert(abi.encodeWithSelector(SeedPancakePool.InvalidSeed.selector, "range"));
        script.seed(s);
        s.halfRange = 501;
        vm.expectRevert(abi.encodeWithSelector(SeedPancakePool.InvalidSeed.selector, "range"));
        script.seed(s);
    }

    function test_seedRefusesWherePancakeSwapIsNotDeployed() public {
        vm.expectRevert(SeedPancakePool.PancakeSwapNotDeployed.selector);
        script.seed(_seed(LIVE_QUSD));
    }
}
