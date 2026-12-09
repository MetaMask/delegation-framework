// SPDX-License-Identifier: MIT AND Apache-2.0
pragma solidity 0.8.23;

import { IAuthenticator } from "./interfaces/IAuthenticator.sol";

/**
 * @title PQ Precompile Authenticator
 * @notice EXPERIMENTAL. An EIP-8130 Keystore authenticator for a post-quantum signature algorithm verified by a devnet
 * precompile (bogota-devnet-1).
 * @dev `data` is the public key followed by the signature. The precompile is called with pk || hash || sig and returns
 * 1 for a valid signature. The actor id is keccak256 of the public key. Reads no storage, so it may run in EIP-8141
 * VERIFY frames.
 */
abstract contract PQPrecompileAuthenticator is IAuthenticator {
    ////////////////////////////// State //////////////////////////////

    /// @dev The signature verification precompile
    address public immutable PRECOMPILE;

    /// @dev The public key length in bytes
    uint256 public immutable PUBLIC_KEY_LENGTH;

    /// @dev The signature length in bytes
    uint256 public immutable SIGNATURE_LENGTH;

    ////////////////////////////// Constructor //////////////////////////////

    /**
     * @param _precompile the signature verification precompile
     * @param _publicKeyLength the public key length in bytes
     * @param _signatureLength the signature length in bytes
     */
    constructor(address _precompile, uint256 _publicKeyLength, uint256 _signatureLength) {
        PRECOMPILE = _precompile;
        PUBLIC_KEY_LENGTH = _publicKeyLength;
        SIGNATURE_LENGTH = _signatureLength;
    }

    ////////////////////////////// External Methods //////////////////////////////

    /// @inheritdoc IAuthenticator
    function authenticate(bytes32 _hash, bytes calldata _data) external view returns (bytes32 actorId_) {
        address precompile_ = PRECOMPILE;
        uint256 publicKeyLength_ = PUBLIC_KEY_LENGTH;
        uint256 signatureLength_ = SIGNATURE_LENGTH;
        if (_data.length != publicKeyLength_ + signatureLength_) return bytes32(0);

        assembly {
            // Memory: pk || hash || sig
            let input_ := mload(0x40)
            calldatacopy(input_, _data.offset, publicKeyLength_)
            mstore(add(input_, publicKeyLength_), _hash)
            calldatacopy(add(add(input_, publicKeyLength_), 32), add(_data.offset, publicKeyLength_), signatureLength_)

            mstore(0, 0)
            // GAS directly precedes STATICCALL, as the frame mempool requires.
            let success_ := staticcall(gas(), precompile_, input_, add(add(publicKeyLength_, 32), signatureLength_), 0, 32)
            if and(success_, eq(returndatasize(), 32)) {
                if eq(mload(0), 1) { actorId_ := keccak256(input_, publicKeyLength_) }
            }
        }
    }
}
