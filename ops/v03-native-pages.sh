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
roles=(clearing)
artifacts=("$RIVALT_V03_ELF")
if [[ "${RIVALT_V03_NATIVE_ORDERS:-0}" = 1 ]]; then
  roles+=(maker-a maker-b timed-oracle)
  artifacts+=("${RIVALT_MAKER_A_ELF:?}" "${RIVALT_MAKER_B_ELF:?}" "${RIVALT_V03_ORACLE_ELF:?}")
elif [[ "${RIVALT_V03_NATIVE_FUNDING:-0}" = 1 ]]; then
  roles+=(timed-oracle)
  artifacts+=("${RIVALT_V03_ORACLE_ELF:?}")
fi
program_args=()
if [[ -n ${RIVALT_GPR_NATIVE_SOURCE:-} ]]; then
  test -s "$RIVALT_GPR_NATIVE_SOURCE/fills/native-redemption.json"
  cmp "$RIVALT_GPR_NATIVE_SOURCE/clearing.so" "$RIVALT_V03_ELF"
  program_args+=(--account-dir "$RIVALT_GPR_NATIVE_SOURCE/fills/native-genesis")
fi
if [[ "${RIVALT_V03_NATIVE_FUNDING:-0}" = 1 ]]; then
  node --import tsx tests/rpc-contract/v03-funding-schedule-native.ts genesis
  program_args+=(--account-dir "$RIVALT_RUN_DIR/funding-genesis")
fi
for ((i=0; i<${#roles[@]}; i++)); do
  if [[ "$i" -gt 0 ]]; then node ops/v03-local-program.mjs "${roles[i]}" "$RIVALT_RUN_DIR/${roles[i]}-id.json"; fi
  program_args+=(--upgradeable-program "$RIVALT_RUN_DIR/${roles[i]}-id.json" "${artifacts[i]}" .local/keys/payer.json)
done
"$RIVALT_AGAVE_VALIDATOR" --ledger "$RIVALT_RUN_DIR/ledger" --bind-address 127.0.0.1 \
  --rpc-port "$RIVALT_RPC_PORT" --gossip-port "$((RIVALT_RPC_PORT+7))" --faucet-port "$((RIVALT_RPC_PORT+4))" \
  --dynamic-port-range "$((RIVALT_RPC_PORT+40))-$((RIVALT_RPC_PORT+80))" \
  --mint "$(solana-keygen pubkey .local/keys/payer.json)" \
  "${program_args[@]}" \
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
for ((i=0; i<${#roles[@]}; i++)); do
  program=$(solana-keygen pubkey "$RIVALT_RUN_DIR/${roles[i]}-id.json")
  solana program dump "$program" "$RIVALT_RUN_DIR/${roles[i]}.so" --url "$RIVALT_RPC_URL"
  cmp "${artifacts[i]}" "$RIVALT_RUN_DIR/${roles[i]}.so"
done
if [[ -n ${RIVALT_GPR_NATIVE_SOURCE:-} || "${RIVALT_V03_NATIVE_ORDERS:-0}" = 1 || "${RIVALT_V03_NATIVE_FUNDING:-0}" = 1 ]]; then
  # RPC starts before the first finalized bank on a new Agave ledger.
  for _ in {1..80}; do
    if [[ "$(solana slot --url "$RIVALT_RPC_URL" --commitment finalized)" -gt 1 ]]; then break; fi
    sleep 0.5
  done
fi
if [[ -n ${RIVALT_GPR_NATIVE_SOURCE:-} ]]; then
  node --import tsx tests/rpc-contract/gpr-redemption-native.ts > "$RIVALT_RUN_DIR/workload.log" 2>&1
  exit 0
fi
if [[ "${RIVALT_V03_NATIVE_ORDERS:-0}" = 1 ]]; then
  export RIVALT_V03_FINE=1 RIVALT_V03_CLUSTER=1 RIVALT_V03_RISK_SHARDS=32 RIVALT_RPC_FINALITY_TIMEOUT_MS=60000
  for step in custody risk-rpc reserves-rpc fills-rpc; do
    node --import tsx "tests/rpc-contract/v03-$step.ts" rpc > "$RIVALT_RUN_DIR/$step.log" 2>&1
  done
elif [[ "${RIVALT_V03_NATIVE_FUNDING:-0}" = 1 ]]; then
  node --import tsx tests/rpc-contract/v03-funding-schedule-native.ts run > "$RIVALT_RUN_DIR/workload.log" 2>&1
  exit 0
else
  node --import tsx tests/rpc-contract/v03-page-scheduler.ts > "$RIVALT_RUN_DIR/workload.log" 2>&1
fi
if [[ "${RIVALT_GPR_NATIVE_NORMAL:-0}" = 1 ]]; then
  test -s "$RIVALT_RUN_DIR/fills/gpr-native/result.json"
else
  python3 -B tests/performance/v03-page-scheduling.py "$RIVALT_RUN_DIR"
fi
