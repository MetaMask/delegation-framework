// SPDX-License-Identifier: MIT
// Ported from lean-account @352f169 (Copyright (c) 2026 Nicolas Consigny) to solc 0.8.23.
pragma solidity 0.8.23;

/// @notice Code of lean-account's yul/FrameHelper.yul (solc 0.8.33, EVM cancun, optimizer runs 1000000).
library FrameCode {
    /// @dev The instructions of EIP-8141, one per call. 92 bytes of runtime code.
    bytes internal constant FRAME_HELPER =
        hex"605c80600a5f395ff3fe6001355f3560f81c80600114605357806002146047578060031460365780600414603057600514602d575f80fd5ba7005b505f80aa005b506041359060213590b45f5260205ff35b50602135b35f5260205ff35b50b05f5260205ff3";

    bytes internal constant FRAME_HELPER_RUNTIME =
        hex"6001355f3560f81c80600114605357806002146047578060031460365780600414603057600514602d575f80fd5ba7005b505f80aa005b506041359060213590b45f5260205ff35b50602135b35f5260205ff35b50b05f5260205ff3";
}
