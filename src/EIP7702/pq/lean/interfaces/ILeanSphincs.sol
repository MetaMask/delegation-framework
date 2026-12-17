// SPDX-License-Identifier: MIT
// Ported from lean-account @352f169 (Copyright (c) 2026 Nicolas Consigny) to solc 0.8.23.
pragma solidity 0.8.23;

/// The verifier of leanSphincs (../../lean-sphincs/LeanSphincs.sol). `P` and `root` are the halves of the 36-byte public key,
/// 18 bytes each at the start of their words; the message is 36 bytes, `m0` then the first 4 bytes of `m1`.
interface ILeanSphincs {
    function verify(bytes32 P, bytes32 root, bytes32 m0, bytes32 m1, bytes calldata sig) external pure returns (bool);
}
