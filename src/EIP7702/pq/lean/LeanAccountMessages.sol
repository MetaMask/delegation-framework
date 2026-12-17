// SPDX-License-Identifier: MIT
// Ported from lean-account @b7ddb55 (Copyright (c) 2026 Nicolas Consigny) to solc 0.8.23: the ERC-1271 message
// validation that LeanAccountBase gained after @352f169, on the @352f169 base, whose FrameHelper is reached by
// DELEGATECALL, so claims are checked in a static self-call rather than a view. The account owns `isValidSignature`.
pragma solidity 0.8.23;

import { MessageHashUtils } from "@openzeppelin/contracts/utils/cryptography/MessageHashUtils.sol";

import { LeanAccountBase } from "./LeanAccountBase.sol";
import { SignerValidation } from "./libraries/SignerValidation.sol";

/// @notice Shared message validation: inline ERC-7913 proofs, or exactly 0x01 for native claims over the same digest.
abstract contract LeanAccountMessages is LeanAccountBase {
    bytes32 private constant DOMAIN_TYPEHASH =
        keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)");
    bytes32 private constant MESSAGE_TYPEHASH = keccak256("AccountMessage(bytes32 hash)");

    bytes4 private constant MAGIC_VALUE = 0x1626ba7e;
    bytes4 private constant INVALID = 0xffffffff;

    /// @notice Digest every signer signs for an ERC-1271 application hash at this account.
    /// @dev The digest binds the account and chain. Validation always uses the current signers.
    function messageHash(bytes32 hash) public view returns (bytes32) {
        return _typedDataHash(address(this), keccak256(abi.encode(MESSAGE_TYPEHASH, hash)));
    }

    /// @dev The static self-call lets ERC-1271 catch unsupported adapters, duplicate claims and missing proofs.
    ///      Not a view, as Solidity forbids DELEGATECALL in views.
    function validateMessageClaims(bytes32 hash) external onlySelf returns (bytes4) {
        _requireClaims(_signers(), messageHash(hash));
        return MAGIC_VALUE;
    }

    /// @notice Verify inline ERC-7913 proofs, or exactly 0x01 for native claims over the same digest.
    function _isValidMessageSignature(bytes32 hash, bytes calldata signature) internal view returns (bytes4) {
        if (signature.length == 1 && signature[0] == 0x01) {
            (bool ok, bytes memory result) =
                address(this).staticcall(abi.encodeCall(this.validateMessageClaims, (hash)));
            return ok && result.length == 32 && abi.decode(result, (bytes4)) == MAGIC_VALUE ? MAGIC_VALUE : INVALID;
        }
        return SignerValidation.validate(_signers(), signature, messageHash(hash)) == 0 ? MAGIC_VALUE : INVALID;
    }

    function _typedDataHash(address account, bytes32 message) internal view returns (bytes32) {
        bytes32 domain =
            keccak256(abi.encode(DOMAIN_TYPEHASH, keccak256("LeanAccount"), keccak256("1"), block.chainid, account));
        return MessageHashUtils.toTypedDataHash(domain, message);
    }
}
