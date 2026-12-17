// SPDX-License-Identifier: MIT AND Apache-2.0
pragma solidity 0.8.23;

/**
 * @title PQ Lean Account Init Code
 * @notice EXPERIMENTAL. Init code of PQ Lean DeleGator accounts, deployed through the deterministic CREATE2 deployer with
 * salt 0, which writes the account's first lean-account signer into the account's own storage, emits lean-account's
 * SignerAdded event for it from the account, and deploys an ERC-1167 proxy to the PQLeanDeleGator.
 * @dev TEMPLATE is yul/pq/PQLeanAccountInit.yul compiled with `solc 0.8.33 --strict-assembly --evm-version osaka
 * --optimize --bin`. Wallets derive account addresses from the same template.
 */
library PQLeanAccountInitCode {
    /// @dev The deterministic CREATE2 deployer
    address internal constant DETERMINISTIC_DEPLOYER = 0x4e59b44847b379578588920cA78FbF26c0B4956C;

    /// @dev yul/pq/PQLeanAccountInit.yul, followed by delegator || verifier || key length || key in the init code
    bytes internal constant TEMPLATE =
        hex"6101716060815f395f519060018060a01b03602051169060405190606082820101381415602083101761014c5760017f5c08e982f7811d8b28e0836222868ad6f68ac86c2eb628c4952fc30085a29b0055827f9f52c2353adb3437ca290773d52fb58f00869183c634f2e509f98adc3dc9db2055600182811b015f5160206101515f395f51905f52555f5160206101515f395f51905f525f5260205f2060205f5282602052601f83019260608460051c935f8019860160051b60400152016040395f5b828110610137575050507fd18aba3fddeecdc42561f261442590a5d090a047ee658eefe7ad6f52094db3c190601f19166040015fa269363d3d373d3d3d363d7360b01b5f90815260609190911b6001600160601b031916600a526e5af43d82803e903d91602b57fd5bf360881b601e52602d90f35b8060019160051b6040015181840155016100c2565b5f80fdfe9f52c2353adb3437ca290773d52fb58f00869183c634f2e509f98adc3dc9db21";

    /**
     * @notice Gets the init code of the account of a signer
     * @param _delegator the DeleGator implementation the account proxies to
     * @param _verifier the signer's ERC-7913 verifier
     * @param _key the signer's key, of 32 bytes or more
     * @return The init code
     */
    function initCode(address _delegator, address _verifier, bytes memory _key) internal pure returns (bytes memory) {
        return bytes.concat(TEMPLATE, abi.encode(_delegator, _verifier, _key.length), _key);
    }

    /**
     * @notice Predicts the address of the account of a signer
     * @param _delegator the DeleGator implementation the account proxies to
     * @param _verifier the signer's ERC-7913 verifier
     * @param _key the signer's key, of 32 bytes or more
     * @return The address the deterministic deployer creates the account at, with salt 0
     */
    function predict(address _delegator, address _verifier, bytes memory _key) internal pure returns (address) {
        bytes32 hash_ = keccak256(
            abi.encodePacked(bytes1(0xff), DETERMINISTIC_DEPLOYER, bytes32(0), keccak256(initCode(_delegator, _verifier, _key)))
        );
        return address(uint160(uint256(hash_)));
    }
}
