// SPDX-License-Identifier: MIT AND Apache-2.0
pragma solidity 0.8.23;

/**
 * @title IKeystore
 * @notice EXPERIMENTAL. The subset of the canonical EIP-8130 Keystore used by the PQ EIP7702 DeleGator.
 */
interface IKeystore {
    /**
     * @notice Authenticates that `account` approved `hash`
     * @param account the account
     * @param hash the signed hash
     * @param auth authenticator (20 bytes) || authenticator-specific data
     * @return actorId the authenticated actor
     * @return scope the actor's scope, 0 for an admin
     */
    function authenticateActor(
        address account,
        bytes32 hash,
        bytes calldata auth
    )
        external
        view
        returns (bytes32 actorId, uint16 scope);

    /**
     * @notice Validates a typed-envelope signature over `hash` for `account`
     * @param account the account
     * @param hash the app hash
     * @param auth sigType (1 byte) || authenticator (20 bytes) || authenticator-specific data
     * @return actorId the authenticated actor
     * @return scope the actor's scope, 0 for an admin
     */
    function validateSignature(
        address account,
        bytes32 hash,
        bytes calldata auth
    )
        external
        view
        returns (bytes32 actorId, uint16 scope);
}
