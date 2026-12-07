// SPDX-License-Identifier: MIT AND Apache-2.0
pragma solidity 0.8.23;

import { EIP7702DeleGatorCore } from "../src/EIP7702/EIP7702DeleGatorCore.sol";
import { PQEIP7702StatelessDeleGator } from "../src/EIP7702/pq/PQEIP7702StatelessDeleGator.sol";
import { BaseTest } from "./utils/BaseTest.t.sol";
import { Implementation, SignatureType } from "./utils/Types.t.sol";

/**
 * @title PQ EIP7702 Stateless DeleGator Test
 * @dev Frame validation needs the EIP-8141 opcodes, which the test EVM lacks, so it is tested on a devnet.
 */
contract PQEIP7702StatelessDeleGatorTest is BaseTest {
    ////////////////////// Configure BaseTest //////////////////////

    constructor() {
        IMPLEMENTATION = Implementation.EIP7702Stateless;
        SIGNATURE_TYPE = SignatureType.EOA;
    }

    ////////////////////////////// State //////////////////////////////

    bytes32 internal constant KEY_HASH = keccak256("pq public key");

    address internal frameValidator = makeAddr("PQFrameValidator");

    address internal ecdsaDisabler = makeAddr("PQECDSADisabler");

    /// @dev Stand-in for the Yul disabler, returning 1, as the test EVM lacks SETSELFDELEGATE
    bytes internal constant DISABLER_SUCCESS = hex"600160005260206000f3";

    PQEIP7702StatelessDeleGator public pqDeleGatorImpl;

    PQEIP7702StatelessDeleGator public aliceDeleGator;

    ////////////////////// Set up //////////////////////

    function setUp() public override {
        super.setUp();

        pqDeleGatorImpl = new PQEIP7702StatelessDeleGator(delegationManager, entryPoint, frameValidator, ecdsaDisabler);
        vm.etch(users.alice.addr, bytes.concat(hex"ef0100", abi.encodePacked(pqDeleGatorImpl)));
        aliceDeleGator = PQEIP7702StatelessDeleGator(payable(users.alice.addr));
    }

    ////////////////////// Tests //////////////////////

    function test_registerPQKey_storesKeyHash() public {
        vm.expectEmit(true, false, false, false, address(aliceDeleGator));
        emit PQEIP7702StatelessDeleGator.PQKeyRegistered(KEY_HASH);

        vm.prank(address(aliceDeleGator));
        aliceDeleGator.registerPQKey(KEY_HASH);

        assertEq(aliceDeleGator.pqKeyHash(), KEY_HASH);
    }

    function test_registerPQKey_rotatesKeyHash() public {
        vm.startPrank(address(aliceDeleGator));
        aliceDeleGator.registerPQKey(KEY_HASH);
        aliceDeleGator.registerPQKey(bytes32(uint256(1)));
        vm.stopPrank();

        assertEq(aliceDeleGator.pqKeyHash(), bytes32(uint256(1)));
    }

    function test_registerPQKey_revertsIfNotSelf() public {
        vm.prank(users.bob.addr);
        vm.expectRevert(EIP7702DeleGatorCore.NotEntryPointOrSelf.selector);
        aliceDeleGator.registerPQKey(KEY_HASH);
    }

    function test_pqKeyHash_isZeroByDefault() public {
        assertEq(aliceDeleGator.pqKeyHash(), bytes32(0));
    }

    function test_validateFrame_revertsWithoutKey() public {
        vm.expectRevert(PQEIP7702StatelessDeleGator.PQKeyNotRegistered.selector);
        aliceDeleGator.validateFrame();
    }

    function test_validateFrame_revertsIfValidatorFails() public {
        vm.etch(frameValidator, hex"60006000fd");
        vm.prank(address(aliceDeleGator));
        aliceDeleGator.registerPQKey(KEY_HASH);

        vm.expectRevert(PQEIP7702StatelessDeleGator.InvalidFrameSignature.selector);
        aliceDeleGator.validateFrame();
    }

    function test_validateFrame_succeedsIfValidatorSucceeds() public {
        vm.etch(frameValidator, hex"00");
        vm.prank(address(aliceDeleGator));
        aliceDeleGator.registerPQKey(KEY_HASH);

        aliceDeleGator.validateFrame();
    }

    function test_disableECDSA_revertsWithoutKey() public {
        vm.etch(ecdsaDisabler, DISABLER_SUCCESS);
        vm.prank(address(aliceDeleGator));
        vm.expectRevert(PQEIP7702StatelessDeleGator.PQKeyNotRegistered.selector);
        aliceDeleGator.disableECDSA();
    }

    function test_disableECDSA_revertsIfNotSelf() public {
        vm.prank(users.bob.addr);
        vm.expectRevert(EIP7702DeleGatorCore.NotEntryPointOrSelf.selector);
        aliceDeleGator.disableECDSA();
    }

    function test_disableECDSA_revertsIfDisablerFails() public {
        vm.etch(ecdsaDisabler, hex"60006000fd");
        vm.startPrank(address(aliceDeleGator));
        aliceDeleGator.registerPQKey(KEY_HASH);
        vm.expectRevert(PQEIP7702StatelessDeleGator.ECDSADisableFailed.selector);
        aliceDeleGator.disableECDSA();
        vm.stopPrank();
    }

    function test_disableECDSA_emitsEvent() public {
        vm.etch(ecdsaDisabler, DISABLER_SUCCESS);
        vm.startPrank(address(aliceDeleGator));
        aliceDeleGator.registerPQKey(KEY_HASH);
        vm.expectEmit(false, false, false, false, address(aliceDeleGator));
        emit PQEIP7702StatelessDeleGator.ECDSADisabled();
        aliceDeleGator.disableECDSA();
        vm.stopPrank();
    }

    function test_registerPQKeyAndDisableECDSA_registersAndDisables() public {
        vm.etch(ecdsaDisabler, DISABLER_SUCCESS);
        vm.expectEmit(true, false, false, false, address(aliceDeleGator));
        emit PQEIP7702StatelessDeleGator.PQKeyRegistered(KEY_HASH);
        vm.expectEmit(false, false, false, false, address(aliceDeleGator));
        emit PQEIP7702StatelessDeleGator.ECDSADisabled();

        vm.prank(address(aliceDeleGator));
        aliceDeleGator.registerPQKeyAndDisableECDSA(KEY_HASH);

        assertEq(aliceDeleGator.pqKeyHash(), KEY_HASH);
    }

    function test_registerPQKeyAndDisableECDSA_revertsWithZeroKey() public {
        vm.etch(ecdsaDisabler, DISABLER_SUCCESS);
        vm.prank(address(aliceDeleGator));
        vm.expectRevert(PQEIP7702StatelessDeleGator.PQKeyNotRegistered.selector);
        aliceDeleGator.registerPQKeyAndDisableECDSA(bytes32(0));
    }

    function test_isECDSADisabled_falseWhileECDSAEnabled() public {
        assertFalse(aliceDeleGator.isECDSADisabled());
    }

    function test_getVersion() public {
        assertEq(aliceDeleGator.PQ_VERSION(), "0.2.0");
        assertEq(aliceDeleGator.VERSION(), "1.3.0");
    }
}
