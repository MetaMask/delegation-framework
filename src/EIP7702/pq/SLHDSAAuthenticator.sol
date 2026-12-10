// SPDX-License-Identifier: MIT AND Apache-2.0
pragma solidity 0.8.23;

import { PQPrecompileAuthenticator } from "./PQPrecompileAuthenticator.sol";

/**
 * @title SLH-DSA Authenticator
 * @notice EXPERIMENTAL. EIP-8130 Keystore authenticator for SLH-DSA-SHA2-128s (FIPS 205, pure, empty context),
 * verified by the devnet precompile 0x14.
 * @dev `data` is the 32-byte public key followed by the 7856-byte signature.
 */
contract SLHDSAAuthenticator is PQPrecompileAuthenticator {
    constructor() PQPrecompileAuthenticator(address(0x14), 32, 7856) { }
}
