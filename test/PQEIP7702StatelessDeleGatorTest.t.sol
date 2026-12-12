// SPDX-License-Identifier: MIT AND Apache-2.0
pragma solidity 0.8.23;

import { IAuthenticator } from "../src/EIP7702/pq/interfaces/IAuthenticator.sol";
import { IKeystore } from "../src/EIP7702/pq/interfaces/IKeystore.sol";
import { PQAccountInitCode } from "../src/EIP7702/pq/PQAccountInitCode.sol";
import { PQEIP7702StatelessDeleGator } from "../src/EIP7702/pq/PQEIP7702StatelessDeleGator.sol";
import { EIP7702DeleGatorCore } from "../src/EIP7702/EIP7702DeleGatorCore.sol";
import { Vm } from "forge-std/Vm.sol";
import { BaseTest } from "./utils/BaseTest.t.sol";
import { Implementation, SignatureType } from "./utils/Types.t.sol";

/// @dev The parts of the canonical EIP-8130 Keystore ABI the tests use, with enums as uint8
interface ITestKeystore {
    struct AccountChange {
        uint8 changeType;
        bytes payload;
    }

    struct ActorConfig {
        address authenticator;
        uint48 expiry;
        uint16 scope;
    }

    struct ChangeSequences {
        uint64 multichain;
        uint32 localEpoch;
        uint32 localSequence;
    }

    struct InitialActor {
        bytes32 actorId;
        address authenticator;
        uint16 scope;
        bytes policyData;
    }

    struct SignedAccountChanges {
        uint8 channel;
        uint64 sequence;
        AccountChange[] changes;
        bytes signature;
    }

    event ActorAuthorized(address indexed account, bytes32 indexed actorId, bytes actorData);

    function ACCOUNT_CHANGE_TYPEHASH() external view returns (bytes32);

    function SIGNED_ACCOUNT_CHANGES_TYPEHASH() external view returns (bytes32);

    function applySignedAccountChanges(address account, SignedAccountChanges calldata batch) external;

    function createAccount(
        bytes32 userSalt,
        bytes calldata bytecode,
        InitialActor[] calldata initialActors
    )
        external
        returns (address account);

    function getActorConfig(address account, bytes32 actorId) external view returns (ActorConfig memory);

    function getChangeSequences(address account) external view returns (ChangeSequences memory);
}

/// @dev Foundry cheatcode missing from the vendored forge-std
interface IVmEvmVersion {
    function setEvmVersion(string calldata evm) external;
}

/// @dev Authenticates any data as the actor it is constructed with
contract MockAuthenticator is IAuthenticator {
    bytes32 public immutable ACTOR_ID;

    constructor(bytes32 _actorId) {
        ACTOR_ID = _actorId;
    }

    function authenticate(bytes32, bytes calldata) external view returns (bytes32) {
        return ACTOR_ID;
    }
}

/**
 * @dev Solidity stand-in for yul/pq/PQFrameValidator.yul without the EIP-8141 opcodes: DELEGATECALLs the Keystore's
 * authenticateActor for the account over a fixed hash and rejects the account's own actor.
 */
contract MockFrameValidator {
    bytes32 internal constant HASH = keccak256("message");

    fallback() external {
        address keystore_ = address(uint160(uint256(bytes32(msg.data[:32]))));
        (bool success_, bytes memory result_) =
            keystore_.delegatecall(abi.encodeCall(IKeystore.authenticateActor, (address(this), HASH, msg.data[32:84])));
        require(success_ && result_.length == 64, "NotAuthenticated");
        (bytes32 actorId_,) = abi.decode(result_, (bytes32, uint16));
        require(actorId_ != bytes32(uint256(uint160(address(this)))), "SelfActor");
    }
}

/**
 * @title PQ EIP7702 Stateless DeleGator Test
 * @dev Uses the canonical EIP-8130 Keystore from vendor/eip-8130 (osaka EVM). The Yul helpers (PQFrameValidator,
 * PQSetSelfDelegate, PQClaimAuthenticator) need the EIP-8141 and EIP-7851 opcodes, which the test EVM lacks, so they
 * are tested on a devnet and mocked here. The test EVM also refuses to etch an EIP-7851 0xef0101 delegation, so the
 * ECDSA-disabled state is only tested on a devnet.
 */
contract PQEIP7702StatelessDeleGatorTest is BaseTest {
    ////////////////////// Configure BaseTest //////////////////////

    constructor() {
        IMPLEMENTATION = Implementation.EIP7702Stateless;
        SIGNATURE_TYPE = SignatureType.EOA;
    }

    ////////////////////////////// State //////////////////////////////

    bytes32 internal constant ACTOR_ID = keccak256("pq public key");

    /// @dev Deterministic CREATE2 deployer runtime
    bytes internal constant DETERMINISTIC_DEPLOYER_CODE =
        hex"7fffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffe03601600081602082378035828234f58015156039578182fd5b8082525050506014600cf3";

    /// @dev Golden vector: authenticator, the devnet LeanSPHINCSAuthenticator
    address internal constant GOLDEN_AUTHENTICATOR = 0x5F18CFd4F8B334e606a4D537D91aA2631Aa7eC0f;

    /// @dev Golden vector: delegator, the devnet PQEIP7702StatelessDeleGator
    address internal constant GOLDEN_DELEGATOR = 0xfC06B0682304F296Ae04C1c255C3a734d55c1a45;

    bytes32 internal constant HASH = keccak256("message");

    address internal constant K1_AUTHENTICATOR = address(1);

    bytes32 internal constant KEY = keccak256("claim key");

    address internal constant KEYSTORE = 0x813012Bd8D971928475235BBac6F0488c4A100AC;

    /// @dev Stores its 32-byte calldata in slot 0 of the calling account and stops, standing in for SETSELFDELEGATE
    bytes internal constant MOCK_SET_SELF_DELEGATE = hex"60003560005500";

    /// @dev Reverts
    bytes internal constant REVERTER = hex"60006000fd";

    address internal frameValidator = makeAddr("PQFrameValidator");

    address internal setSelfDelegate = makeAddr("PQSetSelfDelegate");

    ITestKeystore public keystore = ITestKeystore(KEYSTORE);

    MockAuthenticator public authenticator;

    PQEIP7702StatelessDeleGator public pqDeleGatorImpl;

    PQEIP7702StatelessDeleGator public aliceDeleGator;

    ////////////////////// Set up //////////////////////

    function setUp() public override {
        super.setUp();

        IVmEvmVersion(address(vm)).setEvmVersion("osaka");
        vm.etch(PQAccountInitCode.DETERMINISTIC_DEPLOYER, DETERMINISTIC_DEPLOYER_CODE);
        _deploy(_vendorKeystore());
        assertEq(keccak256(KEYSTORE.code), 0x9437c029a953305cb75e1f0e3fbe9fb92a4115c4b6771406e8fc9bd309113b67);

        authenticator = new MockAuthenticator(ACTOR_ID);
        pqDeleGatorImpl =
            new PQEIP7702StatelessDeleGator(delegationManager, entryPoint, frameValidator, setSelfDelegate, IKeystore(KEYSTORE));
        vm.etch(users.alice.addr, bytes.concat(hex"ef0100", abi.encodePacked(pqDeleGatorImpl)));
        aliceDeleGator = PQEIP7702StatelessDeleGator(payable(users.alice.addr));
        vm.etch(setSelfDelegate, MOCK_SET_SELF_DELEGATE);
    }

    ////////////////////// Account init code //////////////////////

    function test_initCode_goldenVector() public {
        bytes32 actorId_ = keccak256(_goldenPublicKey());
        bytes memory initCode_ = PQAccountInitCode.initCode(GOLDEN_DELEGATOR, GOLDEN_AUTHENTICATOR, actorId_);

        assertEq(actorId_, 0xcebc8882fecbec7fb80d2cf4b312bec018884c2d66667c67a90508214bd8bafc);
        assertEq(keccak256(initCode_), 0xb3eefb95479222caa3991a740bb321a1f3a858bdbc243deba8035ae54f592db1);
        assertEq(
            PQAccountInitCode.predict(GOLDEN_DELEGATOR, GOLDEN_AUTHENTICATOR, actorId_), 0xc7343fCe833a77BADa1A56C9A9F90374464E681B
        );
        assertEq(_deploy(bytes.concat(bytes32(0), initCode_)), 0xc7343fCe833a77BADa1A56C9A9F90374464E681B);
    }

    function test_initCode_deploysAtPredictedAddress() public {
        address account_ = _deployAccount(ACTOR_ID);

        assertEq(account_, PQAccountInitCode.predict(address(pqDeleGatorImpl), address(authenticator), ACTOR_ID));
        assertEq(account_.code, _erc1167(address(pqDeleGatorImpl)));
    }

    function test_initCode_emitsKeystoreActorAuthorized() public {
        ITestKeystore.InitialActor[] memory actors_ = new ITestKeystore.InitialActor[](1);
        actors_[0] = ITestKeystore.InitialActor(ACTOR_ID, address(authenticator), 0, "");
        vm.recordLogs();
        address reference_ = keystore.createAccount(bytes32(0), _erc1167(address(pqDeleGatorImpl)), actors_);
        Vm.Log[] memory logs_ = vm.getRecordedLogs();

        Vm.Log memory referenceLog_;
        for (uint256 i_; i_ < logs_.length; ++i_) {
            if (logs_[i_].topics[0] == ITestKeystore.ActorAuthorized.selector) referenceLog_ = logs_[i_];
        }
        assertEq(referenceLog_.emitter, KEYSTORE);
        assertEq(referenceLog_.topics.length, 3);
        assertEq(referenceLog_.topics[0], bytes32(0x7427678b205ea26cd22254b5ebdc924c4bf6f9bb78e436872e49599e97963559));
        assertEq(referenceLog_.topics[1], bytes32(uint256(uint160(reference_))));
        assertEq(referenceLog_.topics[2], ACTOR_ID);
        bytes memory actorData_ = abi.decode(referenceLog_.data, (bytes));
        assertEq(actorData_, abi.encodePacked(address(authenticator), uint48(0), uint16(0), bytes4(0)));

        address account_ = PQAccountInitCode.predict(address(pqDeleGatorImpl), address(authenticator), ACTOR_ID);
        vm.recordLogs();
        vm.expectEmit(true, true, true, true, account_);
        emit ITestKeystore.ActorAuthorized(account_, ACTOR_ID, actorData_);
        _deployAccount(ACTOR_ID);

        // The recorded logs also hold the expected event emitted by this test, so only the account's are checked
        logs_ = vm.getRecordedLogs();
        Vm.Log memory log_ = logs_[logs_.length - 1];
        assertEq(log_.emitter, account_);
        assertEq(log_.topics.length, 3);
        assertEq(log_.topics[0], referenceLog_.topics[0]);
        assertEq(log_.topics[1], bytes32(uint256(uint160(account_))));
        assertEq(log_.topics[2], referenceLog_.topics[2]);
        assertEq(log_.data, referenceLog_.data);
        for (uint256 i_; i_ < logs_.length - 1; ++i_) {
            assertTrue(logs_[i_].emitter != account_);
        }
    }

    function test_initCode_matchesKeystoreCreateAccount() public {
        ITestKeystore.InitialActor[] memory actors_ = new ITestKeystore.InitialActor[](1);
        actors_[0] = ITestKeystore.InitialActor(ACTOR_ID, address(authenticator), 0, "");
        address reference_ = keystore.createAccount(bytes32(0), _erc1167(address(pqDeleGatorImpl)), actors_);
        address account_ = _deployAccount(ACTOR_ID);

        // Same code
        assertEq(account_.code, reference_.code);

        // Same raw words: the config record (config, policy manager, policy commitment) and the account state
        bytes32 referenceConfigSlot_ = _configSlot(reference_, ACTOR_ID);
        bytes32 configSlot_ = _configSlot(account_, ACTOR_ID);
        for (uint256 i_; i_ < 3; ++i_) {
            assertEq(
                vm.load(account_, bytes32(uint256(configSlot_) + i_)),
                vm.load(KEYSTORE, bytes32(uint256(referenceConfigSlot_) + i_))
            );
        }
        assertEq(vm.load(account_, _stateSlot(account_)), vm.load(KEYSTORE, _stateSlot(reference_)));
        assertEq(vm.load(KEYSTORE, _stateSlot(reference_)), bytes32((uint256(1) << 64) | (uint256(1) << 128)));

        // Same decoded values as the Keystore's getters
        PQEIP7702StatelessDeleGator deleGator_ = PQEIP7702StatelessDeleGator(payable(account_));
        ITestKeystore.ActorConfig memory config_ = keystore.getActorConfig(reference_, ACTOR_ID);
        uint256 configWord_ = uint256(deleGator_.getKeystoreActorConfig(ACTOR_ID));
        assertEq(config_.authenticator, address(authenticator));
        assertEq(address(uint160(configWord_)), config_.authenticator);
        assertEq(uint48(configWord_ >> 160), config_.expiry);
        assertEq(uint16(configWord_ >> 208), config_.scope);

        ITestKeystore.ChangeSequences memory sequences_ = keystore.getChangeSequences(reference_);
        uint256 stateWord_ = uint256(deleGator_.getKeystoreAccountState());
        assertEq(uint64(stateWord_), sequences_.multichain);
        assertEq(uint32(stateWord_ >> 64), sequences_.localSequence);
        assertEq(uint32(stateWord_ >> 96), sequences_.localEpoch);
        assertEq(uint8(stateWord_ >> 128), 1);

        // The account authenticates the actor from its own storage, unlike the Keystore-created account
        assertEq(deleGator_.isValidSignature(HASH, _envelope()), bytes4(0x1626ba7e));
        assertEq(PQEIP7702StatelessDeleGator(payable(reference_)).isValidSignature(HASH, _envelope()), bytes4(0xffffffff));
    }

    ////////////////////// Frame validation //////////////////////

    function test_validateFrame_passesKeystoreAuthenticatorAndKey() public {
        vm.etch(frameValidator, hex"00");

        vm.expectCall(frameValidator, abi.encodePacked(bytes32(uint256(uint160(KEYSTORE))), authenticator, KEY));
        _validateFrame(
            address(aliceDeleGator), abi.encodePacked(PQEIP7702StatelessDeleGator.validateFrame.selector, authenticator, KEY)
        );
    }

    function test_validateFrame_delegatecallsKeystoreForOwnStorage() public {
        vm.etch(frameValidator, address(new MockFrameValidator()).code);
        address account_ = _deployAccount(ACTOR_ID);

        _validateFrame(account_, abi.encodePacked(PQEIP7702StatelessDeleGator.validateFrame.selector, authenticator, KEY));
    }

    function test_validateFrame_revertsForWrongActor() public {
        vm.etch(frameValidator, address(new MockFrameValidator()).code);
        address account_ = _deployAccount(ACTOR_ID);
        MockAuthenticator other_ = new MockAuthenticator(keccak256("other key"));

        vm.expectRevert(PQEIP7702StatelessDeleGator.InvalidFrameSignature.selector);
        _validateFrame(account_, abi.encodePacked(PQEIP7702StatelessDeleGator.validateFrame.selector, other_, KEY));
    }

    function test_validateFrame_selector() public {
        assertEq(PQEIP7702StatelessDeleGator.validateFrame.selector, bytes4(0x634b01e8));
    }

    function test_validateFrame_revertsForWrongDataLength() public {
        vm.etch(frameValidator, hex"00");

        vm.expectRevert(PQEIP7702StatelessDeleGator.InvalidFrameSignature.selector);
        aliceDeleGator.validateFrame();

        vm.expectRevert(PQEIP7702StatelessDeleGator.InvalidFrameSignature.selector);
        _validateFrame(
            address(aliceDeleGator),
            abi.encodePacked(PQEIP7702StatelessDeleGator.validateFrame.selector, authenticator, KEY, uint8(0))
        );
    }

    function test_validateFrame_revertsIfValidatorFails() public {
        vm.etch(frameValidator, REVERTER);

        vm.expectRevert(PQEIP7702StatelessDeleGator.InvalidFrameSignature.selector);
        _validateFrame(
            address(aliceDeleGator), abi.encodePacked(PQEIP7702StatelessDeleGator.validateFrame.selector, authenticator, KEY)
        );
    }

    ////////////////////// Keystore changes //////////////////////

    function test_selectors() public {
        assertEq(PQEIP7702StatelessDeleGator.registerAndDisableECDSA.selector, bytes4(0x38e73522));
        assertEq(PQEIP7702StatelessDeleGator.applyKeystoreChanges.selector, bytes4(0xa9309d3b));
        assertEq(PQEIP7702StatelessDeleGator.validateKeystoreSignature.selector, bytes4(0xe05065e9));
        assertEq(PQEIP7702StatelessDeleGator.getKeystoreActorConfig.selector, bytes4(0xfc09748f));
        assertEq(PQEIP7702StatelessDeleGator.getKeystoreAccountState.selector, bytes4(0x226b5fd4));
        assertEq(ITestKeystore.applySignedAccountChanges.selector, bytes4(0x20c4a62c));
    }

    function test_applyKeystoreChanges_writesAccountStorage() public {
        bytes memory call_ = _signedAuthorize(users.alice.addr);

        vm.prank(users.alice.addr);
        aliceDeleGator.applyKeystoreChanges(call_);

        _assertRegistered(users.alice.addr);
        assertEq(vm.load(users.alice.addr, 0), bytes32(0));
    }

    function test_applyKeystoreChanges_revertsForWrongSelector() public {
        bytes memory call_ = _signedAuthorize(users.alice.addr);
        call_[0] = 0x00;

        vm.prank(users.alice.addr);
        vm.expectRevert(PQEIP7702StatelessDeleGator.InvalidKeystoreCall.selector);
        aliceDeleGator.applyKeystoreChanges(call_);
    }

    function test_applyKeystoreChanges_revertsForOtherAccount() public {
        bytes memory call_ = _signedAuthorize(users.bob.addr);

        vm.prank(users.alice.addr);
        vm.expectRevert(PQEIP7702StatelessDeleGator.InvalidKeystoreCall.selector);
        aliceDeleGator.applyKeystoreChanges(call_);
    }

    function test_applyKeystoreChanges_revertsForShortCall() public {
        vm.prank(users.alice.addr);
        vm.expectRevert(PQEIP7702StatelessDeleGator.InvalidKeystoreCall.selector);
        aliceDeleGator.applyKeystoreChanges(abi.encodePacked(ITestKeystore.applySignedAccountChanges.selector));
    }

    function test_applyKeystoreChanges_onlyEntryPointOrSelf() public {
        bytes memory call_ = _signedAuthorize(users.alice.addr);

        vm.prank(users.bob.addr);
        vm.expectRevert(EIP7702DeleGatorCore.NotEntryPointOrSelf.selector);
        aliceDeleGator.applyKeystoreChanges(call_);
    }

    ////////////////////// ECDSA disabling //////////////////////

    function test_registerAndDisableECDSA_appliesChangesAndSetsSelfDelegate() public {
        bytes memory call_ = _signedAuthorize(users.alice.addr);

        vm.expectEmit(users.alice.addr);
        emit PQEIP7702StatelessDeleGator.ECDSADisabled();
        vm.prank(users.alice.addr);
        aliceDeleGator.registerAndDisableECDSA(call_);

        _assertRegistered(users.alice.addr);
        assertEq(vm.load(users.alice.addr, 0), bytes32(uint256(uint160(address(pqDeleGatorImpl)))));
        assertEq(aliceDeleGator.DELEGATOR_IMPLEMENTATION(), address(pqDeleGatorImpl));
    }

    function test_registerAndDisableECDSA_skipsEmptyKeystoreCall() public {
        vm.prank(users.alice.addr);
        aliceDeleGator.registerAndDisableECDSA("");

        assertEq(vm.load(users.alice.addr, 0), bytes32(uint256(uint160(address(pqDeleGatorImpl)))));
    }

    function test_registerAndDisableECDSA_bubblesKeystoreRevert() public {
        ITestKeystore.SignedAccountChanges memory batch_;

        vm.prank(users.alice.addr);
        vm.expectRevert(bytes4(keccak256("EmptyChangeSet()")));
        aliceDeleGator.registerAndDisableECDSA(abi.encodeCall(ITestKeystore.applySignedAccountChanges, (users.alice.addr, batch_)));
    }

    function test_registerAndDisableECDSA_revertsForWrongSelector() public {
        vm.prank(users.alice.addr);
        vm.expectRevert(PQEIP7702StatelessDeleGator.InvalidKeystoreCall.selector);
        aliceDeleGator.registerAndDisableECDSA(abi.encodeWithSelector(bytes4(0x28ecd68b), users.alice.addr));
    }

    function test_registerAndDisableECDSA_revertsForOtherAccount() public {
        bytes memory call_ = _signedAuthorize(users.bob.addr);

        vm.prank(users.alice.addr);
        vm.expectRevert(PQEIP7702StatelessDeleGator.InvalidKeystoreCall.selector);
        aliceDeleGator.registerAndDisableECDSA(call_);
    }

    function test_registerAndDisableECDSA_revertsIfSetSelfDelegateFails() public {
        vm.etch(setSelfDelegate, REVERTER);

        vm.prank(users.alice.addr);
        vm.expectRevert(PQEIP7702StatelessDeleGator.SetSelfDelegateFailed.selector);
        aliceDeleGator.registerAndDisableECDSA("");
    }

    function test_registerAndDisableECDSA_onlyEntryPointOrSelf() public {
        vm.prank(users.bob.addr);
        vm.expectRevert(EIP7702DeleGatorCore.NotEntryPointOrSelf.selector);
        aliceDeleGator.registerAndDisableECDSA("");
    }

    ////////////////////// ERC-1271 //////////////////////

    function test_isValidSignature_acceptsAdminKeystoreActor() public {
        _authorize(users.alice.addr, ACTOR_ID, address(authenticator), 0);

        assertEq(aliceDeleGator.isValidSignature(HASH, _envelope()), bytes4(0x1626ba7e));
    }

    function test_isValidSignature_acceptsOperatorKeystoreActor() public {
        _authorize(users.alice.addr, ACTOR_ID, address(authenticator), 0x0003);

        assertEq(aliceDeleGator.isValidSignature(HASH, _envelope()), bytes4(0x1626ba7e));
    }

    function test_isValidSignature_rejectsNonOperatorKeystoreActor() public {
        _authorize(users.alice.addr, ACTOR_ID, address(authenticator), 0x0008);

        assertEq(aliceDeleGator.isValidSignature(HASH, _envelope()), bytes4(0xffffffff));
    }

    function test_isValidSignature_rejectsUnknownKeystoreActor() public {
        assertEq(aliceDeleGator.isValidSignature(HASH, _envelope()), bytes4(0xffffffff));
    }

    function test_isValidSignature_ignoresKeystoreContractStorage() public {
        vm.store(KEYSTORE, _configSlot(users.alice.addr, ACTOR_ID), bytes32(uint256(uint160(address(authenticator)))));

        assertEq(aliceDeleGator.isValidSignature(HASH, _envelope()), bytes4(0xffffffff));
    }

    function test_isValidSignature_acceptsECDSAWhileEnabled() public {
        assertEq(aliceDeleGator.isValidSignature(HASH, signHash(users.alice, HASH)), bytes4(0x1626ba7e));
    }

    function test_isValidSignature_rejectsECDSAForProxyAccount() public {
        PQEIP7702StatelessDeleGator deleGator_ = PQEIP7702StatelessDeleGator(payable(_deployAccount(ACTOR_ID)));

        assertFalse(deleGator_.isECDSADisabled());
        assertEq(deleGator_.isValidSignature(HASH, signHash(users.alice, HASH)), bytes4(0xffffffff));
        assertEq(deleGator_.isValidSignature(HASH, _envelope()), bytes4(0x1626ba7e));
    }

    function test_isValidSignature_rejectsSelfKeystoreActorForProxyAccount() public {
        address account_ = makeAddr("PQ account");
        vm.etch(account_, _erc1167(address(pqDeleGatorImpl)));
        bytes32 selfActorId_ = bytes32(uint256(uint160(account_)));
        MockAuthenticator self_ = new MockAuthenticator(selfActorId_);
        _authorize(account_, selfActorId_, address(self_), 0);

        bytes memory envelope_ = abi.encodePacked(uint8(1), address(self_), KEY);
        assertEq(PQEIP7702StatelessDeleGator(payable(account_)).isValidSignature(HASH, envelope_), bytes4(0xffffffff));
    }

    function test_validateKeystoreSignature_returnsActor() public {
        _authorize(users.alice.addr, ACTOR_ID, address(authenticator), 0x0003);

        (bytes32 actorId_, uint16 scope_) = aliceDeleGator.validateKeystoreSignature(HASH, _envelope());
        assertEq(actorId_, ACTOR_ID);
        assertEq(scope_, 0x0003);
    }

    ////////////////////// ECDSA //////////////////////

    function test_isECDSADisabled_falseWhileECDSAEnabled() public {
        assertFalse(aliceDeleGator.isECDSADisabled());
    }

    function test_getVersion() public {
        assertEq(aliceDeleGator.PQ_VERSION(), "0.6.0");
        assertEq(aliceDeleGator.VERSION(), "1.3.0");
        assertEq(address(aliceDeleGator.KEYSTORE()), KEYSTORE);
        assertEq(aliceDeleGator.FRAME_VALIDATOR(), frameValidator);
        assertEq(aliceDeleGator.SET_SELF_DELEGATE(), setSelfDelegate);
    }

    ////////////////////// Helpers //////////////////////

    function _assertRegistered(address _account) internal {
        assertEq(vm.load(_account, _configSlot(_account, ACTOR_ID)), bytes32(uint256(uint160(address(authenticator)))));
        assertEq(uint32(uint256(vm.load(_account, _stateSlot(_account))) >> 64), 1);
        assertEq(vm.load(KEYSTORE, _configSlot(_account, ACTOR_ID)), bytes32(0));
        assertEq(vm.load(KEYSTORE, _stateSlot(_account)), bytes32(0));
        assertEq(PQEIP7702StatelessDeleGator(payable(_account)).isValidSignature(HASH, _envelope()), bytes4(0x1626ba7e));
    }

    /// @dev Writes a Keystore actor config into the account's own storage
    function _authorize(address _account, bytes32 _actorId, address _authenticator, uint16 _scope) internal {
        vm.store(_account, _configSlot(_account, _actorId), bytes32(uint256(uint160(_authenticator)) | (uint256(_scope) << 208)));
    }

    function _configSlot(address _account, bytes32 _actorId) internal pure returns (bytes32) {
        return keccak256(abi.encode(_account, keccak256(abi.encode(_actorId, uint256(0)))));
    }

    function _deploy(bytes memory _create2Data) internal returns (address deployed_) {
        (bool success_, bytes memory result_) = PQAccountInitCode.DETERMINISTIC_DEPLOYER.call(_create2Data);
        require(success_ && result_.length == 20, "DeployFailed");
        deployed_ = address(bytes20(result_));
    }

    function _deployAccount(bytes32 _actorId) internal returns (address) {
        return
            _deploy(
                bytes.concat(bytes32(0), PQAccountInitCode.initCode(address(pqDeleGatorImpl), address(authenticator), _actorId))
            );
    }

    function _envelope() internal view returns (bytes memory) {
        return abi.encodePacked(uint8(1), address(authenticator), KEY);
    }

    function _erc1167(address _implementation) internal pure returns (bytes memory) {
        return abi.encodePacked(hex"363d3d373d3d3d363d73", _implementation, hex"5af43d82803e903d91602b57fd5bf3");
    }

    function _goldenPublicKey() internal pure returns (bytes memory) {
        return hex"0101010101010101010101010101010101010101010101010101010101010101";
    }

    /// @dev `applySignedAccountChanges` calldata for `_account`, signed by Alice's inline ECDSA key, authorizing
    /// ACTOR_ID as an admin with the mock authenticator on the local channel
    function _signedAuthorize(address _account) internal view returns (bytes memory) {
        ITestKeystore.AccountChange[] memory changes_ = new ITestKeystore.AccountChange[](1);
        changes_[0] = ITestKeystore.AccountChange(
            0, abi.encode(ACTOR_ID, ITestKeystore.ActorConfig(address(authenticator), 0, 0), bytes(""))
        );
        bytes32 changeHash_ = keccak256(abi.encode(keystore.ACCOUNT_CHANGE_TYPEHASH(), uint8(0), keccak256(changes_[0].payload)));
        bytes32 digest_ = keccak256(
            abi.encode(
                keystore.SIGNED_ACCOUNT_CHANGES_TYPEHASH(),
                users.alice.addr,
                block.chainid,
                uint64(0),
                keccak256(abi.encodePacked(changeHash_))
            )
        );
        ITestKeystore.SignedAccountChanges memory batch_ = ITestKeystore.SignedAccountChanges(
            0, 0, changes_, abi.encodePacked(K1_AUTHENTICATOR, signHash(users.alice, digest_))
        );
        return abi.encodeCall(ITestKeystore.applySignedAccountChanges, (_account, batch_));
    }

    function _stateSlot(address _account) internal pure returns (bytes32) {
        return keccak256(abi.encode(_account, uint256(1)));
    }

    function _validateFrame(address _account, bytes memory _data) internal {
        (bool success_, bytes memory result_) = _account.call(_data);
        if (!success_) {
            assembly {
                revert(add(result_, 32), mload(result_))
            }
        }
    }

    /// @dev The Keystore's CREATE2 deployer calldata from vendor/eip-8130, without the trailing newline
    function _vendorKeystore() internal view returns (bytes memory) {
        bytes memory hex_ = bytes(vm.readFile("vendor/eip-8130/Keystore.create2.hex"));
        uint256 length_ = hex_.length;
        while (length_ != 0 && (hex_[length_ - 1] == 0x0a || hex_[length_ - 1] == 0x0d || hex_[length_ - 1] == 0x20)) {
            --length_;
        }
        assembly {
            mstore(hex_, length_)
        }
        return vm.parseBytes(string(hex_));
    }
}
