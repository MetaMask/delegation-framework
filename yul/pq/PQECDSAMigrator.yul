// PQECDSAMigrator: migrates an EIP-7702 delegated EOA to the PQ DeleGator's code with EIP-8298 SETCODEFROM,
// permanently disabling its ECDSA authority.
//
// Experimental. The EOA delegates to this contract in its type-4 upgrade transaction and calls itself with the
// hash of its post-quantum key. SETCODEFROM only runs from the account's own code, so this is the delegation
// target rather than a helper of the DeleGator. It stores the key hash in the DeleGator's ERC-7201 slot, then
// adopts the DeleGator's code. The account then holds regular code, so the protocol rejects its ECDSA transactions
// (EIP-3607) and EIP-7702 authorizations, and ecrecover no longer returns it (EIP-8151).
//
// Init code: PQECDSAMigrator || delegator (32 bytes), so the deployed code ends with the DeleGator address.
// Calldata: keyHash (32 bytes, nonzero). Only the account itself may call it. Returns 1, otherwise reverts.
object "PQECDSAMigrator" {
    code {
        let size := datasize("runtime")
        datacopy(0, dataoffset("runtime"), size)
        codecopy(size, sub(codesize(), 32), 32)
        return(0, add(size, 32))
    }
    object "runtime" {
        code {
            // A failed upgrade call leaves the delegation in place, so nobody else may claim the account.
            if iszero(eq(caller(), address())) { revert(0, 0) }
            if iszero(eq(calldatasize(), 32)) { revert(0, 0) }
            let keyHash := calldataload(0)
            if iszero(keyHash) { revert(0, 0) }

            // PQEIP7702StatelessDeleGator PQ_STORAGE_LOCATION
            sstore(0xe4b83957451a0922762215212fffaee705f04248e9638cd1beaea3ed9e55a300, keyHash)
            // PQKeyRegistered(bytes32 indexed keyHash)
            log2(0, 0, 0x62bce8e71328db241ade0ee7bbf084975cbcc055b85e95b70af75dc284ad1ef7, keyHash)

            codecopy(0, sub(codesize(), 32), 32)
            // SETCODEFROM(source), EIP-8298 opcode 0xa7
            if iszero(verbatim_1i_1o(hex"a7", mload(0))) { revert(0, 0) }
            // ECDSADisabled()
            log1(0, 0, 0x6fef67612d5048e2e454ef5e1550cc916356346f072fbbb5ea14ec351884a898)

            mstore(0, 1)
            return(0, 32)
        }
    }
}
