// SPDX-License-Identifier: MIT
// Ported from lean-account @352f169 (Copyright (c) 2026 Nicolas Consigny) to solc 0.8.23: the signer registration
// with proof of possession of LeanAccountWith4337, without its ERC-4337 entry point, ERC-7821 execution and
// pre-registered proofs.
pragma solidity 0.8.23;

import { LeanAccountMessages } from "./LeanAccountMessages.sol";
import { IVerifier } from "./interfaces/IVerifier.sol";
import { SignerValidation } from "./libraries/SignerValidation.sol";

/// @notice Replaces the signer list in a self-call, with each new signer's ERC-7913 signature of lean-account's
///         EIP-712 `SetSigners` message as its proof of possession.
abstract contract LeanAccount4337Signers is LeanAccountMessages {
    bytes32 private constant SIGNER_TYPEHASH = keccak256("Signer(address verifier,bytes key)");
    bytes32 private constant SET_SIGNERS_TYPEHASH =
        keccak256("SetSigners(Signer[] signers)Signer(address verifier,bytes key)");

    error InvalidProof();

    function setSigners4337(Signer[] memory signers_, bytes[] calldata proofs) external onlySelf {
        _setSigners4337(signers_, proofs);
    }

    /// @notice The EIP-712 digest each proposed signer signs to prove possession for this ordered list.
    function setSignersHash(Signer[] memory signers_) public view returns (bytes32) {
        return _typedDataHash(address(this), keccak256(abi.encode(SET_SIGNERS_TYPEHASH, _hashSigners(signers_))));
    }

    function _setSigners4337(Signer[] memory signers_, bytes[] calldata proofs) internal {
        _checkSigners(signers_);
        _requireSignerProofs(signers_, proofs, setSignersHash(signers_));
        _replaceSigners(signers_);
    }

    /// @dev Also requires the verifier to accept the key.
    function _checkKey(IVerifier verifier, bytes memory key)
        internal
        view
        virtual
        override
        returns (address frameVerifier, bytes32 frameKey)
    {
        (frameVerifier, frameKey) = super._checkKey(verifier, key);
        if (!verifier.isKey(key)) revert InvalidKey(verifier, key);
    }

    function _hashSigners(Signer[] memory signers_) private pure returns (bytes32) {
        bytes32[] memory hashes = new bytes32[](signers_.length);
        for (uint256 i; i < hashes.length; ++i) {
            hashes[i] = keccak256(abi.encode(SIGNER_TYPEHASH, signers_[i].verifier, keccak256(signers_[i].key)));
        }
        return keccak256(abi.encodePacked(hashes));
    }

    function _requireSignerProofs(Signer[] memory signers_, bytes[] calldata proofs, bytes32 digest) private view {
        if (proofs.length != signers_.length) revert InvalidProof();
        for (uint256 i; i < signers_.length; ++i) {
            if (!SignerValidation.verify(signers_[i], digest, proofs[i])) revert InvalidProof();
        }
    }
}
