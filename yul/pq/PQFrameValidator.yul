// PQFrameValidator: validates an EIP-8141 frame transaction with the EIP-8130 Keystore (bogota-devnet-1).
//
// Experimental. DELEGATECALLed by PQEIP7702StatelessDeleGator from a VERIFY frame, so APPROVE runs
// in the context of the account. Solidity cannot emit the EIP-8141 opcodes, hence this Yul helper.
//
// Calldata: keystore (32 bytes), the canonical EIP-8130 Keystore. Signature entry 0 must be an ARBITRARY entry holding
// authenticator (20 bytes) || data, e.g. a post-quantum authenticator with pk || sig. The Keystore's
// authenticateActor(account, sigHash, entry) must authenticate an actor of the account other than its own ECDSA key,
// which has the native SECP256K1 scheme and may be disabled. An admin actor (scope 0) may approve anything; otherwise
// execution approval needs OPERATOR (0x01) and payment approval SELF_PAYER (0x02). On success APPROVEs with the scope
// the frame allows, otherwise reverts.
object "PQFrameValidator" {
    code {
        datacopy(0, dataoffset("runtime"), datasize("runtime"))
        return(0, datasize("runtime"))
    }
    object "runtime" {
        code {
            if iszero(eq(calldatasize(), 32)) { revert(0, 0) }
            let keystore := calldataload(0)

            // SIGPARAM(0, 0x01) scheme must be ARBITRARY (0).
            if verbatim_2i_1o(hex"b4", 0, 0x01) { revert(0, 0) }
            // SIGPARAM(0, 0x03) signature length
            let len := verbatim_2i_1o(hex"b4", 0, 0x03)
            if lt(len, 20) { revert(0, 0) }

            // authenticateActor(address account, bytes32 hash, bytes auth)
            mstore(0, shl(224, 0x92a5497a))
            mstore(4, address())
            // TXPARAM(0x08) canonical signature hash
            mstore(36, verbatim_1i_1o(hex"b0", 0x08))
            mstore(68, 0x60)
            mstore(100, len)
            // SIGDATACOPY(memOffset, dataOffset, length, sigIndex)
            verbatim_4i_0o(hex"b5", 132, 0, len, 0)

            if iszero(staticcall(gas(), keystore, 0, add(132, len), 0, 64)) { revert(0, 0) }
            if iszero(eq(returndatasize(), 64)) { revert(0, 0) }
            if eq(mload(0), address()) { revert(0, 0) }
            let actorScope := mload(32)

            // FRAMEPARAM(TXPARAM(0x0a) current frame, 0x06 approval scope)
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
