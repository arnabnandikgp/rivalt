#!/usr/bin/env bash
# Fresh loopback Surfpool and PostgreSQL. Supply the four locally built executables.
set -euo pipefail
cd "$(dirname "$0")/.."
source ops/env.sh
: "${RIVALT_RUN_DIR:?new .local/ qualification directory}"
[[ "$RIVALT_RUN_DIR" == .local/* && ! -e "$RIVALT_RUN_DIR" ]]
export RIVALT_RPC_PORT=${RIVALT_RPC_PORT:-19841}
export RIVALT_WS_PORT=$((RIVALT_RPC_PORT+1)) RIVALT_PG_PORT=$((RIVALT_RPC_PORT+2))
export RIVALT_RPC_URL="http://127.0.0.1:$RIVALT_RPC_PORT" RIVALT_WS_URL="ws://127.0.0.1:$RIVALT_WS_PORT"
export RIVALT_CLEARING_SCHEMA=7 RIVALT_UNIFIED=1 RIVALT_V03_FINE=1 RIVALT_V03_EXACT_LANE=1 RIVALT_V03_COHORT_PAGES=1
export RIVALT_V03_CROSS_SESSIONS=1 RIVALT_V03_DURABLE_INTENTS=1 RIVALT_V03_FILLS=1 RIVALT_V03_ORACLE=1
python3 ops/check-ports.py "$RIVALT_RPC_PORT" "$RIVALT_WS_PORT" "$RIVALT_PG_PORT"
mkdir -p "$RIVALT_RUN_DIR"
node ops/local-keys.mjs --missing
RIVALT_FIXTURE_UPGRADE_AUTHORITY="$(solana-keygen pubkey .local/keys/payer.json)" node --import tsx tests/rpc-contract/v03-program-snapshot.ts
surfpool start --snapshot "$RIVALT_RUN_DIR/program-snapshot.json" --offline --no-deploy --no-tui --no-studio --disable-instruction-profiling \
  --port "$RIVALT_RPC_PORT" --ws-port "$RIVALT_WS_PORT" --slot-time 50 --airdrop-amount 0 --log-path "$RIVALT_RUN_DIR/logs" > "$RIVALT_RUN_DIR/surfpool.log" 2>&1 &
surf_pid=$!
cleanup() {
  if declare -F stop_venue_postgres >/dev/null; then stop_venue_postgres; fi
  kill "$surf_pid" 2>/dev/null || true
  wait "$surf_pid" 2>/dev/null || true
}
trap cleanup EXIT
source ops/deploy-local.sh
source ops/venue-postgres.sh
if [[ "${RIVALT_UNIFIED_SCENARIO:-}" = adl ]]; then export RIVALT_V03_ADL=1; fi
if [[ "${RIVALT_UNIFIED_SCENARIO:-}" = capital ]]; then
  export RIVALT_MAKER_CAPITAL=1 RIVALT_V03_CLUSTER=1 RIVALT_V03_RISK_SHARDS=32
fi
for step in custody risk-rpc reserves-rpc fills-rpc; do
  node --import tsx "tests/rpc-contract/v03-$step.ts" rpc > "$RIVALT_RUN_DIR/$step.log" 2>&1
done
case "${RIVALT_UNIFIED_SCENARIO:-orders}" in
  capital)
    # This fixture has its own position, fee, exposure and custody assertions.
    # Its fill history is different from the standard execution fixture.
    for projection in custody risk; do
      node --import tsx "packages/indexer/test/v03-$projection-replay.ts" > "$RIVALT_RUN_DIR/replay-$projection.log" 2>&1
    done
    exit 0 ;;
  orders)
    RIVALT_P11_CASE=orders node --import tsx tests/rpc-contract/v03-fills-rpc.ts > "$RIVALT_RUN_DIR/orders.log" 2>&1
    suite=order ;;
  cross|shock)
    if [[ "$RIVALT_UNIFIED_SCENARIO" = shock ]]; then export RIVALT_VENUE_SHOCK=1; fi
    RIVALT_P10_CASE=session node --import tsx tests/rpc-contract/v03-fills-rpc.ts > "$RIVALT_RUN_DIR/cross.log" 2>&1
    suite=cross-session ;;
  adl)
    RIVALT_P09_CASE=pair node --import tsx tests/rpc-contract/v03-fills-rpc.ts > "$RIVALT_RUN_DIR/adl.log" 2>&1
    suite=adl ;;
  takeover)
    # The maker takeover and durable-order fixtures both initialize market 10.
    # Run them on separate banks.
    RIVALT_P07_CASES=maker node --import tsx tests/rpc-contract/v03-fills-rpc.ts > "$RIVALT_RUN_DIR/takeover.log" 2>&1
    suite=maker-takeover ;;
  insured)
    RIVALT_P07_CASES=insured node --import tsx tests/rpc-contract/v03-fills-rpc.ts > "$RIVALT_RUN_DIR/insured.log" 2>&1
    suite="" ;;
  *) exit 2 ;;
esac
for projection in custody risk execution portfolio "$suite"; do
  [[ -n "$projection" ]] || continue
  node --import tsx "packages/indexer/test/v03-$projection-replay.ts" > "$RIVALT_RUN_DIR/replay-$projection.log" 2>&1
done
if [[ -n "${RIVALT_NATIVE_CAPTURE:-}" ]]; then
  RIVALT_RUN_DIR="$RIVALT_NATIVE_CAPTURE" node --import tsx packages/indexer/test/unified-recovery.ts
fi
