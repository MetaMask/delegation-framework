// SPDX-License-Identifier: MIT
// Ported from lean-account @352f169 (Copyright (c) 2026 Nicolas Consigny) to solc 0.8.23.
pragma solidity 0.8.23;

/// @notice ERC-7913 signature verifier, which OpenZeppelin 5.0.2 lacks.
interface IERC7913SignatureVerifier {
    /// @notice Return the verify selector when the signature is valid for the key and hash.
    function verify(bytes calldata key, bytes32 hash, bytes calldata signature) external view returns (bytes4);
}

/// @notice Optional key registration check for ERC-7913 verifiers.
interface IVerifier is IERC7913SignatureVerifier {
    /// @notice Whether the account may register this encoded key.
    function isKey(bytes calldata key) external view returns (bool);
}
