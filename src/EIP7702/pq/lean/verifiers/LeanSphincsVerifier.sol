// SPDX-License-Identifier: MIT
// Ported from lean-account @352f169 (Copyright (c) 2026 Nicolas Consigny) to solc 0.8.23.
pragma solidity 0.8.23;

import { ILeanSphincs } from "../interfaces/ILeanSphincs.sol";
import { IVerifier } from "../interfaces/IVerifier.sol";
import { IFrameVerifier } from "../interfaces/IFrameVerifier.sol";

/// @title LeanSphincsVerifier
/// @notice leanSphincs. The key is the public key, 36 bytes: the public seed `P` then the root, 18 bytes each.
///         The signature is 5,646 bytes, of the 36-byte message
///
///             hash || 0x00000000
///
/// @dev    It puts the key and the hash in the words that upstream's verifier takes, and asks it: that contract
///         answers false to anything that is not a signature.
contract LeanSphincsVerifier is IVerifier, IFrameVerifier {
    ILeanSphincs public immutable leanSphincs;
    /// @notice The proof frame verifier for the same leanSPHINCS parameters and key encoding.
    address public immutable frameVerifier;

    /// @notice There is no code at the address of the leanSphincs verifier.
    error NoLeanSphincs();
    /// @notice A proof frame verifier address is required.
    error NoFrameVerifier();

    constructor(ILeanSphincs leanSphincs_, address frameVerifier_) {
        if (address(leanSphincs_).code.length == 0) revert NoLeanSphincs();
        // A protocol verifier can have no EVM bytecode.
        if (frameVerifier_ == address(0)) revert NoFrameVerifier();
        leanSphincs = leanSphincs_;
        frameVerifier = frameVerifier_;
    }

    /// @dev A zero root is not a key: it is an argument left unset.
    function isKey(bytes calldata key) public pure returns (bool) {
        return key.length == 36 && bytes18(key[18:]) != 0;
    }

    /// @dev A `bytes18` widens to a word with zeros after it, which is how the verifier takes the two halves of
    ///      the key; the bytes 32 to 35 of the message are the zeros of `m1`.
    function verify(bytes calldata key, bytes32 hash, bytes calldata signature) external view returns (bytes4) {
        // Use a zero key for invalid encodings so estimation still runs the verifier without slicing short keys.
        bool validKey = isKey(key);
        (bytes18 seed, bytes18 root) = validKey ? (bytes18(key[:18]), bytes18(key[18:])) : (bytes18(0), bytes18(0));
        bool verified = leanSphincs.verify(seed, root, hash, 0, signature);
        if (!validKey || !verified) return 0xffffffff;
        return this.verify.selector;
    }

    function frameClaim(bytes calldata key) external view returns (address, bytes32) {
        if (!isKey(key)) return (address(0), bytes32(0));
        return (frameVerifier, keccak256(key));
    }
}
