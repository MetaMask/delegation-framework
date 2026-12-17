#!/usr/bin/env bash
# EXPERIMENTAL. Deploys the PQ Lean DeleGator contracts through the deterministic CREATE2 deployer, with salt 0, so they
# have the same addresses on every chain: the EIP-8141 frame devnet, the Base PQ devnet and Hegota. Idempotent.
#
# Deploys lean-account's FrameHelper and its default verifiers at their official addresses: EcdsaVerifier, the EVM
# leanSPHINCS verifier LeanSphincs and LeanSphincsVerifier on it (protocol verifier 0x81a3), from the init code of
# lean-account@352f169 built with its own compiler settings (script/pq/lean-account-verifiers.json), as deployed on
# hegota-devnet-0. Then a PQPrecompileVerifier for ML-DSA-65 (callable precompile 0x91a4,
# protocol verifier 0x81a4) and SLH-DSA-SHA2-128s (0x91a5, 0x81a5), DelegationManager and PQLeanDeleGator. The EntryPoint is the canonical v0.7 address, which need not exist. With OFFLINE=1, only prints
# the addresses, without a chain. Prints "<name> <address>" to stderr for each contract.
#
# PQ accounts are not deployed here: wallets deploy them through the deterministic deployer with the PQLeanAccountInit
# init code (yul/pq/PQLeanAccountInit.yul), which must match PQLeanAccountInitCode.TEMPLATE; this script checks that it
# does.
#
# Needs Foundry and python3. Compiles the Yul with SOLC_YUL, else solc 0.8.33 from svm, else downloads it to cache/solc.
set -euo pipefail
cd "$(dirname "$0")/../.."

RPC=${RPC:-http://127.0.0.1:8545}
OFFLINE=${OFFLINE:-}
# Foundry test key 0, funded on the devnets.
KEY=${KEY:-0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80}
# The DelegationManager owner is part of its init code, so it is fixed for identical addresses on every chain.
OWNER=${OWNER:-0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266}
DEPLOYER=0x4e59b44847b379578588920ca78fbf26c0b4956c
SALT=0x0000000000000000000000000000000000000000000000000000000000000000
ENTRY_POINT=0x0000000071727De22E5E9d8BAf0edAc6f37da032

deploy() {
  local name=$1 initCode=$2 address
  [[ ${#initCode} -gt 2 ]] || { echo "$name has no init code" >&2; exit 1; }
  address=$(cast create2 --deployer $DEPLOYER --salt $SALT --init-code "$initCode" | awk '{print $NF}')
  if [[ -z "$OFFLINE" ]]; then
    if [[ "$(cast code "$address" --rpc-url "$RPC")" == "0x" ]]; then
      cast send $DEPLOYER "$SALT${initCode#0x}" --private-key "$KEY" --rpc-url "$RPC" >/dev/null
    fi
    [[ "$(cast code "$address" --rpc-url "$RPC")" != "0x" ]] || { echo "$name deployment failed" >&2; exit 1; }
  fi
  echo "$name $address" >&2
  [[ -z "${EXPORT:-}" ]] || echo "$name $address $initCode" >> "$EXPORT"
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

forge build src/DelegationManager.sol src/EIP7702/pq/PQLeanDeleGator.sol src/EIP7702/pq/PQPrecompileVerifier.sol \
  >/dev/null 2>&1

yul() {
  echo 0x$("$SOLC_YUL" --strict-assembly --evm-version osaka --optimize --bin "yul/pq/$1.yul" 2>/dev/null | tail -1)
}

FRAME_HELPER=$(deploy FrameHelper "0x$(python3 -c "import re,sys;print(re.search(r'FRAME_HELPER =\s*hex\"([0-9a-f]+)\"',open(sys.argv[1]).read()).group(1))" \
  src/EIP7702/pq/lean/libraries/FrameCode.sol)")

# lean-account's default verifier <name>, at its official address
leanAccountVerifier() {
  local address
  address=$(deploy "$1" "$(python3 -c "import json,sys;print(next(c['initCode'] for c in json.load(open(sys.argv[1])) if c['name']==sys.argv[2]))" \
    script/pq/lean-account-verifiers.json "$1")")
  [[ "$address" == "$(python3 -c "import json,sys;print(next(c['address'] for c in json.load(open(sys.argv[1])) if c['name']==sys.argv[2]))" \
    script/pq/lean-account-verifiers.json "$1")" ]] || { echo "$1 is not at its official address" >&2; exit 1; }
}

leanAccountVerifier EcdsaVerifier

# PQPrecompileVerifier || precompile || protocol verifier
pqVerifier() {
  deploy "$1" "$(bytecode PQPrecompileVerifier)$(cast abi-encode 'f(address,address)' "$2" "$3" | cut -c3-)" >/dev/null
}

leanAccountVerifier LeanSphincs
leanAccountVerifier LeanSphincsVerifier
pqVerifier PQVerifier.ML-DSA-65 0x00000000000000000000000000000000000091a4 0x00000000000000000000000000000000000081a4
pqVerifier PQVerifier.SLH-DSA-SHA2-128s 0x00000000000000000000000000000000000091a5 0x00000000000000000000000000000000000081a5

MANAGER=$(deploy DelegationManager "$(bytecode DelegationManager)$(cast abi-encode 'f(address)' "$OWNER" | cut -c3-)")

deploy PQLeanDeleGator "$(bytecode PQLeanDeleGator)$(
  cast abi-encode 'f(address,address,address)' "$MANAGER" $ENTRY_POINT "$FRAME_HELPER" | cut -c3-)" >/dev/null

ACCOUNT_INIT=$(yul PQLeanAccountInit)
[[ "$(grep -o 'hex"[0-9a-f]*"' src/EIP7702/pq/PQLeanAccountInitCode.sol | head -1)" == "hex\"${ACCOUNT_INIT#0x}\"" ]] ||
  { echo "PQLeanAccountInitCode.TEMPLATE does not match yul/pq/PQLeanAccountInit.yul ($ACCOUNT_INIT)" >&2; exit 1; }
echo "PQLeanAccountInit template: $ACCOUNT_INIT" >&2
