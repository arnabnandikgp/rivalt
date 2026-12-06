#!/usr/bin/env bash
# Private default-feature bank, fresh program address and no genesis-preloaded application.
set -euo pipefail
cd "$(dirname "$0")/.."
source ops/env.sh
: "${RIVALT_AGAVE_VALIDATOR:?local Agave validator}"
: "${RIVALT_UNIFIED_ELF:?absolute path to the candidate executable}"
: "${RIVALT_RUN_DIR:?new .local/ run directory}"
[[ "$RIVALT_RUN_DIR" == .local/* && ! -e "$RIVALT_RUN_DIR" ]]
port=${RIVALT_RPC_PORT:-19781}
python3 ops/check-ports.py "$port" "$((port+1))" "$((port+4))" "$((port+7))"
mkdir -p "$RIVALT_RUN_DIR"
node ops/local-keys.mjs --missing
node ops/v03-local-program.mjs clearing "$RIVALT_RUN_DIR/clearing-id.json"
"$RIVALT_AGAVE_VALIDATOR" --version > "$RIVALT_RUN_DIR/validator-version.txt"
"$RIVALT_AGAVE_VALIDATOR" --ledger "$RIVALT_RUN_DIR/ledger" --bind-address 127.0.0.1 \
  --rpc-port "$port" --gossip-port "$((port+7))" --faucet-port "$((port+4))" \
  --dynamic-port-range "$((port+40))-$((port+80))" --limit-ledger-size 10000 \
  --mint "$(solana-keygen pubkey .local/keys/payer.json)" --quiet > "$RIVALT_RUN_DIR/startup.log" 2>&1 &
validator_pid=$!
trap 'kill "$validator_pid" 2>/dev/null || true; wait "$validator_pid" 2>/dev/null || true' EXIT
url="http://127.0.0.1:$port"
for _ in {1..160}; do
  kill -0 "$validator_pid"
  if curl -fsS --max-time 1 "$url" -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":1,"method":"getHealth"}' 2>/dev/null | rg -q '"ok"'; then break; fi
  sleep 0.25
done
node --import tsx tests/rpc-contract/unified-loader.ts "$url" "$RIVALT_RUN_DIR" "$RIVALT_UNIFIED_ELF" "$RIVALT_RUN_DIR/clearing-id.json" > "$RIVALT_RUN_DIR/qualification.log" 2>&1
