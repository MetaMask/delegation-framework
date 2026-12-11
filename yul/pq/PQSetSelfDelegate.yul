// PQSetSelfDelegate: executes EIP-7851 SETSELFDELEGATE (0xa7) for the calling account.
//
// Experimental. DELEGATECALLed by PQEIP7702StatelessDeleGator, so SETSELFDELEGATE runs in the context of the account,
// as it is self-only. Solidity cannot emit it, hence this Yul helper. The account's delegation becomes the
// ECDSA-disabled 0xef0101 || delegate when the top-level frame ends. Halts unless the account holds a delegation
// indicator, so a direct call does nothing.
//
// Calldata: delegate (32 bytes), non-zero. Ends the call successfully with empty return data.
object "PQSetSelfDelegate" {
    code {
        datacopy(0, dataoffset("runtime"), datasize("runtime"))
        return(0, datasize("runtime"))
    }
    object "runtime" {
        code {
            if iszero(eq(calldatasize(), 32)) { revert(0, 0) }
            let delegate := calldataload(0)
            if iszero(delegate) { revert(0, 0) }
            if shr(160, delegate) { revert(0, 0) }
            // SETSELFDELEGATE(delegate)
            verbatim_1i_0o(hex"a7", delegate)
        }
    }
}
