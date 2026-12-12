// SPDX-License-Identifier: MIT AND Apache-2.0
pragma solidity 0.8.23;

/**
 * @title PQ Account Init Code
 * @notice EXPERIMENTAL. Init code of PQ DeleGator accounts, deployed through the deterministic CREATE2 deployer with
 * salt 0, which writes the account's first EIP-8130 Keystore record into the account's own storage and emits the
 * Keystore's ActorAuthorized event for it from the account.
 * @dev TEMPLATE is yul/pq/PQAccountInit.yul compiled with `solc 0.8.33 --strict-assembly --evm-version osaka
 * --optimize --bin`. Wallets derive account addresses from the same template.
 */
library PQAccountInitCode {
    /// @dev The deterministic CREATE2 deployer
    address internal constant DETERMINISTIC_DEPLOYER = 0x4e59b44847b379578588920cA78FbF26c0B4956C;

    /// @dev yul/pq/PQAccountInit.yul, followed by delegator || authenticator || actorId in the init code
    bytes internal constant TEMPLATE =
        hex"606038605f19015f395f805160208051604080518086528584528186208452308087528287206001600160a01b0385169055600185528287207001000000000000000100000000000000009055848752938052606092831b6001600160601b03191690915292937f7427678b205ea26cd22254b5ebdc924c4bf6f9bb78e436872e49599e979635599190a369363d3d373d3d3d363d7360b01b5f90815260609190911b6001600160601b031916600a526e5af43d82803e903d91602b57fd5bf360881b601e52602d90f3";

    /**
     * @notice Gets the init code of the account of an actor
     * @param _delegator the DeleGator implementation the account proxies to
     * @param _authenticator the actor's authenticator
     * @param _actorId the actor ID
     * @return The init code
     */
    function initCode(address _delegator, address _authenticator, bytes32 _actorId) internal pure returns (bytes memory) {
        return bytes.concat(TEMPLATE, abi.encode(_delegator, _authenticator, _actorId));
    }

    /**
     * @notice Predicts the address of the account of an actor
     * @param _delegator the DeleGator implementation the account proxies to
     * @param _authenticator the actor's authenticator
     * @param _actorId the actor ID
     * @return The address the deterministic deployer creates the account at, with salt 0
     */
    function predict(address _delegator, address _authenticator, bytes32 _actorId) internal pure returns (address) {
        bytes32 hash_ = keccak256(
            abi.encodePacked(
                bytes1(0xff), DETERMINISTIC_DEPLOYER, bytes32(0), keccak256(initCode(_delegator, _authenticator, _actorId))
            )
        );
        return address(uint160(uint256(hash_)));
    }
}
