// SPDX-License-Identifier: MIT AND Apache-2.0
pragma solidity 0.8.23;

import { IAuthenticator } from "../src/EIP7702/pq/interfaces/IAuthenticator.sol";
import { IKeystore } from "../src/EIP7702/pq/interfaces/IKeystore.sol";
import { LeanSPHINCSAuthenticator } from "../src/EIP7702/pq/LeanSPHINCSAuthenticator.sol";
import { MLDSA44Authenticator } from "../src/EIP7702/pq/MLDSA44Authenticator.sol";
import { PQEIP7702StatelessDeleGator } from "../src/EIP7702/pq/PQEIP7702StatelessDeleGator.sol";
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
 * @dev Frame validation and the PQECDSAMigrator need the EIP-8141 and EIP-8298 opcodes and the devnet signature
 * precompiles, which the test EVM lacks, so they are tested on a devnet. Here the precompiles and the Keystore are
 * mocked and the migration is simulated by etching the implementation code.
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

    /// @dev Returns 1, a valid signature
    bytes internal constant VALID_PRECOMPILE = hex"600160005260206000f3";

    /// @dev Returns 0, an invalid signature
    bytes internal constant INVALID_PRECOMPILE = hex"600060005260206000f3";

    address internal constant ML_DSA_44_PRECOMPILE = address(0x12);

    address internal constant LEAN_SPHINCS_PRECOMPILE = address(0x13);

    address internal frameValidator = makeAddr("PQFrameValidator");

    MockKeystore public keystore;

    MockAuthenticator public authenticator;

    PQEIP7702StatelessDeleGator public pqDeleGatorImpl;

    PQEIP7702StatelessDeleGator public aliceDeleGator;

    ////////////////////// Set up //////////////////////

    function setUp() public override {
        super.setUp();

        keystore = new MockKeystore();
        authenticator = new MockAuthenticator(ACTOR_ID);
        pqDeleGatorImpl = new PQEIP7702StatelessDeleGator(delegationManager, entryPoint, frameValidator, keystore);
        vm.etch(users.alice.addr, bytes.concat(hex"ef0100", abi.encodePacked(pqDeleGatorImpl)));
        aliceDeleGator = PQEIP7702StatelessDeleGator(payable(users.alice.addr));
        vm.etch(ML_DSA_44_PRECOMPILE, VALID_PRECOMPILE);
        vm.etch(LEAN_SPHINCS_PRECOMPILE, VALID_PRECOMPILE);
    }

    ////////////////////// Authenticators //////////////////////

    function test_mldsa44Authenticator_returnsKeyHash() public {
        MLDSA44Authenticator authenticator_ = new MLDSA44Authenticator();
        bytes memory publicKey_ = _bytes(1312, 0xaa);
        bytes memory signature_ = _bytes(2420, 0xbb);

        vm.expectCall(ML_DSA_44_PRECOMPILE, abi.encodePacked(publicKey_, HASH, signature_));
        assertEq(authenticator_.authenticate(HASH, bytes.concat(publicKey_, signature_)), keccak256(publicKey_));
    }

    function test_leanSPHINCSAuthenticator_returnsKeyHash() public {
        LeanSPHINCSAuthenticator authenticator_ = new LeanSPHINCSAuthenticator();
        bytes memory publicKey_ = _bytes(32, 0xaa);
        bytes memory signature_ = _bytes(7740, 0xbb);

        vm.expectCall(LEAN_SPHINCS_PRECOMPILE, abi.encodePacked(publicKey_, HASH, signature_));
        assertEq(authenticator_.authenticate(HASH, bytes.concat(publicKey_, signature_)), keccak256(publicKey_));
    }

    function test_authenticator_returnsZeroForInvalidSignature() public {
        LeanSPHINCSAuthenticator authenticator_ = new LeanSPHINCSAuthenticator();
        vm.etch(LEAN_SPHINCS_PRECOMPILE, INVALID_PRECOMPILE);

        assertEq(authenticator_.authenticate(HASH, _bytes(7772, 0xaa)), bytes32(0));
    }

    function test_authenticator_returnsZeroWithoutPrecompile() public {
        LeanSPHINCSAuthenticator authenticator_ = new LeanSPHINCSAuthenticator();
        vm.etch(LEAN_SPHINCS_PRECOMPILE, "");

        assertEq(authenticator_.authenticate(HASH, _bytes(7772, 0xaa)), bytes32(0));
    }

    function test_authenticator_returnsZeroForWrongLength() public {
        MLDSA44Authenticator authenticator_ = new MLDSA44Authenticator();

        assertEq(authenticator_.authenticate(HASH, _bytes(3731, 0xaa)), bytes32(0));
        assertEq(authenticator_.authenticate(HASH, _bytes(3733, 0xaa)), bytes32(0));
    }

    ////////////////////// Frame validation //////////////////////

    function test_validateFrame_passesKeystore() public {
        vm.etch(frameValidator, hex"00");

        vm.expectCall(frameValidator, abi.encode(address(keystore)));
        aliceDeleGator.validateFrame();
    }

    function test_validateFrame_revertsIfValidatorFails() public {
        vm.etch(frameValidator, hex"60006000fd");

        vm.expectRevert(PQEIP7702StatelessDeleGator.InvalidFrameSignature.selector);
        aliceDeleGator.validateFrame();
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

    function test_isValidSignature_rejectsSelfKeystoreActorOnceECDSADisabled() public {
        bytes32 selfActorId_ = bytes32(uint256(uint160(address(users.alice.addr))));
        MockAuthenticator self_ = new MockAuthenticator(selfActorId_);
        keystore.authorize(users.alice.addr, selfActorId_, address(self_), 0);
        bytes memory envelope_ = abi.encodePacked(uint8(1), address(self_), "sig");
        assertEq(aliceDeleGator.isValidSignature(HASH, envelope_), bytes4(0x1626ba7e));

        _migrate();

        assertEq(aliceDeleGator.isValidSignature(HASH, envelope_), bytes4(0xffffffff));
    }

    function test_isValidSignature_acceptsKeystoreActorOnceECDSADisabled() public {
        keystore.authorize(users.alice.addr, ACTOR_ID, address(authenticator), 0);
        _migrate();

        assertEq(aliceDeleGator.isValidSignature(HASH, _envelope()), bytes4(0x1626ba7e));
    }

    function test_migrated_rejectsECDSASignatures() public {
        bytes memory signature_ = signHash(users.alice, HASH);
        assertEq(aliceDeleGator.isValidSignature(HASH, signature_), bytes4(0x1626ba7e));

        _migrate();

        assertEq(aliceDeleGator.isValidSignature(HASH, signature_), bytes4(0xffffffff));
    }

    ////////////////////// ECDSA //////////////////////

    function test_isECDSADisabled_falseWhileECDSAEnabled() public {
        assertFalse(aliceDeleGator.isECDSADisabled());
    }

    function test_isECDSADisabled_trueAfterAdoptingCode() public {
        _migrate();
        assertTrue(aliceDeleGator.isECDSADisabled());
    }

    function test_getVersion() public {
        assertEq(aliceDeleGator.PQ_VERSION(), "0.5.0");
        assertEq(aliceDeleGator.VERSION(), "1.3.0");
        assertEq(address(aliceDeleGator.KEYSTORE()), address(keystore));
    }

    ////////////////////// Helpers //////////////////////

    /// @dev Simulates the PQECDSAMigrator's SETCODEFROM: Alice holds the implementation code as regular code
    function _migrate() internal {
        vm.etch(users.alice.addr, address(pqDeleGatorImpl).code);
    }

    function _envelope() internal view returns (bytes memory) {
        return abi.encodePacked(uint8(1), address(authenticator), "pk || sig");
    }

    function _bytes(uint256 _length, bytes1 _value) internal pure returns (bytes memory bytes_) {
        bytes_ = new bytes(_length);
        for (uint256 i_; i_ < _length; ++i_) {
            bytes_[i_] = _value;
        }
    }
}
