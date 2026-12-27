// SPDX-License-Identifier: ISC
pragma solidity 0.8.28;

import {ERC1967Proxy} from "@openzeppelin-contracts/proxy/ERC1967/ERC1967Proxy.sol";
import {QUSD} from "../../src/QUSD.sol";

/// Deploys QUSD the way production does: logic contract + ERC-1967 proxy, initialized in
/// the same transaction. The returned address is the proxy, which is the token.
library QUSDProxy {
    function deploy(address initialOwner) internal returns (QUSD) {
        return QUSD(address(new ERC1967Proxy(address(new QUSD()), abi.encodeCall(QUSD.initialize, (initialOwner)))));
    }
}
