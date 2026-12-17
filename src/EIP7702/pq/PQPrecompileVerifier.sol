// SPDX-License-Identifier: MIT AND Apache-2.0
pragma solidity 0.8.23;

import { IVerifier } from "./lean/interfaces/IVerifier.sol";
import { IFrameVerifier } from "./lean/interfaces/IFrameVerifier.sol";

/**
 * @title PQ Precompile Verifier
 * @notice EXPERIMENTAL. ERC-7913 verifier of a post-quantum signature algorithm, for lean-account signers. The key is
 * the algorithm's 32-byte EIP-8141 claim key: keccak256(pk) for leanSPHINCS and ML-DSA-65, the public key itself for
 * SLH-DSA-SHA2-128s. A signature is the proof of the algorithm's protocol verifier, e.g. pk || signature.
 * @dev `verify` STATICCALLs the PoC devnet's callable precompile of the algorithm with key || hash || signature, which
 * returns the word 1 for a valid signature. `frameClaim` maps the key to the claim-only EIP-8141 protocol verifier and
 * the same claim key, for HASCLAIM. Chains without the precompile reject every signature through `verify`.
 */
contract PQPrecompileVerifier is IVerifier, IFrameVerifier {
    /// @dev The callable precompile verifying key || hash || signature
    address public immutable PRECOMPILE;

    /// @dev The EIP-8141 protocol verifier proving the same claims in PROOF frames
    address public immutable FRAME_VERIFIER;

    /**
     * @param _precompile the callable precompile of the algorithm
     * @param _frameVerifier the EIP-8141 protocol verifier of the algorithm
     */
    constructor(address _precompile, address _frameVerifier) {
        PRECOMPILE = _precompile;
        FRAME_VERIFIER = _frameVerifier;
    }

    /// @inheritdoc IVerifier
    function isKey(bytes calldata _key) public pure returns (bool) {
        return _key.length == 32 && bytes32(_key) != 0;
    }

    /// @inheritdoc IFrameVerifier
    function frameClaim(bytes calldata _key) external view returns (address, bytes32) {
        if (!isKey(_key)) return (address(0), bytes32(0));
        return (FRAME_VERIFIER, bytes32(_key));
    }

    /**
     * @notice Verifies a signature of the hash under the key with the algorithm's callable precompile
     * @return The verify selector if valid, else 0xffffffff
     */
    function verify(bytes calldata _key, bytes32 _hash, bytes calldata _signature) external view returns (bytes4) {
        bool valid_ = isKey(_key);
        (bool success_, bytes memory result_) = PRECOMPILE.staticcall(abi.encodePacked(valid_ ? bytes32(_key) : bytes32(0), _hash, _signature));
        if (!valid_ || !success_ || result_.length != 32 || abi.decode(result_, (uint256)) != 1) return 0xffffffff;
        return this.verify.selector;
    }
}
