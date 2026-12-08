// PQFrameValidator: validates an EIP-8141 frame transaction signed with a post-quantum key (bogota-devnet-1).
//
// Experimental. DELEGATECALLed by PQEIP7702StatelessDeleGator from a VERIFY frame, so APPROVE runs
// in the context of the account. Solidity cannot emit the EIP-8141 opcodes, hence this Yul helper.
//
// Calldata: algorithm (32 bytes) || keyHash (32 bytes), the account's registered algorithm and keccak256 of
// its public key. Signature entry 0 must be an ARBITRARY entry holding pk || sig, with a valid signature over
// the canonical signature hash, checked by the algorithm's devnet precompile:
//   1: ML-DSA-44,   pk 1312 bytes, sig 2420 bytes, precompile 0x12
//   2: leanSPHINCS, pk 32 bytes,   sig 7740 bytes, precompile 0x13
// On success APPROVEs with the scope the frame allows, otherwise reverts.
object "PQFrameValidator" {
    code {
        datacopy(0, dataoffset("runtime"), datasize("runtime"))
        return(0, datasize("runtime"))
    }
    object "runtime" {
        code {
            if iszero(eq(calldatasize(), 64)) { revert(0, 0) }
            let algorithm := calldataload(0)
            let keyHash := calldataload(32)

            let pkLen, sigLen, precompile
            switch algorithm
            case 1 { pkLen := 1312 sigLen := 2420 precompile := 0x12 }
            case 2 { pkLen := 32 sigLen := 7740 precompile := 0x13 }
            default { revert(0, 0) }

            // SIGPARAM(0, 0x01) scheme must be ARBITRARY (0).
            if verbatim_2i_1o(hex"b4", 0, 0x01) { revert(0, 0) }
            // SIGPARAM(0, 0x03) signature length must be pk + sig.
            if iszero(eq(verbatim_2i_1o(hex"b4", 0, 0x03), add(pkLen, sigLen))) { revert(0, 0) }

            // Memory: pk || sigHash (32) || sig
            // SIGDATACOPY(memOffset, dataOffset, length, sigIndex)
            verbatim_4i_0o(hex"b5", 0, 0, pkLen, 0)
            // TXPARAM(0x08) canonical signature hash
            mstore(pkLen, verbatim_1i_1o(hex"b0", 0x08))
            verbatim_4i_0o(hex"b5", add(pkLen, 32), pkLen, sigLen, 0)

            if iszero(eq(keccak256(0, pkLen), keyHash)) { revert(0, 0) }

            let out := 8192
            mstore(out, 0)
            if iszero(staticcall(gas(), precompile, 0, add(add(pkLen, 32), sigLen), out, 32)) { revert(0, 0) }
            if iszero(eq(returndatasize(), 32)) { revert(0, 0) }
            if iszero(eq(mload(out), 1)) { revert(0, 0) }

            // FRAMEPARAM(TXPARAM(0x0a) current frame, 0x06 approval scope)
            let scope := verbatim_2i_1o(hex"b3", verbatim_1i_1o(hex"b0", 0x0a), 0x06)
            // APPROVE(offset, length, scope)
            verbatim_3i_0o(hex"aa", 0, 0, scope)
        }
    }
}
