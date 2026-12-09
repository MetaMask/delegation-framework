// SPDX-License-Identifier: MIT AND Apache-2.0
pragma solidity 0.8.23;

import { IEntryPoint } from "@account-abstraction/interfaces/IEntryPoint.sol";

import { EIP7702StatelessDeleGator } from "../EIP7702StatelessDeleGator.sol";
import { IDelegationManager } from "../../interfaces/IDelegationManager.sol";
import { ERC1271Lib } from "../../libraries/ERC1271Lib.sol";
import { IKeystore } from "./interfaces/IKeystore.sol";

/**
 * @title PQ EIP7702 Stateless DeleGator
 * @notice EXPERIMENTAL. Extends the EIP7702StatelessDeleGator with EIP-8130 Keystore validation of EIP-8141 frame
 * transactions, so an upgraded EOA keeps its address while signing with a post-quantum key.
 * @dev The account's actors live in the canonical EIP-8130 Keystore. The EOA authorizes a post-quantum actor with a
 * pluggable authenticator, e.g. the MLDSA44Authenticator or LeanSPHINCSAuthenticator, by submitting an
 * ECDSA-signed `applySignedAccountChanges` batch, typically in the same type-4 transaction that delegates to this
 * contract. Its type-6 frame transactions then use a VERIFY frame calling `validateFrame`, which DELEGATECALLs the Yul
 * frame validator, as Solidity cannot emit the EIP-8141 opcodes; the validator authenticates the frame signature with
 * the Keystore. ERC-1271 signatures are Keystore envelopes, or ECDSA signatures while ECDSA is enabled. To also disable
 * its ECDSA authority permanently, the EOA instead delegates to the PQECDSAMigrator, which applies the Keystore batch,
 * which should also revoke the EOA's own ECDSA actor, and adopts this contract's code with EIP-8298 SETCODEFROM. The
 * account then holds this code as regular code, so the protocol rejects its ECDSA transactions and EIP-7702
 * authorizations, and ECDSA signatures are rejected here.
 */
contract PQEIP7702StatelessDeleGator is EIP7702StatelessDeleGator {
    ////////////////////////////// State //////////////////////////////

    /// @dev The version of the post-quantum extension
    string public constant PQ_VERSION = "0.5.0";

    /// @dev EIP-8130 scope granting operational authority, i.e. to execute and sign as the account
    uint16 internal constant OPERATOR_SCOPE = 0x0001;

    /// @dev Yul helper validating frame transaction signatures with the Keystore
    address public immutable FRAME_VALIDATOR;

    /// @dev The EIP-8130 Keystore holding the account's actors
    IKeystore public immutable KEYSTORE;

    ////////////////////////////// Errors //////////////////////////////

    /// @dev Error thrown when the frame validator rejects the frame transaction
    error InvalidFrameSignature();

    ////////////////////////////// Constructor //////////////////////////////

    /**
     * @notice Constructor for the PQ EIP7702 Stateless DeleGator
     * @param _delegationManager the address of the trusted DelegationManager contract that will have root access to
     * this contract
     * @param _entryPoint the address of the EntryPoint contract that will have root access to this contract
     * @param _frameValidator the address of the Yul frame validator
     * @param _keystore the address of the EIP-8130 Keystore
     */
    constructor(
        IDelegationManager _delegationManager,
        IEntryPoint _entryPoint,
        address _frameValidator,
        IKeystore _keystore
    )
        EIP7702StatelessDeleGator(_delegationManager, _entryPoint)
    {
        FRAME_VALIDATOR = _frameValidator;
        KEYSTORE = _keystore;
    }

    ////////////////////////////// External Methods //////////////////////////////

    /**
     * @notice Validates the frame transaction from its VERIFY frame and approves it
     * @dev Reverts unless the transaction's signature entry authenticates an operational actor of this account other
     * than its own ECDSA key with the Keystore
     */
    function validateFrame() external {
        address validator_ = FRAME_VALIDATOR;
        IKeystore keystore_ = KEYSTORE;
        bool success_;

        assembly {
            mstore(0, keystore_)
            // GAS directly precedes DELEGATECALL, as the frame mempool requires.
            success_ := delegatecall(gas(), validator_, 0, 32, 0, 0)
        }

        if (!success_) revert InvalidFrameSignature();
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
     * @notice Validates a 65-byte ECDSA signature unless ECDSA is disabled, otherwise an EIP-8130 Keystore envelope
     * from an operational actor
     * @dev Envelope: sigType (1 byte) || authenticator (20 bytes) || data. Once ECDSA is disabled, the account's own
     * ECDSA actor is rejected even if it was not revoked in the Keystore.
     * @inheritdoc EIP7702StatelessDeleGator
     */
    function _isValidSignature(bytes32 _hash, bytes calldata _signature) internal view override returns (bytes4) {
        if (_signature.length == 65) {
            if (isECDSADisabled()) return ERC1271Lib.SIG_VALIDATION_FAILED;
            return super._isValidSignature(_hash, _signature);
        }

        try KEYSTORE.validateSignature(address(this), _hash, _signature) returns (bytes32 actorId_, uint16 scope_) {
            if (scope_ != 0 && scope_ & OPERATOR_SCOPE == 0) return ERC1271Lib.SIG_VALIDATION_FAILED;
            if (actorId_ == bytes32(uint256(uint160(address(this)))) && isECDSADisabled()) {
                return ERC1271Lib.SIG_VALIDATION_FAILED;
            }
            return ERC1271Lib.EIP1271_MAGIC_VALUE;
        } catch {
            return ERC1271Lib.SIG_VALIDATION_FAILED;
        }
    }
}
