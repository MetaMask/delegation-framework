// PQECDSADisabler: permanently disables the ECDSA authority of an EIP-7702 delegated EOA (EIP-7851).
//
// Experimental. DELEGATECALLed by PQEIP7702StatelessDeleGator, so SETSELFDELEGATE runs in the context of
// the account and rewrites its delegation indicator to 0xef0101 || delegate. Solidity cannot emit the
// opcode, hence this Yul helper. bogota-devnet-1 uses 0xb9 for SETSELFDELEGATE (the EIP leaves it TBD).
//
// Calldata: delegate (32 bytes, address in the low 160 bits). Returns 1 on success, otherwise reverts.
object "PQECDSADisabler" {
    code {
        datacopy(0, dataoffset("runtime"), datasize("runtime"))
        return(0, datasize("runtime"))
    }
    object "runtime" {
        code {
            if iszero(eq(calldatasize(), 32)) { revert(0, 0) }
            let success := verbatim_1i_1o(hex"b9", calldataload(0))
            if iszero(success) { revert(0, 0) }
            mstore(0, success)
            return(0, 32)
        }
    }
}
