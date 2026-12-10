// SPDX-License-Identifier: MIT AND Apache-2.0
pragma solidity 0.8.23;

import { IAuthenticator } from "./interfaces/IAuthenticator.sol";

/**
 * @title leanSPHINCS Authenticator
 * @notice EXPERIMENTAL. EIP-8130 Keystore authenticator for leanSPHINCS, verified by the reference EVM verifier of
 * `ethereum/lean-sphincs` (`LeanSphincs.sol`).
 * @dev `data` is the 36-byte public key (P || root, 18 bytes each) followed by the 5646-byte signature. The signed
 * 36-byte message is the hash followed by four zero bytes. The actor id is keccak256 of the public key. Reads no
 * storage, so it may run in EIP-8141 VERIFY frames.
 */
contract LeanSPHINCSAuthenticator is IAuthenticator {
    ////////////////////////////// Constants //////////////////////////////

    /// @dev The public key length in bytes
    uint256 public constant PUBLIC_KEY_LENGTH = 36;

    /// @dev The signature length in bytes
    uint256 public constant SIGNATURE_LENGTH = 5646;

    ////////////////////////////// State //////////////////////////////

    /// @dev The reference leanSPHINCS verifier
    address public immutable VERIFIER;

    ////////////////////////////// Constructor //////////////////////////////

    /**
     * @param _verifier the reference leanSPHINCS verifier
     */
    constructor(address _verifier) {
        VERIFIER = _verifier;
    }

    ////////////////////////////// External Methods //////////////////////////////

    /// @inheritdoc IAuthenticator
    function authenticate(bytes32 _hash, bytes calldata _data) external view returns (bytes32 actorId_) {
        address verifier_ = VERIFIER;
        if (_data.length != PUBLIC_KEY_LENGTH + SIGNATURE_LENGTH) return bytes32(0);

        assembly {
            // Memory: verify(bytes32 P, bytes32 root, bytes32 m0, bytes32 m1, bytes sig)
            let input_ := mload(0x40)
            mstore(input_, shl(224, 0xf2fd7e98))
            // P and root, 18 bytes each, at the start of their zeroed words
            mstore(add(input_, 0x04), 0)
            mstore(add(input_, 0x24), 0)
            calldatacopy(add(input_, 0x04), _data.offset, 18)
            calldatacopy(add(input_, 0x24), add(_data.offset, 18), 18)
            mstore(add(input_, 0x44), _hash)
            mstore(add(input_, 0x64), 0)
            mstore(add(input_, 0x84), 0xa0)
            mstore(add(input_, 0xa4), SIGNATURE_LENGTH)
            calldatacopy(add(input_, 0xc4), add(_data.offset, PUBLIC_KEY_LENGTH), SIGNATURE_LENGTH)

            mstore(0, 0)
            // GAS directly precedes STATICCALL, as the frame mempool requires.
            let success_ := staticcall(gas(), verifier_, input_, add(0xc4, SIGNATURE_LENGTH), 0, 32)
            if and(success_, eq(returndatasize(), 32)) {
                if eq(mload(0), 1) {
                    calldatacopy(input_, _data.offset, PUBLIC_KEY_LENGTH)
                    actorId_ := keccak256(input_, PUBLIC_KEY_LENGTH)
                }
            }
        }
    }
}
