// SPDX-License-Identifier: MIT AND Apache-2.0
pragma solidity 0.8.23;

import { IEntryPoint } from "@account-abstraction/interfaces/IEntryPoint.sol";

import { EIP7702StatelessDeleGator } from "../EIP7702StatelessDeleGator.sol";
import { IDelegationManager } from "../../interfaces/IDelegationManager.sol";
import { ERC1271Lib } from "../../libraries/ERC1271Lib.sol";

/**
 * @title PQ EIP7702 Stateless DeleGator
 * @notice EXPERIMENTAL. Extends the EIP7702StatelessDeleGator with post-quantum validation of EIP-8141 frame
 * transactions, so an upgraded EOA keeps its address while signing with a post-quantum key.
 * @dev The EOA registers its signature algorithm and the keccak256 hash of its public key with `registerPQKey`,
 * typically in the same type-4 transaction that delegates to this contract. Supported algorithms are 1 (ML-DSA-44)
 * and 2 (leanSPHINCS); the account accepts only its registered algorithm, and switches with another `registerPQKey`
 * call, e.g. from a frame transaction signed with its current key. Its type-6 frame transactions then use a VERIFY frame
 * calling `validateFrame`, which DELEGATECALLs the Yul frame validator, as Solidity cannot emit the EIP-8141
 * opcodes. To also disable its ECDSA authority permanently, the EOA instead delegates to the PQECDSAMigrator, which
 * registers the algorithm and key and adopts this contract's code with EIP-8298 SETCODEFROM. The account then holds this code as
 * regular code, so the protocol rejects its ECDSA transactions and EIP-7702 authorizations, and ERC-1271 and
 * ERC-4337 ECDSA signatures are rejected here.
 */
contract PQEIP7702StatelessDeleGator is EIP7702StatelessDeleGator {
    ////////////////////////////// State //////////////////////////////

    /// @dev The version of the post-quantum extension
    string public constant PQ_VERSION = "0.3.0";

    /// @dev keccak256(abi.encode(uint256(keccak256("metamask.storage.PQEIP7702StatelessDeleGator")) - 1)) &
    /// ~bytes32(uint256(0xff))
    bytes32 private constant PQ_STORAGE_LOCATION = 0xe4b83957451a0922762215212fffaee705f04248e9638cd1beaea3ed9e55a300;

    /// @dev Highest supported post-quantum signature algorithm, 1 (ML-DSA-44) and 2 (leanSPHINCS)
    uint8 public constant MAX_PQ_ALGORITHM = 2;

    /// @dev Yul helper validating post-quantum frame transaction signatures
    address public immutable FRAME_VALIDATOR;

    ////////////////////////////// Events //////////////////////////////

    /// @dev Emitted when the post-quantum key is registered, rotated, or switches algorithm
    event PQKeyRegistered(uint8 indexed algorithm, bytes32 indexed keyHash);

    ////////////////////////////// Errors //////////////////////////////

    /// @dev Error thrown when validating a frame transaction without a registered post-quantum key
    error PQKeyNotRegistered();

    /// @dev Error thrown when registering an unsupported post-quantum signature algorithm
    error UnsupportedPQAlgorithm(uint8 algorithm);

    /// @dev Error thrown when the frame validator rejects the frame transaction
    error InvalidFrameSignature();

    ////////////////////////////// Constructor //////////////////////////////

    /**
     * @notice Constructor for the PQ EIP7702 Stateless DeleGator
     * @param _delegationManager the address of the trusted DelegationManager contract that will have root access to
     * this contract
     * @param _entryPoint the address of the EntryPoint contract that will have root access to this contract
     * @param _frameValidator the address of the Yul frame validator
     */
    constructor(
        IDelegationManager _delegationManager,
        IEntryPoint _entryPoint,
        address _frameValidator
    )
        EIP7702StatelessDeleGator(_delegationManager, _entryPoint)
    {
        FRAME_VALIDATOR = _frameValidator;
    }

    ////////////////////////////// External Methods //////////////////////////////

    /**
     * @notice Registers, rotates, or switches the algorithm of the post-quantum key
     * @dev Called by the EOA itself, either in the type-4 upgrade transaction (ECDSA) or in a SENDER frame of a
     * frame transaction (post-quantum)
     * @param _algorithm the signature algorithm, 1 (ML-DSA-44) or 2 (leanSPHINCS)
     * @param _keyHash keccak256 of the public key
     */
    function registerPQKey(uint8 _algorithm, bytes32 _keyHash) external onlyEntryPointOrSelf {
        if (_algorithm == 0 || _algorithm > MAX_PQ_ALGORITHM) revert UnsupportedPQAlgorithm(_algorithm);
        assembly {
            sstore(PQ_STORAGE_LOCATION, _keyHash)
            sstore(add(PQ_STORAGE_LOCATION, 1), _algorithm)
        }
        emit PQKeyRegistered(_algorithm, _keyHash);
    }

    /**
     * @notice Validates the frame transaction from its VERIFY frame and approves it
     * @dev Reverts unless the transaction's signature entry is a valid signature by the registered key, using the
     * registered algorithm
     */
    function validateFrame() external {
        (uint8 algorithm_, bytes32 keyHash_) = pqKey();
        if (keyHash_ == bytes32(0)) revert PQKeyNotRegistered();

        address validator_ = FRAME_VALIDATOR;
        bool success_;

        assembly {
            mstore(0, algorithm_)
            mstore(32, keyHash_)
            // GAS directly precedes DELEGATECALL, as the frame mempool requires.
            success_ := delegatecall(gas(), validator_, 0, 64, 0, 0)
        }

        if (!success_) revert InvalidFrameSignature();
    }

    /**
     * @notice Gets the registered post-quantum key
     * @return algorithm_ the signature algorithm, 1 (ML-DSA-44) or 2 (leanSPHINCS), or zero if none is registered
     * @return keyHash_ keccak256 of the public key, or zero if none is registered
     */
    function pqKey() public view returns (uint8 algorithm_, bytes32 keyHash_) {
        assembly {
            keyHash_ := sload(PQ_STORAGE_LOCATION)
            algorithm_ := sload(add(PQ_STORAGE_LOCATION, 1))
        }
    }

    /**
     * @notice Checks whether the EOA has disabled its ECDSA authority
     * @return disabled_ True unless the account's code is an EIP-7702 delegation indicator 0xef0100, i.e. when it
     * adopted this code with SETCODEFROM
     */
    function isECDSADisabled() public view returns (bool disabled_) {
        disabled_ = true;
        assembly {
            if eq(extcodesize(address()), 23) {
                extcodecopy(address(), 0, 0, 3)
                disabled_ := iszero(eq(shr(232, mload(0)), 0xef0100))
            }
        }
    }

    ////////////////////////////// Internal Methods //////////////////////////////

    /**
     * @notice Rejects ECDSA signatures once the EOA has disabled its ECDSA authority
     * @inheritdoc EIP7702StatelessDeleGator
     */
    function _isValidSignature(bytes32 _hash, bytes calldata _signature) internal view override returns (bytes4) {
        if (isECDSADisabled()) return ERC1271Lib.SIG_VALIDATION_FAILED;
        return super._isValidSignature(_hash, _signature);
    }
}
