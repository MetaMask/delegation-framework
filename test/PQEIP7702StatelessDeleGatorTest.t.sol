// SPDX-License-Identifier: MIT AND Apache-2.0
pragma solidity 0.8.23;

import { IAuthenticator } from "../src/EIP7702/pq/interfaces/IAuthenticator.sol";
import { IKeystore } from "../src/EIP7702/pq/interfaces/IKeystore.sol";
import { PQEIP7702StatelessDeleGator } from "../src/EIP7702/pq/PQEIP7702StatelessDeleGator.sol";
import { EIP7702DeleGatorCore } from "../src/EIP7702/EIP7702DeleGatorCore.sol";
import { BaseTest } from "./utils/BaseTest.t.sol";
import { Implementation, SignatureType } from "./utils/Types.t.sol";

/**
 * @dev Minimal stand-in for the EIP-8130 Keystore's authentication of explicit actors, which needs solc 0.8.36 and
 * the osaka EVM. The canonical Keystore is exercised on the devnet.
 */
contract MockKeystore is IKeystore {
    struct Actor {
        address authenticator;
        uint16 scope;
    }

    mapping(address account => mapping(bytes32 actorId => Actor)) public actors;

    bytes public lastChange;

    function authorize(address _account, bytes32 _actorId, address _authenticator, uint16 _scope) external {
        actors[_account][_actorId] = Actor(_authenticator, _scope);
    }

    function authenticateActor(address _account, bytes32 _hash, bytes calldata _auth) public view returns (bytes32, uint16) {
        address authenticator_ = address(bytes20(_auth[:20]));
        bytes32 actorId_ = IAuthenticator(authenticator_).authenticate(_hash, _auth[20:]);
        require(actorId_ != bytes32(0), "AuthenticationFailed");
        Actor memory actor_ = actors[_account][actorId_];
        require(actor_.authenticator == authenticator_, "AuthenticatorMismatch");
        return (actorId_, actor_.scope);
    }

    function validateSignature(address _account, bytes32 _hash, bytes calldata _auth) external view returns (bytes32, uint16) {
        require(uint8(_auth[0]) == 1, "UnknownSignatureType");
        return authenticateActor(_account, keccak256(abi.encode(_account, block.chainid, _hash)), _auth[1:]);
    }

    function applySignedAccountChanges(bytes calldata _change) external {
        require(_change.length != 0, "NoChanges");
        lastChange = _change;
    }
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
 * @title PQ EIP7702 Stateless DeleGator Test
 * @dev The Yul helpers (PQFrameValidator, PQSetSelfDelegate, PQClaimAuthenticator) need the EIP-8141 and EIP-7851
 * opcodes, which the test EVM lacks, so they are tested on a devnet. Here they and the Keystore are mocked. The test
 * EVM also refuses to etch an EIP-7851 0xef0101 delegation, so the ECDSA-disabled state is only tested on a devnet.
 */
contract PQEIP7702StatelessDeleGatorTest is BaseTest {
    ////////////////////// Configure BaseTest //////////////////////

    constructor() {
        IMPLEMENTATION = Implementation.EIP7702Stateless;
        SIGNATURE_TYPE = SignatureType.EOA;
    }

    ////////////////////////////// State //////////////////////////////

    bytes32 internal constant ACTOR_ID = keccak256("pq public key");

    bytes32 internal constant HASH = keccak256("message");

    bytes32 internal constant KEY = keccak256("claim key");

    /// @dev Stores its 32-byte calldata in slot 0 of the calling account and stops, standing in for SETSELFDELEGATE
    bytes internal constant MOCK_SET_SELF_DELEGATE = hex"60003560005500";

    /// @dev Reverts
    bytes internal constant REVERTER = hex"60006000fd";

    address internal frameValidator = makeAddr("PQFrameValidator");

    address internal setSelfDelegate = makeAddr("PQSetSelfDelegate");

    MockKeystore public keystore;

    MockAuthenticator public authenticator;

    PQEIP7702StatelessDeleGator public pqDeleGatorImpl;

    PQEIP7702StatelessDeleGator public aliceDeleGator;

    ////////////////////// Set up //////////////////////

    function setUp() public override {
        super.setUp();

        keystore = new MockKeystore();
        authenticator = new MockAuthenticator(ACTOR_ID);
        pqDeleGatorImpl =
            new PQEIP7702StatelessDeleGator(delegationManager, entryPoint, frameValidator, setSelfDelegate, keystore);
        vm.etch(users.alice.addr, bytes.concat(hex"ef0100", abi.encodePacked(pqDeleGatorImpl)));
        aliceDeleGator = PQEIP7702StatelessDeleGator(payable(users.alice.addr));
        vm.etch(setSelfDelegate, MOCK_SET_SELF_DELEGATE);
    }

    ////////////////////// Frame validation //////////////////////

    function test_validateFrame_passesKeystoreAuthenticatorAndKey() public {
        vm.etch(frameValidator, hex"00");

        vm.expectCall(frameValidator, abi.encodePacked(bytes32(uint256(uint160(address(keystore)))), authenticator, KEY));
        _validateFrame(abi.encodePacked(PQEIP7702StatelessDeleGator.validateFrame.selector, authenticator, KEY));
    }

    function test_validateFrame_selector() public {
        assertEq(PQEIP7702StatelessDeleGator.validateFrame.selector, bytes4(0x634b01e8));
    }

    function test_validateFrame_revertsForWrongDataLength() public {
        vm.etch(frameValidator, hex"00");

        vm.expectRevert(PQEIP7702StatelessDeleGator.InvalidFrameSignature.selector);
        aliceDeleGator.validateFrame();

        vm.expectRevert(PQEIP7702StatelessDeleGator.InvalidFrameSignature.selector);
        _validateFrame(abi.encodePacked(PQEIP7702StatelessDeleGator.validateFrame.selector, authenticator, KEY, uint8(0)));
    }

    function test_validateFrame_revertsIfValidatorFails() public {
        vm.etch(frameValidator, REVERTER);

        vm.expectRevert(PQEIP7702StatelessDeleGator.InvalidFrameSignature.selector);
        _validateFrame(abi.encodePacked(PQEIP7702StatelessDeleGator.validateFrame.selector, authenticator, KEY));
    }

    ////////////////////// ECDSA disabling //////////////////////

    function test_registerAndDisableECDSA_appliesChangesAndSetsSelfDelegate() public {
        bytes memory change_ = abi.encodeCall(MockKeystore.applySignedAccountChanges, ("changes"));

        vm.expectCall(address(keystore), change_);
        vm.expectEmit(users.alice.addr);
        emit PQEIP7702StatelessDeleGator.ECDSADisabled();
        vm.prank(users.alice.addr);
        aliceDeleGator.registerAndDisableECDSA(change_);

        assertEq(keystore.lastChange(), "changes");
        assertEq(vm.load(users.alice.addr, 0), bytes32(uint256(uint160(address(pqDeleGatorImpl)))));
        assertEq(aliceDeleGator.DELEGATOR_IMPLEMENTATION(), address(pqDeleGatorImpl));
    }

    function test_registerAndDisableECDSA_skipsEmptyKeystoreCall() public {
        vm.prank(users.alice.addr);
        aliceDeleGator.registerAndDisableECDSA("");

        assertEq(vm.load(users.alice.addr, 0), bytes32(uint256(uint160(address(pqDeleGatorImpl)))));
    }

    function test_registerAndDisableECDSA_bubblesKeystoreRevert() public {
        vm.prank(users.alice.addr);
        vm.expectRevert("NoChanges");
        aliceDeleGator.registerAndDisableECDSA(abi.encodeCall(MockKeystore.applySignedAccountChanges, ("")));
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
        keystore.authorize(users.alice.addr, ACTOR_ID, address(authenticator), 0);

        assertEq(aliceDeleGator.isValidSignature(HASH, _envelope()), bytes4(0x1626ba7e));
    }

    function test_isValidSignature_acceptsOperatorKeystoreActor() public {
        keystore.authorize(users.alice.addr, ACTOR_ID, address(authenticator), 0x0003);

        assertEq(aliceDeleGator.isValidSignature(HASH, _envelope()), bytes4(0x1626ba7e));
    }

    function test_isValidSignature_rejectsNonOperatorKeystoreActor() public {
        keystore.authorize(users.alice.addr, ACTOR_ID, address(authenticator), 0x0008);

        assertEq(aliceDeleGator.isValidSignature(HASH, _envelope()), bytes4(0xffffffff));
    }

    function test_isValidSignature_rejectsUnknownKeystoreActor() public {
        assertEq(aliceDeleGator.isValidSignature(HASH, _envelope()), bytes4(0xffffffff));
    }

    function test_isValidSignature_acceptsECDSAWhileEnabled() public {
        assertEq(aliceDeleGator.isValidSignature(HASH, signHash(users.alice, HASH)), bytes4(0x1626ba7e));
    }

    function test_isValidSignature_rejectsECDSAForProxyAccount() public {
        address account_ = makeAddr("PQ account");
        vm.etch(account_, _erc1167(address(pqDeleGatorImpl)));
        PQEIP7702StatelessDeleGator deleGator_ = PQEIP7702StatelessDeleGator(payable(account_));
        keystore.authorize(account_, ACTOR_ID, address(authenticator), 0);

        assertFalse(deleGator_.isECDSADisabled());
        assertEq(deleGator_.isValidSignature(HASH, signHash(users.alice, HASH)), bytes4(0xffffffff));
        assertEq(deleGator_.isValidSignature(HASH, _envelope()), bytes4(0x1626ba7e));
    }

    function test_isValidSignature_rejectsSelfKeystoreActorForProxyAccount() public {
        address account_ = makeAddr("PQ account");
        vm.etch(account_, _erc1167(address(pqDeleGatorImpl)));
        bytes32 selfActorId_ = bytes32(uint256(uint160(account_)));
        MockAuthenticator self_ = new MockAuthenticator(selfActorId_);
        keystore.authorize(account_, selfActorId_, address(self_), 0);

        bytes memory envelope_ = abi.encodePacked(uint8(1), address(self_), KEY);
        assertEq(PQEIP7702StatelessDeleGator(payable(account_)).isValidSignature(HASH, envelope_), bytes4(0xffffffff));
    }

    ////////////////////// ECDSA //////////////////////

    function test_isECDSADisabled_falseWhileECDSAEnabled() public {
        assertFalse(aliceDeleGator.isECDSADisabled());
    }

    function test_getVersion() public {
        assertEq(aliceDeleGator.PQ_VERSION(), "0.6.0");
        assertEq(aliceDeleGator.VERSION(), "1.3.0");
        assertEq(address(aliceDeleGator.KEYSTORE()), address(keystore));
        assertEq(aliceDeleGator.FRAME_VALIDATOR(), frameValidator);
        assertEq(aliceDeleGator.SET_SELF_DELEGATE(), setSelfDelegate);
    }

    ////////////////////// Helpers //////////////////////

    function _validateFrame(bytes memory _data) internal {
        (bool success_, bytes memory result_) = address(aliceDeleGator).call(_data);
        if (!success_) {
            assembly {
                revert(add(result_, 32), mload(result_))
            }
        }
    }

    function _envelope() internal view returns (bytes memory) {
        return abi.encodePacked(uint8(1), address(authenticator), KEY);
    }

    function _erc1167(address _implementation) internal pure returns (bytes memory) {
        return abi.encodePacked(hex"363d3d373d3d3d363d73", _implementation, hex"5af43d82803e903d91602b57fd5bf3");
    }
}
