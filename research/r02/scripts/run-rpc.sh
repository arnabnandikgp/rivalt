#!/usr/bin/env bash
# Fresh loopback bank; no funded deployment and no fixture key files in the report.
set -euo pipefail
cd "$(dirname "$0")/../../.."
source ops/env.sh
runtime=${1:?surfpool or native-agave}
export R02_RUN_DIR="${R02_RUN_DIR:-.local/r02}"
export R02_BANK_DIR
R02_BANK_DIR=$(mktemp -d "$R02_RUN_DIR/$runtime-bank-XXXXXX")
port="${R02_PORT:-23921}"
export RIVALT_RPC_URL="http://127.0.0.1:$port" RIVALT_WS_URL="ws://127.0.0.1:$((port+1))"
python3 ops/check-ports.py "$port" "$((port+1))"
node --import tsx tests/rpc-contract/r02-quote.ts genesis
ids="$R02_BANK_DIR/ids.json"
case "$runtime" in
  surfpool)
    surfpool start --host 127.0.0.1 --offline --no-deploy --no-tui --no-studio --disable-instruction-profiling \
      --airdrop-amount 0 --slot-time 80 --snapshot "$R02_BANK_DIR/snapshot.json" --port "$port" --ws-port "$((port+1))" \
      --log-path "$R02_BANK_DIR/logs" > "$R02_BANK_DIR/validator.log" 2>&1 &
    ;;
  native-agave)
    validator=${RIVALT_AGAVE_VALIDATOR:?instrumented Agave 4.2.2 binary}
    args=()
    if [[ "${R02_LOADER_CHECK:-}" == compatible ]]; then
      # Opt-in upgrade fixture only. Ordinary measurements always use the default bank.
      args+=(--deactivate-feature B8JJXCy5amZyWG9r7EnUYLwzXSXTxG7GZ1qZ1qggo83g)
    fi
    features=(gateway canonical contextual contextual)
    for i in 0 1 2 3; do
      args+=(--upgradeable-program "$(jq -r ".programs[$i]" "$ids")" "$R02_RUN_DIR/${features[i]}/r02_quote_probe.so" "$(jq -r .governance "$ids")")
    done
    "$validator" --ledger "$R02_BANK_DIR/ledger" --bind-address 127.0.0.1 --rpc-port "$port" --gossip-port "$((port+7))" \
      --dynamic-port-range "$((port+40))-$((port+80))" --faucet-port "$((port+4))" --mint "$(jq -r .payer "$ids")" \
      --limit-ledger-size 10000 --log-messages-bytes-limit 131072 "${args[@]}" --quiet > "$R02_BANK_DIR/validator.log" 2>&1 &
    ;;
  *) exit 2;;
esac
pid=$!
trap 'kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true' EXIT
ready=0
for _ in {1..120}; do
  kill -0 "$pid"
  if curl -fsS --max-time 1 "$RIVALT_RPC_URL" -H 'content-type: application/json' \
    -d '{"jsonrpc":"2.0","id":1,"method":"getHealth"}' 2>/dev/null | rg -q '"ok"'; then ready=1; break; fi
  sleep 0.25
done
test "$ready" = 1
node --import tsx tests/rpc-contract/r02-quote.ts "$runtime"
