// PQECDSAMigrator: migrates an EIP-7702 delegated EOA to the PQ DeleGator's code with EIP-8298 SETCODEFROM,
// permanently disabling its ECDSA authority.
//
// Experimental. The EOA delegates to this contract in its type-4 upgrade transaction and calls itself with an
// EIP-8130 Keystore applySignedAccountChanges call for itself, signed by its ECDSA key, which authorizes its
// post-quantum actor and should revoke its own ECDSA actor. SETCODEFROM only runs from the account's own code, so this
// is the delegation target rather than a helper of the DeleGator. It forwards the call to the Keystore, then adopts
// the DeleGator's code. The account then holds regular code, so the protocol rejects its ECDSA transactions
// (EIP-3607) and EIP-7702 authorizations, and ecrecover no longer returns it (EIP-8151).
//
// Init code: PQECDSAMigrator || keystore (32 bytes) || delegator (32 bytes), so the deployed code ends with the
// Keystore and DeleGator addresses.
// Calldata: applySignedAccountChanges(address account, SignedAccountChanges batch), with the account itself. Only the
// account itself may call it. Returns 1, otherwise reverts.
object "PQECDSAMigrator" {
    code {
        let size := datasize("runtime")
        datacopy(0, dataoffset("runtime"), size)
        codecopy(size, sub(codesize(), 64), 64)
        return(0, add(size, 64))
    }
    object "runtime" {
        code {
            // A failed upgrade call leaves the delegation in place, so nobody else may claim the account.
            if iszero(eq(caller(), address())) { revert(0, 0) }
            // applySignedAccountChanges(address,(uint8,uint64,(uint8,bytes)[],bytes))
            if iszero(eq(shr(224, calldataload(0)), 0x20c4a62c)) { revert(0, 0) }
            if iszero(eq(calldataload(4), address())) { revert(0, 0) }

            codecopy(0, sub(codesize(), 64), 64)
            let keystore := mload(0)
            let delegator := mload(32)

            calldatacopy(0, 0, calldatasize())
            if iszero(call(gas(), keystore, 0, 0, calldatasize(), 0, 0)) {
                returndatacopy(0, 0, returndatasize())
                revert(0, returndatasize())
            }

            // SETCODEFROM(source), EIP-8298 opcode 0xa7
            if iszero(verbatim_1i_1o(hex"a7", delegator)) { revert(0, 0) }
            // ECDSADisabled()
            log1(0, 0, 0x6fef67612d5048e2e454ef5e1550cc916356346f072fbbb5ea14ec351884a898)

            mstore(0, 1)
            return(0, 32)
        }
    }
}
