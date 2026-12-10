#!/bin/zsh
# EXPERIMENTAL. Deploys the PQ EIP-7702 DeleGator to a local EIP-8141 devnet (bogota-devnet-1) through the
# deterministic CREATE2 deployer, with salt 0. Idempotent.
#
# Deploys the reference leanSPHINCS verifier (vendor/lean-sphincs), the EIP-8130 Keystore authenticators
# MLDSA44Authenticator, LeanSPHINCSAuthenticator and SLHDSAAuthenticator, PQFrameValidator
# (Yul, needs solc >= 0.8.33 for the osaka EVM), DelegationManager, PQEIP7702StatelessDeleGator, and PQECDSAMigrator
# (Yul), which adopts the DeleGator's code with SETCODEFROM. The canonical EIP-8130 Keystore must already be deployed. The EntryPoint is the canonical v0.7 address, which need not exist on the devnet.
set -euo pipefail
cd "$(dirname "$0")/../.."

SOLC_YUL=${SOLC_YUL:-"$HOME/Library/Application Support/svm/0.8.33/solc-0.8.33"}
RPC=${RPC:-http://127.0.0.1:8545}
# Foundry test key 0, funded on the devnet.
KEY=${KEY:-0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80}
OWNER=$(cast wallet address "$KEY")
DEPLOYER=0x4e59b44847b379578588920ca78fbf26c0b4956c
SALT=0x0000000000000000000000000000000000000000000000000000000000000000
ENTRY_POINT=0x0000000071727De22E5E9d8BAf0edAc6f37da032
KEYSTORE=${KEYSTORE:-0x813012Bd8D971928475235BBac6F0488c4A100AC}

deploy() {
  local name=$1 initCode=$2 address
  address=$(cast create2 --deployer $DEPLOYER --salt $SALT --init-code "$initCode" | awk '{print $NF}')
  if [[ "$(cast code "$address" --rpc-url "$RPC")" == "0x" ]]; then
    cast send $DEPLOYER "$SALT${initCode#0x}" --private-key "$KEY" --rpc-url "$RPC" >/dev/null
  fi
  [[ "$(cast code "$address" --rpc-url "$RPC")" != "0x" ]] || { echo "$name deployment failed" >&2; exit 1; }
  echo "$name $address" >&2
  echo "$address"
}

bytecode() {
  python3 -c "import json,sys;print(json.load(open(sys.argv[1]))['bytecode']['object'])" "out/$1.sol/$1.json"
}

[[ "$(cast code "$KEYSTORE" --rpc-url "$RPC")" != "0x" ]] || { echo "EIP-8130 Keystore $KEYSTORE not deployed" >&2; exit 1; }

forge build src/DelegationManager.sol src/EIP7702/pq/PQEIP7702StatelessDeleGator.sol src/EIP7702/pq/MLDSA44Authenticator.sol \
  src/EIP7702/pq/LeanSPHINCSAuthenticator.sol src/EIP7702/pq/SLHDSAAuthenticator.sol >/dev/null 2>&1

yul() {
  echo 0x$("$SOLC_YUL" --strict-assembly --evm-version osaka --optimize --bin "yul/pq/$1.yul" 2>/dev/null | tail -1)
}

# The settings of the reference repository (lean-sphincs evm/foundry.toml)
leanSphincs() {
  echo 0x$("$SOLC_YUL" --via-ir --optimize --optimize-runs 1000000 --evm-version cancun --bin \
    vendor/lean-sphincs/LeanSphincs.sol 2>/dev/null | tail -1)
}

deploy MLDSA44Authenticator "$(bytecode MLDSA44Authenticator)" >/dev/null
LEAN_SPHINCS=$(deploy LeanSphincs "$(leanSphincs)")
deploy LeanSPHINCSAuthenticator "$(bytecode LeanSPHINCSAuthenticator)$(cast abi-encode 'f(address)' "$LEAN_SPHINCS" | cut -c3-)" >/dev/null
deploy SLHDSAAuthenticator "$(bytecode SLHDSAAuthenticator)" >/dev/null

VALIDATOR=$(deploy PQFrameValidator "$(yul PQFrameValidator)")

MANAGER=$(deploy DelegationManager "$(bytecode DelegationManager)$(cast abi-encode 'f(address)' "$OWNER" | cut -c3-)")

DELEGATOR=$(deploy PQEIP7702StatelessDeleGator "$(bytecode PQEIP7702StatelessDeleGator)$(
  cast abi-encode 'f(address,address,address,address)' "$MANAGER" $ENTRY_POINT "$VALIDATOR" "$KEYSTORE" | cut -c3-)")

MIGRATOR=$(deploy PQECDSAMigrator "$(yul PQECDSAMigrator)$(cast abi-encode 'f(address,address)' "$KEYSTORE" "$DELEGATOR" | cut -c3-)")
