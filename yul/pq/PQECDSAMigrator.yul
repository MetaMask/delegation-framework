// PQECDSAMigrator: migrates an EIP-7702 delegated EOA to the PQ DeleGator's code with EIP-8298 SETCODEFROM,
// permanently disabling its ECDSA authority.
//
// Experimental. The EOA delegates to this contract in its type-4 upgrade transaction and calls itself with its
// post-quantum algorithm and key hash. SETCODEFROM only runs from the account's own code, so this is the delegation
// target rather than a helper of the DeleGator. It stores both in the DeleGator's ERC-7201 slots, then
// adopts the DeleGator's code. The account then holds regular code, so the protocol rejects its ECDSA transactions
// (EIP-3607) and EIP-7702 authorizations, and ecrecover no longer returns it (EIP-8151).
//
// Init code: PQECDSAMigrator || delegator (32 bytes), so the deployed code ends with the DeleGator address.
// Calldata: registerPQKeyAndDisableECDSA(uint8 algorithm, bytes32 keyHash), with algorithm 1 (ML-DSA-44) or
// 2 (leanSPHINCS) and a nonzero keyHash. Only the account itself may call it. Returns 1, otherwise reverts.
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
            if iszero(eq(calldatasize(), 68)) { revert(0, 0) }
            // registerPQKeyAndDisableECDSA(uint8,bytes32)
            if iszero(eq(shr(224, calldataload(0)), 0x1ad5b78a)) { revert(0, 0) }
            let algorithm := calldataload(4)
            let keyHash := calldataload(36)
            if or(iszero(algorithm), gt(algorithm, 2)) { revert(0, 0) }
            if iszero(keyHash) { revert(0, 0) }

            // PQEIP7702StatelessDeleGator PQ_STORAGE_LOCATION, followed by the algorithm
            sstore(0xe4b83957451a0922762215212fffaee705f04248e9638cd1beaea3ed9e55a300, keyHash)
            sstore(0xe4b83957451a0922762215212fffaee705f04248e9638cd1beaea3ed9e55a301, algorithm)
            // PQKeyRegistered(uint8 indexed algorithm, bytes32 indexed keyHash)
            log3(0, 0, 0x2450a647ae2829f3e4424bcb9cdb98c28916266228679537a709639790247e65, algorithm, keyHash)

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
