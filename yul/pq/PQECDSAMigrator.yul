// PQECDSAMigrator: migrates an EIP-7702 delegated EOA to the PQ DeleGator's code with EIP-8298 SETCODEFROM,
// permanently disabling its ECDSA authority.
//
// Experimental. The EOA delegates to this contract in its type-4 upgrade transaction and calls itself with its
// post-quantum algorithm, public key, and the key's signature of the DeleGator's registration message (proof of
// possession), verified with the algorithm's devnet precompile so a key the account cannot use is never registered.
// SETCODEFROM only runs from the account's own code, so this is the delegation target rather than a helper of the
// DeleGator. It stores the algorithm and key hash in the DeleGator's ERC-7201 slots, then
// adopts the DeleGator's code. The account then holds regular code, so the protocol rejects its ECDSA transactions
// (EIP-3607) and EIP-7702 authorizations, and ecrecover no longer returns it (EIP-8151).
//
// Init code: PQECDSAMigrator || delegator (32 bytes), so the deployed code ends with the DeleGator address.
// Calldata: registerPQKeyAndDisableECDSA(uint8 algorithm, bytes publicKey, bytes signature), with algorithm
// 1 (ML-DSA-44) or 2 (leanSPHINCS), and a signature by the key of
// keccak256(abi.encode(PQ_KEY_REGISTRATION_TYPEHASH, chainId, account, algorithm, keccak256(publicKey))), as in
// PQEIP7702StatelessDeleGator.getPQKeyRegistrationHash. Only the account itself may call it. Returns 1, otherwise
// reverts.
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
            // registerPQKeyAndDisableECDSA(uint8,bytes,bytes)
            if iszero(eq(shr(224, calldataload(0)), 0x5cce31a6)) { revert(0, 0) }
            let algorithm := calldataload(4)
            if or(iszero(algorithm), gt(algorithm, 2)) { revert(0, 0) }

            if or(gt(calldataload(36), 0xffff), gt(calldataload(68), 0xffff)) { revert(0, 0) }
            let pkStart := add(add(4, calldataload(36)), 32)
            let pkLen := calldataload(sub(pkStart, 32))
            let sigStart := add(add(4, calldataload(68)), 32)
            let sigLen := calldataload(sub(sigStart, 32))
            if or(gt(pkLen, 0xffff), gt(sigLen, 0xffff)) { revert(0, 0) }
            if gt(add(pkStart, pkLen), calldatasize()) { revert(0, 0) }
            if gt(add(sigStart, sigLen), calldatasize()) { revert(0, 0) }

            // Memory: pk || registration hash (32) || sig, then scratch
            calldatacopy(0, pkStart, pkLen)
            let keyHash := keccak256(0, pkLen)
            let input := add(add(pkLen, 32), sigLen)
            calldatacopy(add(pkLen, 32), sigStart, sigLen)
            let scratch := add(input, 32)
            // PQ_KEY_REGISTRATION_TYPEHASH
            mstore(scratch, 0x77357a85302826515b0f895044e2d8d65a71c25c035fbf5bcc6ce9f98d24e257)
            mstore(add(scratch, 32), chainid())
            mstore(add(scratch, 64), address())
            mstore(add(scratch, 96), algorithm)
            mstore(add(scratch, 128), keyHash)
            mstore(pkLen, keccak256(scratch, 160))

            // The algorithm's devnet precompile, 0x12 (ML-DSA-44) or 0x13 (leanSPHINCS), returns 1 if valid.
            mstore(scratch, 0)
            if iszero(staticcall(gas(), add(0x11, algorithm), 0, input, scratch, 32)) { revert(0, 0) }
            if iszero(eq(returndatasize(), 32)) { revert(0, 0) }
            if iszero(eq(mload(scratch), 1)) { revert(0, 0) }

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
