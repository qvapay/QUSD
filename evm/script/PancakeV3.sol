// SPDX-License-Identifier: ISC
pragma solidity 0.8.28;

// The slice of PancakeSwap v3 that QUSD uses, shared by the pool script and the fork tests.
// Addresses are the BSC mainnet deployments.

interface IPancakeV3Factory {
    function getPool(address tokenA, address tokenB, uint24 fee) external view returns (address pool);
}

interface IPancakeV3Pool {
    function slot0()
        external
        view
        returns (
            uint160 sqrtPriceX96,
            int24 tick,
            uint16 observationIndex,
            uint16 observationCardinality,
            uint16 observationCardinalityNext,
            uint32 feeProtocol,
            bool unlocked
        );
    function liquidity() external view returns (uint128);
}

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

    struct DecreaseLiquidityParams {
        uint256 tokenId;
        uint128 liquidity;
        uint256 amount0Min;
        uint256 amount1Min;
        uint256 deadline;
    }

    struct CollectParams {
        uint256 tokenId;
        address recipient;
        uint128 amount0Max;
        uint128 amount1Max;
    }

    function factory() external view returns (address);
    function ownerOf(uint256 tokenId) external view returns (address);
    function createAndInitializePoolIfNecessary(address token0, address token1, uint24 fee, uint160 sqrtPriceX96)
        external
        payable
        returns (address pool);
    function mint(MintParams calldata params)
        external
        payable
        returns (uint256 tokenId, uint128 liquidity, uint256 amount0, uint256 amount1);
    function decreaseLiquidity(DecreaseLiquidityParams calldata params)
        external
        payable
        returns (uint256 amount0, uint256 amount1);
    function collect(CollectParams calldata params) external payable returns (uint256 amount0, uint256 amount1);
    function multicall(bytes[] calldata data) external payable returns (bytes[] memory results);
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

library PancakeV3 {
    IPancakeV3PositionManager internal constant NPM =
        IPancakeV3PositionManager(0x46A15B0b27311cedF172AB29E4f4766fbE7F4364);
    IPancakeV3Router internal constant ROUTER = IPancakeV3Router(0x1b81D678ffb9C0263b24A97847620C99d213eB14);
    address internal constant USDT = 0x55d398326f99059fF775485246999027B3197955; // 18 decimals on BSC

    uint24 internal constant FEE = 100; // 0.01% tier, tick spacing 1

    /// log_1.0001(1e10): the tick where 1 QUSD (1e8 units) is worth 1 quote token (1e18 units),
    /// when QUSD is token0. It is the negative of this when QUSD is token1.
    int24 internal constant PAR_TICK = 230270;

    /// sqrt(token1 / token0) * 2^96 in raw units at 1 QUSD = 1 quote token.
    function parSqrtPriceX96(bool qusdIsToken0) internal pure returns (uint160) {
        return qusdIsToken0 ? uint160(1e5 << 96) : uint160((uint256(1) << 96) / 1e5);
    }
}
