// SPDX-License-Identifier: MIT
// Ported from lean-account @352f169 (Copyright (c) 2026 Nicolas Consigny) to solc 0.8.23, without
// TokenCallbackHandler, which EIP7702DeleGatorCore replaces, and with the frame instruction helpers internal.
pragma solidity 0.8.23;

import { IPortableImplementation } from "./interfaces/IPortableImplementation.sol";
import { SIGNER_STORAGE } from "./interfaces/IPortableAccountCore.sol";
import { IVerifier } from "./interfaces/IVerifier.sol";
import { PortableAccountCore } from "./PortableAccountCore.sol";
import { FrameCode } from "./libraries/FrameCode.sol";
import { IFrameVerifier } from "./interfaces/IFrameVerifier.sol";

/// Shared Frames validation, signer rotation, delegated EOA setup and migration.
abstract contract LeanAccountBase is PortableAccountCore, IPortableImplementation {
    address internal constant FRAME_ENTRY_POINT = address(0xaa);
    uint256 internal constant TXPARAM_SIG_HASH = 0x08;
    uint256 internal constant TXPARAM_CURRENT_FRAME_INDEX = 0x0a;
    uint256 internal constant FRAMEPARAM_RESOLVED_TARGET = 0x00;
    uint256 internal constant FRAMEPARAM_STATUS = 0x05;
    uint256 internal constant FRAMEPARAM_ALLOWED_SCOPE = 0x06;

    struct Claim {
        address verifier;
        bytes32 key;
    }

    address public immutable frameHelper;

    error NotFrameEntryPoint();
    error FrameInstructionFailed();
    error MissingClaim(uint256 signer, address frameVerifier, bytes32 key);
    error NothingToApprove();
    error UpdateFailed();

    constructor(address frameHelper_) {
        if (frameHelper_.codehash != keccak256(FrameCode.FRAME_HELPER_RUNTIME)) revert FrameInstructionFailed();
        frameHelper = frameHelper_;
    }

    /// @notice In the same atomic batch as EOA delegation, prove each incoming key in a self-call.
    function initialize(Signer[] calldata initial) external onlySelf {
        _requireUninitialized();
        if (!_isDelegated()) revert NotPortableAccount();
        _setFrameSigners(initial, _sigHash());
    }

    /// @notice Replace the signer list in a self-call. The same transaction must prove claims under every
    ///         current signer and every proposed signer, even when execution has already been approved.
    function setSigners(Signer[] calldata signers_) external onlySelf {
        _setFrameSigners(signers_, _requireCurrentClaims());
    }

    /// @notice Rotate and migrate in one SENDER self-call. All current and proposed signers must
    ///         prove claims for the same transaction. The destination must accept the new list.
    function setSignersAndMigrate(Signer[] calldata next, address target, bytes calldata initData) external onlySelf {
        _setFrameSigners(next, _requireCurrentClaims());
        _migrate(target, initData);
    }

    /// @notice Call the implementation directly at the start of an atomic application batch.
    ///         Skip that batch if the preceding account update failed, even after changing wallets.
    function requireUpdateSuccess() external {
        uint256 previous = _txParam(TXPARAM_CURRENT_FRAME_INDEX) - 1;
        if (
            _frameParam(previous, FRAMEPARAM_RESOLVED_TARGET) != uint160(msg.sender)
                || _frameParam(previous, FRAMEPARAM_STATUS) != 1
        ) revert UpdateFailed();
    }

    function checkSigners(Signer[] calldata current) external view returns (bytes32) {
        if (address(this) != IMPLEMENTATION) revert NotPortableAccount();
        _checkSigners(current);
        return SIGNER_STORAGE;
    }

    function _authorizeMigration() internal virtual override onlySelf {
        // A legacy EOA can still originate a self-call. Require the active policy as well.
        if (_isDelegated()) _requireCurrentClaims();
    }

    /// @notice Approve execution, payment, or both, as requested by the current frame.
    function verifyFrame() external virtual {
        if (msg.sender != FRAME_ENTRY_POINT) revert NotFrameEntryPoint();
        _requireCurrentClaims();
        _approveFrame();
    }

    function _approveFrame() internal {
        uint256 index = _txParam(TXPARAM_CURRENT_FRAME_INDEX);
        uint256 scope = _frameParam(index, FRAMEPARAM_ALLOWED_SCOPE);
        if (scope == 0) revert NothingToApprove();
        _approve(scope);
    }

    /// @notice Resolve a signer's Frames claim through its verifier. A valid claim has a nonzero verifier and key.
    function frameClaim(IVerifier verifier, bytes memory key) public view returns (address frameVerifier, bytes32 frameKey) {
        (bool ok, bytes memory answer) = address(verifier).staticcall(abi.encodeCall(IFrameVerifier.frameClaim, (key)));
        if (ok && answer.length == 64) return abi.decode(answer, (address, bytes32));
    }

    function _setInitialSigners(Signer[] memory list) internal {
        _checkSigners(list);
        _replaceSigners(list);
    }

    /// @dev Resolve each adapter once. The claims checked for uniqueness are the ones we authorize.
    function _checkSigners(Signer[] memory list) internal view returns (Claim[] memory claims) {
        if (list.length == 0) revert NoSigners();
        claims = new Claim[](list.length);
        for (uint256 i; i < list.length; ++i) {
            Signer memory signer = list[i];
            (address verifier, bytes32 key) = _checkKey(signer.verifier, signer.key);
            bytes32 keyHash = keccak256(signer.key);
            for (uint256 j; j < i; ++j) {
                if (address(signer.verifier) == address(list[j].verifier) && keyHash == keccak256(list[j].key)) {
                    revert DuplicateSigner(signer.verifier, signer.key);
                }
                if (verifier == claims[j].verifier && key == claims[j].key) revert DuplicateFrameClaim(verifier, key);
            }
            claims[i] = Claim(verifier, key);
        }
    }

    function _checkKey(
        IVerifier verifier,
        bytes memory key
    )
        internal
        view
        virtual
        returns (address frameVerifier, bytes32 frameKey)
    {
        if (address(verifier).code.length == 0) revert NotAVerifier(verifier);
        (frameVerifier, frameKey) = frameClaim(verifier, key);
        if (frameVerifier == address(0) || frameKey == bytes32(0)) revert InvalidKey(verifier, key);
    }

    function _setFrameSigners(Signer[] memory list, bytes32 sigHash) internal {
        _requireClaims(list, sigHash);
        _replaceSigners(list);
    }

    function _requireCurrentClaims() internal returns (bytes32 sigHash) {
        sigHash = _sigHash();
        _requireClaims(_signers(), sigHash);
    }

    function _requireClaims(Signer[] memory list, bytes32 sigHash) internal {
        Claim[] memory claims = _checkSigners(list);
        for (uint256 i; i < claims.length; ++i) {
            Claim memory claim = claims[i];
            if (!_hasClaim(claim.verifier, claim.key, sigHash)) revert MissingClaim(i, claim.verifier, claim.key);
        }
    }

    function _txParam(uint256 param) internal returns (uint256) {
        return uint256(_instruction(abi.encodePacked(uint8(1), param)));
    }

    function _frameParam(uint256 index, uint256 param) internal returns (uint256) {
        return uint256(_instruction(abi.encodePacked(uint8(2), param, index)));
    }

    function _sigHash() internal returns (bytes32) {
        return bytes32(_txParam(TXPARAM_SIG_HASH));
    }

    function _hasClaim(address verifier, bytes32 key, bytes32 message) internal returns (bool) {
        return _instruction(abi.encodePacked(uint8(3), uint256(uint160(verifier)), key, message)) == bytes32(uint256(1));
    }

    function _approve(uint256 scope) internal virtual {
        _terminalInstruction(abi.encodePacked(uint8(4), scope));
    }

    function _isDelegated() internal view returns (bool) {
        if (address(this).code.length != 23) return false;
        bytes32 hash = address(this).codehash;
        return hash == keccak256(abi.encodePacked(hex"ef0100", IMPLEMENTATION))
            || hash == keccak256(abi.encodePacked(hex"ef0101", IMPLEMENTATION));
    }

    function _migrate(address target, bytes calldata initData) internal virtual override {
        if (!_isDelegated()) return super._migrate(target, initData);
        _prepareMigration(target, initData);
        _setSelfDelegate(target);
    }

    function _setSelfDelegate(address delegate) internal virtual {
        _terminalInstruction(abi.encodePacked(uint8(5), uint256(uint160(delegate))));
    }

    function _instruction(bytes memory input) internal virtual returns (bytes32) {
        (bool ok, bytes memory output) = frameHelper.delegatecall(input);
        if (!ok || output.length != 32) revert FrameInstructionFailed();
        return abi.decode(output, (bytes32));
    }

    /// @dev APPROVE and SETSELFDELEGATE return no data when they end the helper call. The enclosing frame
    ///      must also succeed for the protocol to retain the approval or pending delegation.
    function _terminalInstruction(bytes memory input) internal {
        (bool ok, bytes memory output) = frameHelper.delegatecall(input);
        if (!ok || output.length != 0) revert FrameInstructionFailed();
    }
}
