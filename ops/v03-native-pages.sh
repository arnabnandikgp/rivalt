#!/usr/bin/env bash
# Run only against a new local ledger; retain the validator trace and signed receipts.
set -euo pipefail
cd "$(dirname "$0")/.."
source ops/env.sh
: "${RIVALT_AGAVE_VALIDATOR:?path to the instrumented Agave 4.2.2 test validator}"
: "${RIVALT_V03_ELF:?local fine-profile clearing binary}"
: "${RIVALT_RUN_DIR:?fresh .local/ evidence directory}"
[[ "$RIVALT_RUN_DIR" == .local/* && ! -e "$RIVALT_RUN_DIR" ]]
export RIVALT_RPC_PORT="${RIVALT_RPC_PORT:-19761}"
export RIVALT_RPC_URL="http://127.0.0.1:$RIVALT_RPC_PORT"
export RIVALT_WS_URL="ws://127.0.0.1:$((RIVALT_RPC_PORT+1))"
export RIVALT_AGAVE_QUEUE_TRACE="$PWD/$RIVALT_RUN_DIR/scheduler.trace"
python3 ops/check-ports.py "$RIVALT_RPC_PORT" "$((RIVALT_RPC_PORT+1))" "$((RIVALT_RPC_PORT+4))" "$((RIVALT_RPC_PORT+7))"
mkdir -p "$RIVALT_RUN_DIR"
"$RIVALT_AGAVE_VALIDATOR" --version > "$RIVALT_RUN_DIR/validator-version.txt"
rg -q '^solana-test-validator 4\.2\.2 \(src:c9c6f328;' "$RIVALT_RUN_DIR/validator-version.txt"
shasum -a 256 "$RIVALT_AGAVE_VALIDATOR" "$RIVALT_V03_ELF" > "$RIVALT_RUN_DIR/artifacts.sha256"
node ops/local-keys.mjs --missing
node ops/v03-local-program.mjs clearing "$RIVALT_RUN_DIR/clearing-id.json"
program=$(solana-keygen pubkey "$RIVALT_RUN_DIR/clearing-id.json")
[[ "$program" == CgLT2AgsUKz5jwJLrKw2FbjKpFAecbXM32Kxap4wBF8p ]]
"$RIVALT_AGAVE_VALIDATOR" --ledger "$RIVALT_RUN_DIR/ledger" --bind-address 127.0.0.1 \
  --rpc-port "$RIVALT_RPC_PORT" --gossip-port "$((RIVALT_RPC_PORT+7))" --faucet-port "$((RIVALT_RPC_PORT+4))" \
  --dynamic-port-range "$((RIVALT_RPC_PORT+40))-$((RIVALT_RPC_PORT+80))" \
  --mint "$(solana-keygen pubkey .local/keys/payer.json)" \
  --upgradeable-program "$RIVALT_RUN_DIR/clearing-id.json" "$RIVALT_V03_ELF" .local/keys/payer.json \
  --limit-ledger-size 10000 --log-messages-bytes-limit 131072 --quiet > "$RIVALT_RUN_DIR/startup.log" 2>&1 &
validator_pid=$!
cleanup() { kill "$validator_pid" 2>/dev/null || true; wait "$validator_pid" 2>/dev/null || true; }
trap cleanup EXIT
for _ in {1..120}; do
  kill -0 "$validator_pid"
  if curl -fsS --max-time 1 "$RIVALT_RPC_URL" -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":1,"method":"getHealth"}' 2>/dev/null | rg -q '"ok"'; then break; fi
  sleep 0.25
done
rg -q 'block-production-method: central-scheduler-greedy' "$RIVALT_RUN_DIR/ledger/validator.log"
solana program dump "$program" "$RIVALT_RUN_DIR/clearing.so" --url "$RIVALT_RPC_URL"
cmp "$RIVALT_V03_ELF" "$RIVALT_RUN_DIR/clearing.so"
node --import tsx tests/rpc-contract/v03-page-scheduler.ts > "$RIVALT_RUN_DIR/workload.log" 2>&1
python3 -B tests/performance/v03-page-scheduling.py "$RIVALT_RUN_DIR"
