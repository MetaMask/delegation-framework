// PQClaimAuthenticator: an EIP-8130 Keystore authenticator for a post-quantum signature proven by an EIP-8141 proof
// frame of a protocol verifier.
//
// Experimental. Solidity cannot emit HASCLAIM (0xb4), hence this Yul object. The signature is not part of the
// authenticator data: the transaction carries it in a proof frame of the verifier, which the protocol checks before any
// other frame executes. Only works inside frame transactions, as HASCLAIM halts elsewhere. Reads no storage.
//
// Init code: PQClaimAuthenticator || verifier (32 bytes) || hashKey (32 bytes), so the deployed code ends with them.
// - leanSPHINCS: verifier 0x81a3, key = keccak256(pk), hashKey 0
// - ML-DSA-65: verifier 0x81a4, key = keccak256(pk), hashKey 0
// - SLH-DSA-SHA2-128s: verifier 0x81a5, key = pk, hashKey 1
// Calldata: authenticate(bytes32 hash, bytes data), data = the 32-byte claim key. Returns the actor id, keccak256(key)
// if hashKey is set and otherwise the key itself, if HASCLAIM(verifier, key, hash) holds, otherwise zero.
object "PQClaimAuthenticator" {
    code {
        let size := datasize("runtime")
        datacopy(0, dataoffset("runtime"), size)
        codecopy(size, sub(codesize(), 64), 64)
        return(0, add(size, 64))
    }
    object "runtime" {
        code {
            // authenticate(bytes32,bytes)
            if iszero(eq(shr(224, calldataload(0)), 0x30ba1adf)) { revert(0, 0) }
            let hash := calldataload(4)
            let data := add(4, calldataload(36))

            let actorId := 0
            if eq(calldataload(data), 32) {
                let key := calldataload(add(data, 32))
                codecopy(0, sub(codesize(), 64), 64)
                let verifier := mload(0)
                let hashKey := mload(32)

                // HASCLAIM(verifier, key, msg)
                if verbatim_3i_1o(hex"b4", verifier, key, hash) {
                    actorId := key
                    if hashKey {
                        mstore(0, key)
                        actorId := keccak256(0, 32)
                    }
                }
            }

            mstore(0, actorId)
            return(0, 32)
        }
    }
}
