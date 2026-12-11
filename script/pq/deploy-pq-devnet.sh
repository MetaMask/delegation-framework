#!/usr/bin/env bash
# EXPERIMENTAL. Deploys the PQ EIP-7702 DeleGator to a local EIP-8141 devnet (bogota-devnet-1) through the
# deterministic CREATE2 deployer, with salt 0. Idempotent.
#
# Deploys the reference leanSPHINCS verifier (vendor/lean-sphincs), the EIP-8130 Keystore authenticators
# MLDSA44Authenticator, LeanSPHINCSAuthenticator and SLHDSAAuthenticator, PQFrameValidator
# (Yul, needs solc >= 0.8.33 for the osaka EVM), DelegationManager, PQEIP7702StatelessDeleGator, and PQECDSAMigrator
# (Yul), which adopts the DeleGator's code with SETCODEFROM. Deploys the canonical EIP-8130 Keystore first if it is
# missing (vendor/eip-8130). The EntryPoint is the canonical v0.7 address, which need not exist on the devnet.
#
# Needs Foundry and python3. Uses SOLC_YUL, else solc 0.8.33 from svm, else downloads it to cache/solc.
set -euo pipefail
cd "$(dirname "$0")/../.."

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

solc() {
  local dir platform
  for dir in "$HOME/Library/Application Support/svm" "$HOME/.svm" "${XDG_DATA_HOME:-$HOME/.local/share}/svm"; do
    [[ -x "$dir/0.8.33/solc-0.8.33" ]] && { echo "$dir/0.8.33/solc-0.8.33"; return; }
  done
  if [[ ! -x cache/solc/solc-0.8.33 ]]; then
    case "$(uname -s)-$(uname -m)" in
      Darwin-*) platform=macosx-amd64 ;;
      Linux-x86_64) platform=linux-amd64 ;;
      Linux-aarch64 | Linux-arm64) platform=linux-arm64 ;;
      *) echo "No solc 0.8.33 binary for this platform, set SOLC_YUL" >&2; exit 1 ;;
    esac
    mkdir -p cache/solc
    curl -fsSL -o cache/solc/solc-0.8.33 \
      "https://binaries.soliditylang.org/$platform/solc-$platform-v0.8.33+commit.64118f21"
    chmod +x cache/solc/solc-0.8.33
  fi
  echo "$PWD/cache/solc/solc-0.8.33"
}

SOLC_YUL=${SOLC_YUL:-$(solc)}

if [[ "$(cast code "$KEYSTORE" --rpc-url "$RPC")" == "0x" ]]; then
  cast send $DEPLOYER "$(tr -d '[:space:]' < vendor/eip-8130/Keystore.create2.hex)" --private-key "$KEY" --rpc-url "$RPC" >/dev/null
fi
[[ "$(cast keccak "$(cast code "$KEYSTORE" --rpc-url "$RPC")")" == 0x9437c029a953305cb75e1f0e3fbe9fb92a4115c4b6771406e8fc9bd309113b67 ]] ||
  { echo "EIP-8130 Keystore $KEYSTORE missing or unexpected" >&2; exit 1; }
echo "Keystore $KEYSTORE" >&2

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
