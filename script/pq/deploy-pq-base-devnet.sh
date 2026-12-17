#!/usr/bin/env bash
# EXPERIMENTAL. Deploys the PQ Lean DeleGator contracts to the Base PQ devnet (the "base" PQ mode of the PoC geth, chain
# ID 84531337), at the same addresses as on the frame devnet. See deploy-pq-devnet.sh.
set -euo pipefail
RPC=${RPC:-http://127.0.0.1:8546} exec "$(dirname "$0")/deploy-pq-devnet.sh" "$@"
