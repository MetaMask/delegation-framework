#!/usr/bin/env bash
# EXPERIMENTAL. Deploys the EIP-8130 contracts of the Base PQ devnet (the "base" PQ mode of the PoC geth, chain ID
# 84531337) through the deterministic CREATE2 deployer, with salt 0. Idempotent.
#
# Deploys the canonical EIP-8130 Keystore (vendor/eip-8130) if it is missing, the Keystore authenticators
# (yul/pq/PQVerifierAuthenticator.yul) for leanSPHINCS (verifier precompile 0x81a3), ML-DSA-65 (0x81a4) and
# SLH-DSA-SHA2-128s (0x81a5), DelegationManager and EIP7702StatelessDeleGator. The EntryPoint is the canonical v0.7
# address, which need not exist on the devnet. With OFFLINE=1, only prints the addresses, without a chain.
#
# PQ_ALGORITHMS (comma-separated, default leanSPHINCS,ML-DSA-65,SLH-DSA-SHA2-128s) selects the algorithms whose
# authenticators are deployed. Prints "<name> <address>" to stderr for each deployed contract only, and
# "Skipping <name>: ..." for the others.
#
# Needs Foundry and python3. Compiles the Yul with SOLC_YUL, else solc 0.8.33 from svm, else downloads it to cache/solc.
set -euo pipefail
cd "$(dirname "$0")/../.."

RPC=${RPC:-http://127.0.0.1:8546}
OFFLINE=${OFFLINE:-}
# Foundry test key 0, funded on the devnet.
KEY=${KEY:-0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80}
OWNER=$(cast wallet address "$KEY")
DEPLOYER=0x4e59b44847b379578588920ca78fbf26c0b4956c
SALT=0x0000000000000000000000000000000000000000000000000000000000000000
ENTRY_POINT=0x0000000071727De22E5E9d8BAf0edAc6f37da032
KEYSTORE=${KEYSTORE:-0x813012Bd8D971928475235BBac6F0488c4A100AC}
PQ_ALGORITHMS=${PQ_ALGORITHMS:-leanSPHINCS,ML-DSA-65,SLH-DSA-SHA2-128s}

deploy() {
  local name=$1 initCode=$2 address
  address=$(cast create2 --deployer $DEPLOYER --salt $SALT --init-code "$initCode" | awk '{print $NF}')
  if [[ -z "$OFFLINE" ]]; then
    if [[ "$(cast code "$address" --rpc-url "$RPC")" == "0x" ]]; then
      cast send $DEPLOYER "$SALT${initCode#0x}" --private-key "$KEY" --rpc-url "$RPC" >/dev/null
    fi
    [[ "$(cast code "$address" --rpc-url "$RPC")" != "0x" ]] || { echo "$name deployment failed" >&2; exit 1; }
  fi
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

if [[ -z "$OFFLINE" ]]; then
  if [[ "$(cast code "$KEYSTORE" --rpc-url "$RPC")" == "0x" ]]; then
    cast send $DEPLOYER "$(tr -d '[:space:]' < vendor/eip-8130/Keystore.create2.hex)" --private-key "$KEY" --rpc-url "$RPC" >/dev/null
  fi
  [[ "$(cast keccak "$(cast code "$KEYSTORE" --rpc-url "$RPC")")" == 0x9437c029a953305cb75e1f0e3fbe9fb92a4115c4b6771406e8fc9bd309113b67 ]] ||
    { echo "EIP-8130 Keystore $KEYSTORE missing or unexpected" >&2; exit 1; }
fi
echo "Keystore $KEYSTORE" >&2

forge build src/DelegationManager.sol src/EIP7702/EIP7702StatelessDeleGator.sol >/dev/null 2>&1

yul() {
  echo 0x$("$SOLC_YUL" --strict-assembly --evm-version osaka --optimize --bin "yul/pq/$1.yul" 2>/dev/null | tail -1)
}

# PQVerifierAuthenticator || verifier || pkLength
verifierAuthenticator() {
  echo "$(yul PQVerifierAuthenticator)$(cast abi-encode 'f(address,uint256)' "$1" "$2" | cut -c3-)"
}

# Deploys the authenticator of an algorithm if PQ_ALGORITHMS selects it.
authenticator() {
  local algorithm=$1 name=$2 verifier=$3 pkLength=$4
  if [[ ",$PQ_ALGORITHMS," != *",$algorithm,"* ]]; then
    echo "Skipping $name: $algorithm not in PQ_ALGORITHMS" >&2
    return
  fi
  deploy "$name" "$(verifierAuthenticator "$verifier" "$pkLength")" >/dev/null
}

authenticator leanSPHINCS LeanSPHINCSAuthenticator 0x00000000000000000000000000000000000081a3 36
authenticator ML-DSA-65 MLDSA65Authenticator 0x00000000000000000000000000000000000081a4 1952
authenticator SLH-DSA-SHA2-128s SLHDSAAuthenticator 0x00000000000000000000000000000000000081a5 32

MANAGER=$(deploy DelegationManager "$(bytecode DelegationManager)$(cast abi-encode 'f(address)' "$OWNER" | cut -c3-)")

deploy EIP7702StatelessDeleGator "$(bytecode EIP7702StatelessDeleGator)$(
  cast abi-encode 'f(address,address)' "$MANAGER" $ENTRY_POINT | cut -c3-)" >/dev/null
