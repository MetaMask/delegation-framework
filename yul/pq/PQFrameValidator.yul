// PQFrameValidator: validates an EIP-8141 frame transaction of a PQ DeleGator account with the EIP-8130 Keystore.
//
// Experimental. DELEGATECALLed by PQEIP7702StatelessDeleGator from a VERIFY frame, so APPROVE runs in the context of
// the account. Solidity cannot emit the EIP-8141 opcodes, hence this Yul helper.
//
// Calldata: keystore (32 bytes) || authenticator (20 bytes) || key (32 bytes), the canonical EIP-8130 Keystore followed
// by the VERIFY frame data after the validateFrame() selector. The signature itself is in a proof frame, which the
// authenticator checks with HASCLAIM. The Keystore code is DELEGATECALLed, so the account keeps its Keystore records in
// its own storage, the only storage the frame mempool allows in the validation prefix. Its
// authenticateActor(account, sigHash, authenticator || key), with the account itself, must authenticate an actor of the
// account other than its own ECDSA key. An admin actor (scope 0) may approve anything; otherwise execution approval needs OPERATOR (0x01) and payment approval SELF_PAYER (0x02). There is no ECDSA path.
// On success APPROVEs with the scope the frame allows, otherwise reverts.
object "PQFrameValidator" {
    code {
        datacopy(0, dataoffset("runtime"), datasize("runtime"))
        return(0, datasize("runtime"))
    }
    object "runtime" {
        code {
            if iszero(eq(calldatasize(), 84)) { revert(0, 0) }
            let keystore := calldataload(0)

            // authenticateActor(address account, bytes32 hash, bytes auth)
            mstore(0, shl(224, 0x92a5497a))
            mstore(4, address())
            // TXPARAM(0x08) canonical signature hash
            mstore(36, verbatim_1i_1o(hex"b0", 0x08))
            mstore(68, 0x60)
            mstore(100, 52)
            calldatacopy(132, 32, 52)

            if iszero(delegatecall(gas(), keystore, 0, 184, 0, 64)) { revert(0, 0) }
            if iszero(eq(returndatasize(), 64)) { revert(0, 0) }
            if eq(mload(0), address()) { revert(0, 0) }
            let actorScope := mload(32)

            // FRAMEPARAM(0x06 allowed scope, TXPARAM(0x0a) current frame)
            let scope := verbatim_2i_1o(hex"b3", verbatim_1i_1o(hex"b0", 0x0a), 0x06)
            if actorScope {
                if and(and(scope, 2), iszero(and(actorScope, 1))) { revert(0, 0) }
                if and(and(scope, 1), iszero(and(actorScope, 2))) { revert(0, 0) }
            }
            // APPROVE(offset, length, scope)
            verbatim_3i_0o(hex"aa", 0, 0, scope)
        }
    }
}
