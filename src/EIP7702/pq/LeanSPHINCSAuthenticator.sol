// SPDX-License-Identifier: MIT AND Apache-2.0
pragma solidity 0.8.23;

import { PQPrecompileAuthenticator } from "./PQPrecompileAuthenticator.sol";

/**
 * @title leanSPHINCS Authenticator
 * @notice EXPERIMENTAL. EIP-8130 Keystore authenticator for leanSPHINCS, verified by the devnet precompile 0x13.
 * @dev `data` is the 32-byte public key followed by the 7740-byte signature.
 */
contract LeanSPHINCSAuthenticator is PQPrecompileAuthenticator {
    constructor() PQPrecompileAuthenticator(address(0x13), 32, 7740) { }
}
