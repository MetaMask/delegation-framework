// PQFrameValidator: validates an EIP-8141 frame transaction signed with leanSPHINCS (bogota-devnet-1).
//
// Experimental. DELEGATECALLed by PQEIP7702StatelessDeleGator from a VERIFY frame, so APPROVE runs
// in the context of the account. Solidity cannot emit the EIP-8141 opcodes, hence this Yul helper.
//
// Calldata: keyHash (32 bytes), the registered keccak256 of the leanSPHINCS public key.
// Signature entry 0 must be an ARBITRARY entry holding pk (32) || sig (7740), with a valid
// signature over the canonical signature hash, checked by the leanSPHINCS precompile at 0x13.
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
            if iszero(eq(verbatim_2i_1o(hex"b4", 0, 0x03), 7772)) { revert(0, 0) }

            // Memory: pk (0..32) || sigHash (32..64) || sig (64..7804)
            // SIGDATACOPY(memOffset, dataOffset, length, sigIndex)
            verbatim_4i_0o(hex"b5", 0, 0, 32, 0)
            // TXPARAM(0x08) canonical signature hash
            mstore(32, verbatim_1i_1o(hex"b0", 0x08))
            verbatim_4i_0o(hex"b5", 64, 32, 7740, 0)

            if iszero(eq(keccak256(0, 32), keyHash)) { revert(0, 0) }

            mstore(7808, 0)
            if iszero(staticcall(gas(), 0x13, 0, 7804, 7808, 32)) { revert(0, 0) }
            if iszero(eq(returndatasize(), 32)) { revert(0, 0) }
            if iszero(eq(mload(7808), 1)) { revert(0, 0) }

            // FRAMEPARAM(TXPARAM(0x0a) current frame, 0x06 approval scope)
            let scope := verbatim_2i_1o(hex"b3", verbatim_1i_1o(hex"b0", 0x0a), 0x06)
            // APPROVE(offset, length, scope)
            verbatim_3i_0o(hex"aa", 0, 0, scope)
        }
    }
}
