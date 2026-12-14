#!/usr/bin/env bash
# EXPERIMENTAL. Deploys the PQ EIP-7702 DeleGator to a local EIP-8141 devnet (hegota-devnet-0 based PoC) through the
# deterministic CREATE2 deployer, with salt 0. Idempotent.
#
# Deploys the EIP-8130 Keystore claim authenticators (yul/pq/PQClaimAuthenticator.yul) for leanSPHINCS (verifier
# 0x81a3), ML-DSA-65 (0x81a4) and SLH-DSA-SHA2-128s (0x81a5), the Yul helpers PQFrameValidator and PQSetSelfDelegate
# (EIP-7851 SETSELFDELEGATE), DelegationManager and PQEIP7702StatelessDeleGator. Deploys the canonical EIP-8130 Keystore
# first if it is missing (vendor/eip-8130). The EntryPoint is the canonical v0.7 address, which need not exist on the
# devnet. With OFFLINE=1, only prints the addresses, without a chain.
#
# PQ_ALGORITHMS (comma-separated, default leanSPHINCS,ML-DSA-65,SLH-DSA-SHA2-128s) selects the algorithms whose
# authenticators are deployed, e.g. leanSPHINCS alone for a devnet whose geth lacks the other protocol verifiers. Prints
# "<name> <address>" to stderr for each deployed contract only, and "Skipping <name>: ..." for the others.
#
# PQ accounts are not deployed here: wallets deploy them through the deterministic deployer with the PQAccountInit init
# code (yul/pq/PQAccountInit.yul), which must match PQAccountInitCode.TEMPLATE; this script checks that it does.
#
# Needs Foundry and python3. Compiles the Yul with SOLC_YUL, else solc 0.8.33 from svm, else downloads it to cache/solc.
set -euo pipefail
cd "$(dirname "$0")/../.."

RPC=${RPC:-http://127.0.0.1:8545}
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

forge build src/DelegationManager.sol src/EIP7702/pq/PQEIP7702StatelessDeleGator.sol >/dev/null 2>&1

yul() {
  echo 0x$("$SOLC_YUL" --strict-assembly --evm-version osaka --optimize --bin "yul/pq/$1.yul" 2>/dev/null | tail -1)
}

# PQClaimAuthenticator || verifier || hashKey
claimAuthenticator() {
  echo "$(yul PQClaimAuthenticator)$(cast abi-encode 'f(address,bool)' "$1" "$2" | cut -c3-)"
}

# Deploys the authenticator of an algorithm if PQ_ALGORITHMS selects it.
authenticator() {
  local algorithm=$1 name=$2 verifier=$3 hashKey=$4
  if [[ ",$PQ_ALGORITHMS," != *",$algorithm,"* ]]; then
    echo "Skipping $name: $algorithm not in PQ_ALGORITHMS" >&2
    return
  fi
  deploy "$name" "$(claimAuthenticator "$verifier" "$hashKey")" >/dev/null
}

authenticator leanSPHINCS LeanSPHINCSAuthenticator 0x00000000000000000000000000000000000081a3 false
authenticator ML-DSA-65 MLDSA65Authenticator 0x00000000000000000000000000000000000081a4 false
authenticator SLH-DSA-SHA2-128s SLHDSAAuthenticator 0x00000000000000000000000000000000000081a5 true

VALIDATOR=$(deploy PQFrameValidator "$(yul PQFrameValidator)")
SET_SELF_DELEGATE=$(deploy PQSetSelfDelegate "$(yul PQSetSelfDelegate)")

MANAGER=$(deploy DelegationManager "$(bytecode DelegationManager)$(cast abi-encode 'f(address)' "$OWNER" | cut -c3-)")

deploy PQEIP7702StatelessDeleGator "$(bytecode PQEIP7702StatelessDeleGator)$(
  cast abi-encode 'f(address,address,address,address,address)' "$MANAGER" $ENTRY_POINT "$VALIDATOR" "$SET_SELF_DELEGATE" \
    "$KEYSTORE" | cut -c3-)" >/dev/null

ACCOUNT_INIT=$(yul PQAccountInit)
[[ "$(grep -o 'hex"[0-9a-f]*"' src/EIP7702/pq/PQAccountInitCode.sol | head -1)" == "hex\"${ACCOUNT_INIT#0x}\"" ]] ||
  { echo "PQAccountInitCode.TEMPLATE does not match yul/pq/PQAccountInit.yul ($ACCOUNT_INIT)" >&2; exit 1; }
echo "PQAccountInit template: $ACCOUNT_INIT" >&2
