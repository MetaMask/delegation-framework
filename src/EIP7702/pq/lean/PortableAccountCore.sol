// SPDX-License-Identifier: MIT
// Ported from lean-account @352f169 (Copyright (c) 2026 Nicolas Consigny) to solc 0.8.23, without `receive`, which
// EIP7702DeleGatorCore provides.
pragma solidity 0.8.23;

import { ERC1967Utils } from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Utils.sol";
import { Address } from "@openzeppelin/contracts/utils/Address.sol";
import { IPortableAccountCore, SIGNER_STORAGE } from "./interfaces/IPortableAccountCore.sol";
import { IPortableImplementation } from "./interfaces/IPortableImplementation.sol";

/// @dev Thrown by `onlySelf`. The same selector as EIP7702DeleGatorCore.NotSelf.
error NotSelf();

abstract contract PortableAccountCore is IPortableAccountCore {
    address internal immutable IMPLEMENTATION = address(this);

    modifier onlySelf() {
        if (msg.sender != address(this)) revert NotSelf();
        _;
    }

    function implementation() external view returns (address) {
        return IMPLEMENTATION;
    }

    function signers() external view returns (Signer[] memory) {
        return _signers();
    }

    /// @inheritdoc IPortableAccountCore
    function updateNonce() public view returns (uint256) {
        return _layout().updateNonce;
    }

    function _signers() internal view returns (Signer[] storage) {
        return _layout().signers;
    }

    function _layout() private pure returns (Layout storage layout) {
        assembly ("memory-safe") {
            layout.slot := SIGNER_STORAGE
        }
    }

    function _requireUninitialized() internal view {
        if (address(this) == IMPLEMENTATION || _signers().length != 0) revert AlreadyInitialized();
    }

    function _replaceSigners(Signer[] memory list) internal {
        Layout storage layout = _layout();
        if (layout.signers.length != 0) ++layout.updateNonce;
        for (uint256 i; i < layout.signers.length; ++i) {
            Signer storage signer = layout.signers[i];
            emit SignerRemoved(signer.verifier, signer.key);
        }
        delete layout.signers;
        for (uint256 i; i < list.length; ++i) {
            layout.signers.push(list[i]);
            emit SignerAdded(list[i].verifier, list[i].key);
        }
    }

    function _authorizeMigration() internal virtual;

    /// @inheritdoc IPortableAccountCore
    function migrate(address target, bytes calldata initData) external {
        _authorizeMigration();
        _migrate(target, initData);
    }

    /// @dev The caller must authorize the entire operation under the original signer policy.
    ///      An explicit rotation may have already installed a new list for the destination.
    function _migrate(address target, bytes calldata initData) internal virtual {
        if (ERC1967Utils.getImplementation() != IMPLEMENTATION) revert NotPortableAccount();
        _prepareMigration(target, initData);
        ERC1967Utils.upgradeToAndCall(target, "");
    }

    /// @dev Check and configure the destination while the current implementation is still active.
    function _prepareMigration(address target, bytes calldata initData) internal {
        // Reject delegation designators without loading the entire destination runtime into memory.
        uint256 prefix;
        assembly ("memory-safe") {
            extcodecopy(target, 0, 0, 1)
            prefix := byte(0, mload(0))
        }
        if (target.code.length == 0 || prefix == 0xef) revert InvalidImplementation(target);

        Signer[] memory current = _signers();
        if (current.length == 0) revert NoSigners();
        try IPortableImplementation(target).checkSigners(current) returns (bytes32 slot) {
            if (slot != SIGNER_STORAGE) revert InvalidImplementation(target);
        } catch {
            revert InvalidImplementation(target);
        }

        // Consume the migration before setup can call out. Reject nested updates even if they restore the list.
        uint256 nonce = ++_layout().updateNonce;
        if (initData.length != 0) {
            Address.functionDelegateCall(target, initData);
            if (keccak256(abi.encode(current)) != keccak256(abi.encode(_signers()))) revert SignersChanged();
            if (updateNonce() != nonce) revert UpdateNonceChanged();
        }
        emit Migrated(target);
    }
}
