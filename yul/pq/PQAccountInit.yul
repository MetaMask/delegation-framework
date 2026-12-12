// PQAccountInit: init code of a PQ DeleGator account, deployed through the deterministic CREATE2 deployer.
//
// Experimental. Replaces the EIP-8130 Keystore's createAccount, whose writes to the Keystore's storage the EIP-8141
// frame mempool rejects in a deploy frame. Writes the account's first Keystore record into the account's own storage,
// where the account reads it by DELEGATECALLing the Keystore code, with the same layout and values as createAccount
// with the key as its only initial actor, an unrestricted admin (scope 0, expiry 0, no policy):
// - _actors[actorId][account].config (Keystore slot 0) = authenticator
// - _accountState[account] (Keystore slot 1) = localSequence 1 (bit 64) | FLAG_REVOKE_DEFAULT_EOA (bit 128)
// Emits the Keystore's ActorAuthorized event for the actor from the account, as createAccount does from the Keystore,
// but not AccountCreated. Returns the ERC-1167 proxy to the DeleGator, the same code createAccount deploys. Reads no
// storage and calls nothing.
//
// Init code: PQAccountInit || delegator (32 bytes) || authenticator (32 bytes) || actorId (32 bytes).
object "PQAccountInit" {
    code {
        codecopy(0, sub(codesize(), 96), 96)
        let delegator := and(mload(0), 0xffffffffffffffffffffffffffffffffffffffff)
        let authenticator := and(mload(32), 0xffffffffffffffffffffffffffffffffffffffff)
        let actorId := mload(64)

        // keccak256(abi.encode(account, keccak256(abi.encode(actorId, 0))))
        mstore(0, actorId)
        mstore(32, 0)
        mstore(32, keccak256(0, 64))
        mstore(0, address())
        sstore(keccak256(0, 64), authenticator)

        // keccak256(abi.encode(account, 1))
        mstore(32, 1)
        sstore(keccak256(0, 64), or(shl(64, 1), shl(128, 1)))

        // ActorAuthorized(address indexed account, bytes32 indexed actorId, bytes actorData), actorData =
        // authenticator (20 bytes) || expiry (6 bytes, 0) || scope (2 bytes, 0) || reserved (4 bytes, 0)
        mstore(0, 32)
        mstore(32, 32)
        mstore(64, shl(96, authenticator))
        log3(0, 96, 0x7427678b205ea26cd22254b5ebdc924c4bf6f9bb78e436872e49599e97963559, address(), actorId)

        // 0x363d3d373d3d3d363d73 || delegator || 0x5af43d82803e903d91602b57fd5bf3
        mstore(0, shl(176, 0x363d3d373d3d3d363d73))
        mstore(10, shl(96, delegator))
        mstore(30, shl(136, 0x5af43d82803e903d91602b57fd5bf3))
        return(0, 45)
    }
}
