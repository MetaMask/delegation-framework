// SPDX-License-Identifier: MIT
// Ported from lean-account @352f169 (Copyright (c) 2026 Nicolas Consigny) to solc 0.8.23.
pragma solidity 0.8.23;

import { ECDSA } from "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import { IVerifier } from "../interfaces/IVerifier.sol";
import { IFrameVerifier } from "../interfaces/IFrameVerifier.sol";

/// @title EcdsaVerifier
/// @notice The key is a 20-byte Ethereum address. ERC-7913 uses `r || s || v` with v = 27 or 28
///         over the unprefixed hash. The Frames proof verifier uses `v || r || s` with v = 0 or 1.
contract EcdsaVerifier is IVerifier, IFrameVerifier {
    /// @dev The protocol verifier address in the EIP-8141 draft.
    address private constant SECP256K1_FRAME_VERIFIER = address(0x81a1);

    function isKey(bytes calldata key) public pure returns (bool) {
        return key.length == 20 && bytes20(key) != 0;
    }

    function verify(bytes calldata key, bytes32 hash, bytes calldata signature) external pure returns (bytes4) {
        (address recovered, ECDSA.RecoverError err,) = ECDSA.tryRecover(hash, signature);
        if (!isKey(key) || err != ECDSA.RecoverError.NoError || recovered != address(bytes20(key))) return 0xffffffff;
        return this.verify.selector;
    }

    function frameClaim(bytes calldata key) external pure returns (address, bytes32) {
        if (!isKey(key)) return (address(0), bytes32(0));
        return (SECP256K1_FRAME_VERIFIER, bytes32(uint256(uint160(bytes20(key)))));
    }
}
