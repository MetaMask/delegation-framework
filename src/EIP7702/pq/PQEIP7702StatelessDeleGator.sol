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
 * claim authenticator (PQClaimAuthenticator) by submitting an ECDSA-signed `applySignedAccountChanges` batch, typically
 * in the same type-4 transaction that delegates to this contract. Its type-6 frame transactions carry the signature in
 * an EIP-8141 proof frame of a protocol verifier, and a VERIFY frame calling `validateFrame` with the authenticator and
 * the claim key, which DELEGATECALLs the Yul frame validator, as Solidity cannot emit the EIP-8141 opcodes. To also
 * disable its ECDSA authority permanently, the EOA calls `registerAndDisableECDSA` on itself instead, which applies the
 * Keystore batch, which should also revoke the EOA's own ECDSA actor, and executes EIP-7851 SETSELFDELEGATE with this
 * implementation, so the account's delegation becomes the ECDSA-disabled `0xef0101 || this` and the protocol rejects
 * its ECDSA transactions and EIP-7702 authorizations. The same contract backs Keystore-created PQ accounts through an
 * ERC-1167 proxy, which never accept ECDSA.
 */
contract PQEIP7702StatelessDeleGator is EIP7702StatelessDeleGator {
    ////////////////////////////// State //////////////////////////////

    /// @dev The version of the post-quantum extension
    string public constant PQ_VERSION = "0.6.0";

    /// @dev EIP-8130 scope granting operational authority, i.e. to execute and sign as the account
    uint16 internal constant OPERATOR_SCOPE = 0x0001;

    /// @dev Length of the `validateFrame` calldata: selector || authenticator (20 bytes) || key (32 bytes)
    uint256 internal constant VALIDATE_FRAME_DATA_LENGTH = 56;

    /// @dev This implementation, the delegate of accounts that disable ECDSA
    address public immutable DELEGATOR_IMPLEMENTATION;

    /// @dev Yul helper validating frame transactions
    address public immutable FRAME_VALIDATOR;

    /// @dev The EIP-8130 Keystore holding the account's actors
    IKeystore public immutable KEYSTORE;

    /// @dev Yul helper executing EIP-7851 SETSELFDELEGATE
    address public immutable SET_SELF_DELEGATE;

    ////////////////////////////// Events //////////////////////////////

    /// @dev Emitted when the account disables its ECDSA authority
    event ECDSADisabled();

    ////////////////////////////// Errors //////////////////////////////

    /// @dev Error thrown when the frame validator rejects the frame transaction
    error InvalidFrameSignature();

    /// @dev Error thrown when SETSELFDELEGATE fails
    error SetSelfDelegateFailed();

    ////////////////////////////// Constructor //////////////////////////////

    /**
     * @notice Constructor for the PQ EIP7702 Stateless DeleGator
     * @param _delegationManager the address of the trusted DelegationManager contract that will have root access to
     * this contract
     * @param _entryPoint the address of the EntryPoint contract that will have root access to this contract
     * @param _frameValidator the address of the Yul frame validator
     * @param _setSelfDelegate the address of the Yul SETSELFDELEGATE helper
     * @param _keystore the address of the EIP-8130 Keystore
     */
    constructor(
        IDelegationManager _delegationManager,
        IEntryPoint _entryPoint,
        address _frameValidator,
        address _setSelfDelegate,
        IKeystore _keystore
    )
        EIP7702StatelessDeleGator(_delegationManager, _entryPoint)
    {
        DELEGATOR_IMPLEMENTATION = address(this);
        FRAME_VALIDATOR = _frameValidator;
        KEYSTORE = _keystore;
        SET_SELF_DELEGATE = _setSelfDelegate;
    }

    ////////////////////////////// External Methods //////////////////////////////

    /**
     * @notice Validates the frame transaction from its VERIFY frame and approves it
     * @dev Calldata: selector || authenticator (20 bytes) || key (32 bytes). The Keystore must authenticate an
     * operational actor of this account other than its ECDSA key with the authenticator and claim key over the
     * signature hash; frame transactions never accept ECDSA. Reverts unless the validator approves.
     */
    function validateFrame() external {
        address validator_ = FRAME_VALIDATOR;
        IKeystore keystore_ = KEYSTORE;
        bool success_;

        if (msg.data.length != VALIDATE_FRAME_DATA_LENGTH) revert InvalidFrameSignature();

        assembly {
            // keystore || authenticator || key
            let input_ := mload(0x40)
            mstore(input_, keystore_)
            calldatacopy(add(input_, 32), 4, 52)
            // GAS directly precedes DELEGATECALL, as the frame mempool requires.
            success_ := delegatecall(gas(), validator_, input_, 84, 0, 0)
        }

        if (!success_) revert InvalidFrameSignature();
    }

    /**
     * @notice Applies Keystore changes and permanently disables the EOA's ECDSA authority
     * @dev Typically called by the EOA on itself in its EIP-7702 upgrade transaction, with ECDSA-signed
     * `applySignedAccountChanges` calldata that registers its post-quantum actor and revokes its own ECDSA actor.
     * Then executes EIP-7851 SETSELFDELEGATE with this implementation, so the account's code becomes
     * `0xef0101 || DELEGATOR_IMPLEMENTATION` when the transaction (or frame) ends. Fails unless the account holds an
     * EIP-7702 delegation indicator.
     * @param _keystoreCalldata calldata of a Keystore call, skipped if empty
     */
    function registerAndDisableECDSA(bytes calldata _keystoreCalldata) external onlyEntryPointOrSelf {
        if (_keystoreCalldata.length != 0) {
            (bool success_, bytes memory result_) = address(KEYSTORE).call(_keystoreCalldata);
            if (!success_) {
                assembly {
                    revert(add(result_, 32), mload(result_))
                }
            }
        }

        (bool disabled_,) = SET_SELF_DELEGATE.delegatecall(abi.encode(DELEGATOR_IMPLEMENTATION));
        if (!disabled_) revert SetSelfDelegateFailed();

        emit ECDSADisabled();
    }

    /**
     * @notice Checks whether the EOA has disabled its ECDSA authority
     * @return disabled_ True if the account's code is an EIP-7851 ECDSA-disabled delegation indicator 0xef0101. A
     * pending SETSELFDELEGATE is only reflected once its top-level frame ends.
     */
    function isECDSADisabled() public view returns (bool disabled_) {
        disabled_ = _delegationPrefix() == 0xef0101;
    }

    ////////////////////////////// Internal Methods //////////////////////////////

    /**
     * @notice Validates a 65-byte ECDSA signature while ECDSA is enabled, otherwise an EIP-8130 Keystore envelope from
     * an operational actor
     * @dev Envelope: sigType (1 byte) || authenticator (20 bytes) || data. ECDSA signatures are only accepted for an
     * ECDSA-enabled EIP-7702 delegation (0xef0100). Envelopes of the claim authenticators carry only the claim key, so
     * they only validate inside a frame transaction with a proof frame proving the Keystore's signed digest, as
     * HASCLAIM halts elsewhere. Once ECDSA is disabled, the account's own ECDSA actor is rejected even if it was not
     * revoked in the Keystore.
     * @inheritdoc EIP7702StatelessDeleGator
     */
    function _isValidSignature(bytes32 _hash, bytes calldata _signature) internal view override returns (bytes4) {
        bool ecdsaEnabled_ = _delegationPrefix() == 0xef0100;

        if (_signature.length == 65) {
            if (!ecdsaEnabled_) return ERC1271Lib.SIG_VALIDATION_FAILED;
            return super._isValidSignature(_hash, _signature);
        }

        try KEYSTORE.validateSignature(address(this), _hash, _signature) returns (bytes32 actorId_, uint16 scope_) {
            if (scope_ != 0 && scope_ & OPERATOR_SCOPE == 0) return ERC1271Lib.SIG_VALIDATION_FAILED;
            if (actorId_ == bytes32(uint256(uint160(address(this)))) && !ecdsaEnabled_) {
                return ERC1271Lib.SIG_VALIDATION_FAILED;
            }
            return ERC1271Lib.EIP1271_MAGIC_VALUE;
        } catch {
            return ERC1271Lib.SIG_VALIDATION_FAILED;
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
