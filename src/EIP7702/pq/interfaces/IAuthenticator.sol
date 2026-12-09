// SPDX-License-Identifier: MIT AND Apache-2.0
pragma solidity 0.8.23;

/**
 * @title IAuthenticator
 * @notice EXPERIMENTAL. An EIP-8130 Keystore authenticator: a stateless signature verifier.
 */
interface IAuthenticator {
    /**
     * @notice Authenticates a signature
     * @param hash the signed hash
     * @param data authenticator-specific signature data, including the public key
     * @return actorId the signer's actor id, or zero if the signature is invalid
     */
    function authenticate(bytes32 hash, bytes calldata data) external view returns (bytes32 actorId);
}
