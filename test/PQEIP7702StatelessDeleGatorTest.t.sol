// SPDX-License-Identifier: MIT AND Apache-2.0
pragma solidity 0.8.23;

import { EIP7702DeleGatorCore } from "../src/EIP7702/EIP7702DeleGatorCore.sol";
import { PQEIP7702StatelessDeleGator } from "../src/EIP7702/pq/PQEIP7702StatelessDeleGator.sol";
import { BaseTest } from "./utils/BaseTest.t.sol";
import { Implementation, SignatureType } from "./utils/Types.t.sol";

/**
 * @title PQ EIP7702 Stateless DeleGator Test
 * @dev Frame validation and the PQECDSAMigrator need the EIP-8141 and EIP-8298 opcodes, which the test EVM lacks,
 * so they are tested on a devnet. Here the migration is simulated by etching the implementation code.
 */
contract PQEIP7702StatelessDeleGatorTest is BaseTest {
    ////////////////////// Configure BaseTest //////////////////////

    constructor() {
        IMPLEMENTATION = Implementation.EIP7702Stateless;
        SIGNATURE_TYPE = SignatureType.EOA;
    }

    ////////////////////////////// State //////////////////////////////

    bytes32 internal constant KEY_HASH = keccak256("pq public key");

    uint8 internal constant ML_DSA_44 = 1;

    uint8 internal constant LEAN_SPHINCS = 2;

    address internal frameValidator = makeAddr("PQFrameValidator");

    PQEIP7702StatelessDeleGator public pqDeleGatorImpl;

    PQEIP7702StatelessDeleGator public aliceDeleGator;

    ////////////////////// Set up //////////////////////

    function setUp() public override {
        super.setUp();

        pqDeleGatorImpl = new PQEIP7702StatelessDeleGator(delegationManager, entryPoint, frameValidator);
        vm.etch(users.alice.addr, bytes.concat(hex"ef0100", abi.encodePacked(pqDeleGatorImpl)));
        aliceDeleGator = PQEIP7702StatelessDeleGator(payable(users.alice.addr));
    }

    ////////////////////// Tests //////////////////////

    function test_registerPQKey_storesKeyHash() public {
        vm.expectEmit(true, true, false, false, address(aliceDeleGator));
        emit PQEIP7702StatelessDeleGator.PQKeyRegistered(LEAN_SPHINCS, KEY_HASH);

        vm.prank(address(aliceDeleGator));
        aliceDeleGator.registerPQKey(LEAN_SPHINCS, KEY_HASH);

        _assertPQKey(LEAN_SPHINCS, KEY_HASH);
    }

    function test_registerPQKey_switchesAlgorithm() public {
        vm.startPrank(address(aliceDeleGator));
        aliceDeleGator.registerPQKey(LEAN_SPHINCS, KEY_HASH);
        aliceDeleGator.registerPQKey(ML_DSA_44, bytes32(uint256(1)));
        vm.stopPrank();

        _assertPQKey(ML_DSA_44, bytes32(uint256(1)));
    }

    function test_registerPQKey_revertsForUnsupportedAlgorithm() public {
        vm.startPrank(address(aliceDeleGator));
        vm.expectRevert(abi.encodeWithSelector(PQEIP7702StatelessDeleGator.UnsupportedPQAlgorithm.selector, 0));
        aliceDeleGator.registerPQKey(0, KEY_HASH);
        vm.expectRevert(abi.encodeWithSelector(PQEIP7702StatelessDeleGator.UnsupportedPQAlgorithm.selector, 3));
        aliceDeleGator.registerPQKey(3, KEY_HASH);
        vm.stopPrank();
    }

    function test_registerPQKey_revertsIfNotSelf() public {
        vm.prank(users.bob.addr);
        vm.expectRevert(EIP7702DeleGatorCore.NotEntryPointOrSelf.selector);
        aliceDeleGator.registerPQKey(LEAN_SPHINCS, KEY_HASH);
    }

    function test_pqKey_isZeroByDefault() public {
        _assertPQKey(0, bytes32(0));
    }

    function test_validateFrame_revertsWithoutKey() public {
        vm.expectRevert(PQEIP7702StatelessDeleGator.PQKeyNotRegistered.selector);
        aliceDeleGator.validateFrame();
    }

    function test_validateFrame_revertsIfValidatorFails() public {
        vm.etch(frameValidator, hex"60006000fd");
        vm.prank(address(aliceDeleGator));
        aliceDeleGator.registerPQKey(LEAN_SPHINCS, KEY_HASH);

        vm.expectRevert(PQEIP7702StatelessDeleGator.InvalidFrameSignature.selector);
        aliceDeleGator.validateFrame();
    }

    function test_validateFrame_succeedsIfValidatorSucceeds() public {
        vm.etch(frameValidator, hex"00");
        vm.prank(address(aliceDeleGator));
        aliceDeleGator.registerPQKey(LEAN_SPHINCS, KEY_HASH);

        aliceDeleGator.validateFrame();
    }

    function test_validateFrame_passesAlgorithmAndKeyHash() public {
        vm.etch(frameValidator, hex"00");
        vm.prank(address(aliceDeleGator));
        aliceDeleGator.registerPQKey(LEAN_SPHINCS, KEY_HASH);

        vm.expectCall(frameValidator, abi.encode(uint256(LEAN_SPHINCS), KEY_HASH));
        aliceDeleGator.validateFrame();
    }

    function test_isECDSADisabled_falseWhileECDSAEnabled() public {
        assertFalse(aliceDeleGator.isECDSADisabled());
    }

    function test_isECDSADisabled_trueAfterAdoptingCode() public {
        _migrate();
        assertTrue(aliceDeleGator.isECDSADisabled());
    }

    function test_migrated_keepsKeyAndValidatesFrames() public {
        vm.prank(address(aliceDeleGator));
        aliceDeleGator.registerPQKey(LEAN_SPHINCS, KEY_HASH);
        _migrate();
        vm.etch(frameValidator, hex"00");

        _assertPQKey(LEAN_SPHINCS, KEY_HASH);
        aliceDeleGator.validateFrame();
    }

    function test_migrated_rejectsECDSASignatures() public {
        bytes32 hash_ = keccak256("message");
        bytes memory signature_ = signHash(users.alice, hash_);
        assertEq(aliceDeleGator.isValidSignature(hash_, signature_), bytes4(0x1626ba7e));

        _migrate();

        assertEq(aliceDeleGator.isValidSignature(hash_, signature_), bytes4(0xffffffff));
    }

    function test_getVersion() public {
        assertEq(aliceDeleGator.PQ_VERSION(), "0.3.0");
        assertEq(aliceDeleGator.VERSION(), "1.3.0");
    }

    ////////////////////// Helpers //////////////////////

    /// @dev Simulates the PQECDSAMigrator's SETCODEFROM: Alice holds the implementation code as regular code
    function _migrate() internal {
        vm.etch(users.alice.addr, address(pqDeleGatorImpl).code);
    }

    function _assertPQKey(uint8 _algorithm, bytes32 _keyHash) internal {
        (uint8 algorithm_, bytes32 keyHash_) = aliceDeleGator.pqKey();
        assertEq(algorithm_, _algorithm);
        assertEq(keyHash_, _keyHash);
    }
}
