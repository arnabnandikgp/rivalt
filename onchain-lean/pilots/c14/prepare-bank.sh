#!/usr/bin/env bash
# Local-only bank preparation. Use fresh loopback ports and a new run directory.
set -euo pipefail
cd "$(dirname "$0")/../../.."
source ops/env.sh
if [[ $# != 1 ]]; then echo "usage: $0 RUST_ELF_DIR" >&2; exit 2; fi
rust=$(cd "$1" && pwd)
manifest=$PWD/onchain-lean/pilots/rust.sha256
(cd "$rust" && shasum -a 256 -c "$manifest")
export RIVALT_V03_ELF="$rust/rivalt_v03_clearing.so"
export RIVALT_MAKER_A_ELF="$rust/maker-a.so" RIVALT_MAKER_B_ELF="$rust/maker-b.so"
export RIVALT_V03_ORACLE_ELF="$rust/rivalt_v03_test_oracle.so"
export RIVALT_RPC_PORT=${RIVALT_RPC_PORT:-19954}
export RIVALT_WS_PORT=$((RIVALT_RPC_PORT+1))
export RIVALT_RPC_URL="http://127.0.0.1:$RIVALT_RPC_PORT" RIVALT_WS_URL="ws://127.0.0.1:$RIVALT_WS_PORT"
export RIVALT_CLEARING_SCHEMA=7 RIVALT_UNIFIED=1 RIVALT_V03_FINE=1 RIVALT_V03_EXACT_LANE=1 RIVALT_V03_COHORT_PAGES=1
export RIVALT_V03_CROSS_SESSIONS=1 RIVALT_V03_DURABLE_INTENTS=1 RIVALT_V03_FILLS=1 RIVALT_V03_ORACLE=1
python3 ops/check-ports.py "$RIVALT_RPC_PORT" "$RIVALT_WS_PORT"
mkdir -p .local
RIVALT_RUN_DIR=$(mktemp -d .local/c14.XXXXXX)
export RIVALT_RUN_DIR
echo "C14 control in $RIVALT_RUN_DIR"
node ops/local-keys.mjs --missing
RIVALT_FIXTURE_UPGRADE_AUTHORITY="$(solana-keygen pubkey .local/keys/payer.json)" node --import tsx tests/rpc-contract/v03-program-snapshot.ts
surfpool start --snapshot "$RIVALT_RUN_DIR/program-snapshot.json" --offline --no-deploy --no-tui --no-studio --disable-instruction-profiling \
  --port "$RIVALT_RPC_PORT" --ws-port "$RIVALT_WS_PORT" --slot-time 50 --airdrop-amount 0 --log-path "$RIVALT_RUN_DIR/logs" > "$RIVALT_RUN_DIR/surfpool.log" 2>&1 &
surf_pid=$!
cleanup() {
  kill "$surf_pid" 2>/dev/null || true
  wait "$surf_pid" 2>/dev/null || true
}
trap cleanup EXIT
source ops/deploy-local.sh
for step in custody risk-rpc reserves-rpc fills-rpc; do
  set -- rpc
  if [[ "$step" == fills-rpc ]]; then set -- rpc --capture-c14; fi
  node --import tsx "tests/rpc-contract/v03-$step.ts" "$@" > "$RIVALT_RUN_DIR/$step.log" 2>&1 ||
    { tail -16 "$RIVALT_RUN_DIR/$step.log"; exit 1; }
done
test -s "$RIVALT_RUN_DIR/fills/orders-bank.json"
echo "$RIVALT_RUN_DIR/fills/orders-bank.json"
