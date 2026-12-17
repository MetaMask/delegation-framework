// SPDX-License-Identifier: MIT AND Apache-2.0
pragma solidity 0.8.23;

import { IEntryPoint } from "@account-abstraction/interfaces/IEntryPoint.sol";

import { EIP7702StatelessDeleGator } from "../EIP7702StatelessDeleGator.sol";
import { IDelegationManager } from "../../interfaces/IDelegationManager.sol";
import { ERC1271Lib } from "../../libraries/ERC1271Lib.sol";
import { LeanAccount4337Signers } from "./lean/LeanAccount4337Signers.sol";
import { LeanAccountBase } from "./lean/LeanAccountBase.sol";

/**
 * @title PQ Lean DeleGator
 * @notice EXPERIMENTAL. An EIP7702StatelessDeleGator whose post-quantum keys are lean-account signers: ERC-7913
 * verifier and key pairs in lean-account's ERC-7201 storage, validated by lean-account's EIP-8141 frame logic.
 * @dev Everything but the ECDSA authority is lean-account's:
 * - Registration: `setSigners4337` in a self-call, e.g. the type-4 upgrade transaction, or `initialize` /
 *   `setSigners` in a SENDER frame with each key's claim proven in a PROOF frame.
 * - Disabling ECDSA on frame chains: `migrate` to this implementation, whose EIP-7851 SETSELFDELEGATE rewrites the
 *   delegation indicator to `0xef0101`, or the default code's set-delegate operation for an account without code.
 * - Signatures (ERC-1271): 65-byte ECDSA while ECDSA is enabled, otherwise lean-account's message signatures.
 * The only addition is the ECDSA-disabled flag of chains without frames, which their node reads. The same contract
 * backs PQ accounts deployed with PQLeanAccountInit, an ERC-1167 proxy, which never accept ECDSA.
 */
contract PQLeanDeleGator is EIP7702StatelessDeleGator, LeanAccount4337Signers {
    ////////////////////////////// State //////////////////////////////

    /// @dev The version of the post-quantum extension
    string public constant PQ_VERSION = "0.8.0";

    /// @dev keccak256(abi.encode(uint256(keccak256("metamask.storage.PQLeanDeleGator")) - 1)) &
    /// ~bytes32(uint256(0xff)). Holds the ECDSA-disabled flag of chains without frames.
    bytes32 public constant PQ_STORAGE = 0x4f78e5d2813b6e0134fb50b7b3036b6384c6de0f887df3006583a1f8dad8ba00;

    ////////////////////////////// Events //////////////////////////////

    /// @dev Emitted when the account disables its ECDSA authority on a chain without frames
    event ECDSADisabled();

    ////////////////////////////// Constructor //////////////////////////////

    /**
     * @param _delegationManager the trusted DelegationManager
     * @param _entryPoint the EntryPoint
     * @param _frameHelper lean-account's FrameHelper, executing the EIP-8141 instructions
     */
    constructor(
        IDelegationManager _delegationManager,
        IEntryPoint _entryPoint,
        address _frameHelper
    )
        EIP7702StatelessDeleGator(_delegationManager, _entryPoint)
        LeanAccountBase(_frameHelper)
    { }

    ////////////////////////////// External Methods //////////////////////////////

    /**
     * @notice Disables ECDSA on chains without frames, by setting a flag their node reads
     * @dev Frame chains disable ECDSA with EIP-7851 SETSELFDELEGATE instead, through `migrate`.
     */
    function disableECDSA() external onlySelf {
        if (_signers().length == 0) revert NoSigners();
        bytes32 slot_ = PQ_STORAGE;
        assembly {
            sstore(slot_, 1)
        }
        emit ECDSADisabled();
    }

    /**
     * @notice Checks whether the account's ECDSA authority is disabled
     * @return True unless the account is an EIP-7702 delegation `0xef0100` without the ECDSA-disabled flag
     */
    function isECDSADisabled() public view returns (bool) {
        return _delegationPrefix() != 0xef0100 || _ecdsaDisabledFlag();
    }

    ////////////////////////////// Internal Methods //////////////////////////////

    /// @inheritdoc EIP7702StatelessDeleGator
    function _isValidSignature(bytes32 _hash, bytes calldata _signature) internal view override returns (bytes4) {
        if (_signature.length == 65) {
            if (isECDSADisabled()) return ERC1271Lib.SIG_VALIDATION_FAILED;
            return super._isValidSignature(_hash, _signature);
        }
        return _isValidMessageSignature(_hash, _signature);
    }

    function _ecdsaDisabledFlag() internal view returns (bool disabled_) {
        bytes32 slot_ = PQ_STORAGE;
        assembly {
            disabled_ := sload(slot_)
        }
    }

    /**
     * @notice Gets the prefix of the account's delegation indicator
     * @return prefix_ The first 3 bytes of the account's code if it is a 23-byte delegation indicator, otherwise zero
     */
    function _delegationPrefix() internal view returns (uint24 prefix_) {
        assembly {
            if eq(extcodesize(address()), 23) {
                extcodecopy(address(), 0, 0, 3)
                prefix_ := shr(232, mload(0))
            }
        }
    }
}
