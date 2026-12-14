// SPDX-License-Identifier: MIT AND Apache-2.0
pragma solidity 0.8.23;

import { Test } from "forge-std/Test.sol";

/// @dev The setEvmVersion cheatcode, missing from the vendored forge-std
interface IEvmVersionCheat {
    function setEvmVersion(string calldata evm_) external;
}

/// @dev Stand-in for a PQ verifier precompile: returns the 32-byte word 1 iff keccak256 of the input is stored at slot 0
contract MockPQVerifier {
    fallback(bytes calldata input_) external returns (bytes memory) {
        bytes32 expected_;
        assembly {
            expected_ := sload(0)
        }
        return abi.encode(keccak256(input_) == expected_ ? uint256(1) : uint256(0));
    }
}

/// @dev Tests yul/pq/PQVerifierAuthenticator.yul against a mock verifier
contract PQVerifierAuthenticatorTest is Test {
    /// @dev solc 0.8.33 --strict-assembly --evm-version osaka --optimize --bin yul/pq/PQVerifierAuthenticator.yul
    bytes internal constant INIT_CODE =
        hex"604060a98060155f398138603f19018239015ff3fe6330ba1adf5f3560e01c0360a5576024358060040135602482016040603f1938015f395f5190602051905f94828511603a575b855f5260205ff35b8260201460815750915f80928560209560403760402094858252604001915b60043585525afa606c575b808080806032565b60015f511460203d14161560645790505f6064565b935f925060208391819593358352818320966044601f198301910160403701916059565b5f80fd";

    address internal constant VERIFIER = address(0x81a4);
    bytes32 internal constant HASH = keccak256("signed digest");

    /// @dev The Yul targets Osaka (PUSH0), the project's default EVM version is london
    function setUp() public {
        IEvmVersionCheat(address(vm)).setEvmVersion("osaka");
    }

    function _deploy(uint256 pkLength_) internal returns (address authenticator_) {
        bytes memory initCode_ = bytes.concat(INIT_CODE, abi.encode(VERIFIER, pkLength_));
        assembly {
            authenticator_ := create(0, add(initCode_, 32), mload(initCode_))
        }
        require(authenticator_ != address(0), "deploy failed");
        vm.etch(VERIFIER, address(new MockPQVerifier()).code);
    }

    function _authenticate(address authenticator_, bytes memory data_) internal view returns (bytes32 actorId_) {
        (bool ok_, bytes memory ret_) =
            authenticator_.staticcall(abi.encodeWithSignature("authenticate(bytes32,bytes)", HASH, data_));
        require(ok_ && ret_.length == 32, "authenticate failed");
        actorId_ = abi.decode(ret_, (bytes32));
    }

    function test_hashedKey() public {
        address authenticator_ = _deploy(48);
        bytes memory pk_ = bytes.concat(keccak256("pk0"), bytes16(keccak256("pk1")));
        bytes memory sig_ = bytes.concat(keccak256("sig"), bytes7(0x01020304050607));
        bytes memory input_ = bytes.concat(keccak256(pk_), HASH, pk_, sig_);

        vm.store(VERIFIER, 0, keccak256(input_));
        assertEq(_authenticate(authenticator_, bytes.concat(pk_, sig_)), keccak256(pk_));

        vm.store(VERIFIER, 0, bytes32(0));
        assertEq(_authenticate(authenticator_, bytes.concat(pk_, sig_)), bytes32(0));
    }

    function test_rawKey() public {
        address authenticator_ = _deploy(32);
        bytes32 pk_ = keccak256("slh-dsa pk");
        bytes memory sig_ = bytes.concat(keccak256("sig"), keccak256("sig2"), bytes3(0x010203));
        bytes memory input_ = bytes.concat(pk_, HASH, sig_);

        vm.store(VERIFIER, 0, keccak256(input_));
        assertEq(_authenticate(authenticator_, bytes.concat(pk_, sig_)), keccak256(abi.encode(pk_)));
    }

    function test_shortData() public {
        address authenticator_ = _deploy(32);
        assertEq(_authenticate(authenticator_, abi.encodePacked(keccak256("pk"))), bytes32(0));
    }

    function test_wrongSelector() public {
        address authenticator_ = _deploy(32);
        (bool ok_,) = authenticator_.staticcall(hex"12345678");
        assertFalse(ok_);
    }
}
