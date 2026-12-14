// PQVerifierAuthenticator: an EIP-8130 Keystore authenticator for a post-quantum signature checked by a verifier
// precompile.
//
// Experimental. For chains exposing the PQ verifiers as callable precompiles (the "base" PQ mode of the PoC geth): the
// verifier takes key || msg || proof and returns a 32-byte word, 1 if the signature is valid and 0 otherwise. Unlike
// PQClaimAuthenticator, the signature is part of the authenticator data, so it works in any transaction, e.g. EIP-8130
// Base Transactions. Reads no storage.
//
// Init code: PQVerifierAuthenticator || verifier (32 bytes) || pkLength (32 bytes), so the deployed code ends with them.
// - leanSPHINCS: verifier 0x81a3, pkLength 36, key = keccak256(pk), proof = pk || sig
// - ML-DSA-65: verifier 0x81a4, pkLength 1952, key = keccak256(pk), proof = pk || sig
// - SLH-DSA-SHA2-128s: verifier 0x81a5, pkLength 32, key = pk, proof = sig
// A 32-byte public key is the verifier key itself, any other is committed to by its keccak256 hash.
// Calldata: authenticate(bytes32 hash, bytes data), data = pk || sig. Returns the actor id keccak256(pk) if the verifier
// accepts the signature of hash, otherwise zero.
object "PQVerifierAuthenticator" {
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
            let len := calldataload(data)
            data := add(data, 32)

            codecopy(0, sub(codesize(), 64), 64)
            let verifier := mload(0)
            let pkLength := mload(32)

            let actorId := 0
            if gt(len, pkLength) {
                let pkHash := 0
                let inputLength := 0
                switch pkLength
                case 32 {
                    // key = pk, proof = sig
                    let pk := calldataload(data)
                    mstore(0, pk)
                    pkHash := keccak256(0, 32)
                    calldatacopy(64, add(data, 32), sub(len, 32))
                    inputLength := add(64, sub(len, 32))
                }
                default {
                    // key = keccak256(pk), proof = pk || sig
                    calldatacopy(64, data, len)
                    pkHash := keccak256(64, pkLength)
                    mstore(0, pkHash)
                    inputLength := add(64, len)
                }
                mstore(32, hash)

                if staticcall(gas(), verifier, 0, inputLength, 0, 32) {
                    if and(eq(returndatasize(), 32), eq(mload(0), 1)) { actorId := pkHash }
                }
            }

            mstore(0, actorId)
            return(0, 32)
        }
    }
}
