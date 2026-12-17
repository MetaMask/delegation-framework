// SPDX-License-Identifier: MIT
// Ported from lean-account @352f169 (Copyright (c) 2026 Nicolas Consigny) to solc 0.8.23.
pragma solidity 0.8.23;

import { IPortableAccountCore } from "./IPortableAccountCore.sol";

/// @notice A migration destination checks that it can use the current keys and reports its layout.
interface IPortableImplementation {
    function checkSigners(IPortableAccountCore.Signer[] calldata current) external view returns (bytes32);
}
