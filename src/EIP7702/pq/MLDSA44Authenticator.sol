// SPDX-License-Identifier: MIT AND Apache-2.0
pragma solidity 0.8.23;

import { PQPrecompileAuthenticator } from "./PQPrecompileAuthenticator.sol";

/**
 * @title ML-DSA-44 Authenticator
 * @notice EXPERIMENTAL. EIP-8130 Keystore authenticator for ML-DSA-44 (FIPS 204), verified by the devnet precompile
 * 0x12.
 * @dev `data` is the 1312-byte public key followed by the 2420-byte signature.
 */
contract MLDSA44Authenticator is PQPrecompileAuthenticator {
    constructor() PQPrecompileAuthenticator(address(0x12), 1312, 2420) { }
}
