// PQFrameValidator: validates an EIP-8141 frame transaction signed with ML-DSA-44 (bogota-devnet-1).
//
// Experimental. DELEGATECALLed by PQEIP7702StatelessDeleGator from a VERIFY frame, so APPROVE runs
// in the context of the account. Solidity cannot emit the EIP-8141 opcodes, hence this Yul helper.
//
// Calldata: keyHash (32 bytes), the registered keccak256 of the ML-DSA-44 public key.
// Signature entry 0 must be an ARBITRARY entry holding pk (1312) || sig (2420), with a valid
// signature over the canonical signature hash, checked by the ML-DSA-44 precompile at 0x12.
// On success APPROVEs with the scope the frame allows, otherwise reverts.
object "PQFrameValidator" {
    code {
        datacopy(0, dataoffset("runtime"), datasize("runtime"))
        return(0, datasize("runtime"))
    }
    object "runtime" {
        code {
            if iszero(eq(calldatasize(), 32)) { revert(0, 0) }
            let keyHash := calldataload(0)

            // SIGPARAM(0, 0x01) scheme must be ARBITRARY (0).
            if verbatim_2i_1o(hex"b4", 0, 0x01) { revert(0, 0) }
            // SIGPARAM(0, 0x03) signature length must be pk + sig.
            if iszero(eq(verbatim_2i_1o(hex"b4", 0, 0x03), 3732)) { revert(0, 0) }

            // Memory: pk (0..1312) || sigHash (1312..1344) || sig (1344..3764)
            // SIGDATACOPY(memOffset, dataOffset, length, sigIndex)
            verbatim_4i_0o(hex"b5", 0, 0, 1312, 0)
            // TXPARAM(0x08) canonical signature hash
            mstore(1312, verbatim_1i_1o(hex"b0", 0x08))
            verbatim_4i_0o(hex"b5", 1344, 1312, 2420, 0)

            if iszero(eq(keccak256(0, 1312), keyHash)) { revert(0, 0) }

            mstore(3776, 0)
            if iszero(staticcall(gas(), 0x12, 0, 3764, 3776, 32)) { revert(0, 0) }
            if iszero(eq(returndatasize(), 32)) { revert(0, 0) }
            if iszero(eq(mload(3776), 1)) { revert(0, 0) }

            // FRAMEPARAM(TXPARAM(0x0a) current frame, 0x06 approval scope)
            let scope := verbatim_2i_1o(hex"b3", verbatim_1i_1o(hex"b0", 0x0a), 0x06)
            // APPROVE(offset, length, scope)
            verbatim_3i_0o(hex"aa", 0, 0, scope)
        }
    }
}
