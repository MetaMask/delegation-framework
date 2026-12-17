// PQLeanAccountInit: init code of a PQ Lean DeleGator account, deployed through the deterministic CREATE2 deployer.
//
// Experimental. Writes the account's first lean-account signer into its own storage, as PQLeanDeleGator's
// lean-account layout holds it (ERC-7201 namespace leanaccount.storage.LeanAccount), with a key of 32 bytes or more:
// - signers.length (ROOT) = 1
// - signers[0].verifier (keccak256(ROOT)) = verifier
// - signers[0].key (keccak256(ROOT) + 1) = the long-form length, key length * 2 + 1, with the key's words from
//   keccak256 of that slot, the last one zero-padded
// Emits lean-account's SignerAdded event for it from the account. Returns an ERC-1167 proxy to the DeleGator. Reads
// no storage and calls nothing.
//
// Init code: PQLeanAccountInit || delegator (32 bytes) || verifier (32 bytes) || key length (32 bytes) || key.
object "PQLeanAccountInit" {
    code {
        let base := datasize("PQLeanAccountInit")
        codecopy(0, base, 96)
        let delegator := and(mload(0), 0xffffffffffffffffffffffffffffffffffffffff)
        let verifier := and(mload(32), 0xffffffffffffffffffffffffffffffffffffffff)
        let length := mload(64)
        if or(lt(length, 32), iszero(eq(codesize(), add(add(base, 96), length)))) { revert(0, 0) }

        let root := 0x5c08e982f7811d8b28e0836222868ad6f68ac86c2eb628c4952fc30085a29b00
        sstore(root, 1)
        // keccak256(root)
        let element := 0x9f52c2353adb3437ca290773d52fb58f00869183c634f2e509f98adc3dc9db20
        sstore(element, verifier)
        let keySlot := add(element, 1)
        sstore(keySlot, add(mul(length, 2), 1))
        mstore(0, keySlot)
        let dataSlot := keccak256(0, 32)

        // abi.encode(key) for SignerAdded(address indexed verifier, bytes key): offset, length, zero-padded key
        mstore(0, 32)
        mstore(32, length)
        let words := div(add(length, 31), 32)
        mstore(add(64, mul(sub(words, 1), 32)), 0)
        codecopy(64, add(base, 96), length)
        for { let i := 0 } lt(i, words) { i := add(i, 1) } {
            sstore(add(dataSlot, i), mload(add(64, mul(i, 32))))
        }
        log2(0, add(64, mul(words, 32)), 0xd18aba3fddeecdc42561f261442590a5d090a047ee658eefe7ad6f52094db3c1, verifier)

        // 0x363d3d373d3d3d363d73 || delegator || 0x5af43d82803e903d91602b57fd5bf3
        mstore(0, shl(176, 0x363d3d373d3d3d363d73))
        mstore(10, shl(96, delegator))
        mstore(30, shl(136, 0x5af43d82803e903d91602b57fd5bf3))
        return(0, 45)
    }
}
