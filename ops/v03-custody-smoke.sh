#!/usr/bin/env bash
# Start isolated local services, preserve the signed run and its private database.
set -euo pipefail
cd "$(dirname "$0")/.."
source ops/env.sh
: "${RIVALT_V03_ELF:?specify the local-custody SBF artifact}"
test "$(surfpool --version)" = 'surfpool 1.7.0'
export RIVALT_RPC_PORT="${RIVALT_RPC_PORT:-19721}"
export RIVALT_WS_PORT="${RIVALT_WS_PORT:-19722}"
export RIVALT_PG_PORT="${RIVALT_PG_PORT:-19723}"
export RIVALT_RPC_URL="http://127.0.0.1:$RIVALT_RPC_PORT"
export RIVALT_WS_URL="ws://127.0.0.1:$RIVALT_WS_PORT"
export RIVALT_RUN_DIR="${RIVALT_RUN_DIR:-.local/v03/p02-$(date -u +%Y%m%dT%H%M%SZ)-$$}"
test ! -e "$RIVALT_RUN_DIR"
test -f "$RIVALT_V03_ELF"
if [[ ${RIVALT_V03_CLUSTER:-0} == 1 && ( ${RIVALT_V03_PAGE_ROUTE:-0} == 1 || ${RIVALT_V03_RISK_REPLAY:-0} == 1 ) ]]; then
  echo "Run the cluster population and the captured page-route or tick replay workloads separately" >&2
  exit 2
fi
if [[ ${RIVALT_V03_CLUSTER:-0} == 1 || ${RIVALT_V03_PAGE_ROUTE:-0} == 1 || ${RIVALT_V03_RISK_REPLAY:-0} == 1 ]]; then
  export RIVALT_V03_FILLS=1
fi
python3 ops/check-ports.py "$RIVALT_RPC_PORT" "$RIVALT_WS_PORT" "$RIVALT_PG_PORT"
if [[ "${RIVALT_VENUE_SOCKET:-0}" != 1 ]]; then container system status >/dev/null; fi
mkdir -p "$RIVALT_RUN_DIR"
node ops/local-keys.mjs --missing
RIVALT_FIXTURE_UPGRADE_AUTHORITY=$(solana-keygen pubkey .local/keys/payer.json) \
  node --import tsx tests/rpc-contract/v03-program-snapshot.ts
slot_ms=50
if [[ -n "${RIVALT_ENDURANCE_MINUTES:-}" ]]; then
  slot_ms=200
  export RIVALT_RPC_FINALITY_TIMEOUT_MS=30000
fi
surfpool start --snapshot "$RIVALT_RUN_DIR/program-snapshot.json" --offline --no-deploy --no-tui --no-studio --disable-instruction-profiling \
  --port "$RIVALT_RPC_PORT" --ws-port "$RIVALT_WS_PORT" --slot-time "$slot_ms" \
  --airdrop-amount 0 --log-path "$RIVALT_RUN_DIR/logs" > "$RIVALT_RUN_DIR/surfpool.log" 2>&1 &
surf_pid=$!
unset RIVALT_PG_CONTAINER
cleanup() {
  if declare -F stop_venue_postgres >/dev/null; then stop_venue_postgres; fi
  if [[ -n ${RIVALT_PG_CONTAINER:-} ]]; then container stop "$RIVALT_PG_CONTAINER" >/dev/null || true; fi
  kill "$surf_pid" 2>/dev/null || true
  wait "$surf_pid" 2>/dev/null || true
}
trap cleanup EXIT
source ops/deploy-local.sh
if [[ "${RIVALT_VENUE_SOCKET:-0}" == 1 ]]; then
  source ops/venue-postgres.sh
else
  source ops/postgres.sh
fi
node --import tsx tests/rpc-contract/v03-custody.ts rpc
node --import tsx packages/indexer/test/v03-custody-replay.ts
if [[ "${RIVALT_V03_MAKERS:-0}" = 1 ]]; then
  node --import tsx tests/rpc-contract/v03-maker-rpc.ts
  node --import tsx packages/indexer/test/v03-maker-replay.ts
fi
if [[ "${RIVALT_V03_LANES:-0}" = 1 ]]; then
  node --import tsx tests/rpc-contract/v03-lanes-rpc.ts
  RIVALT_RUN_DIR="$RIVALT_RUN_DIR/funded-lane" node --import tsx packages/indexer/test/v03-custody-replay.ts
fi
if [[ "${RIVALT_V03_ORACLE:-0}" = 1 ]]; then
  node --import tsx tests/rpc-contract/v03-risk-rpc.ts
  node --import tsx packages/indexer/test/v03-risk-replay.ts
fi
if [[ "${RIVALT_V03_RESERVES:-0}" = 1 ]]; then
  node --import tsx tests/rpc-contract/v03-reserves-rpc.ts
  node --import tsx packages/indexer/test/v03-insurance-replay.ts
fi
if [[ "${RIVALT_V03_PAGES:-0}" = 1 ]]; then
  node --import tsx tests/rpc-contract/v03-pages-rpc.ts
fi
if [[ "${RIVALT_V03_FILLS:-0}" = 1 ]]; then
  node --import tsx tests/rpc-contract/v03-fills-rpc.ts
  if [[ "${RIVALT_V03_CLUSTER:-0}" = 1 ]]; then
    node --import tsx tests/rpc-contract/v03-clustered-population.ts
  elif [[ "${RIVALT_V03_PAGE_ROUTE:-0}" != 1 ]]; then
    node --import tsx packages/indexer/test/v03-execution-replay.ts
    node --import tsx packages/indexer/test/v03-portfolio-replay.ts
  fi
  if [[ "${RIVALT_V03_RISK_REPLAY:-0}" = 1 ]]; then
    node --import tsx packages/indexer/test/v03-tick-replay.ts
  fi
fi
if [[ "${RIVALT_V03_DURABLE_INTENTS:-0}" = 1 && "${RIVALT_V03_FILLS:-0}" = 1 && "${RIVALT_V03_PAGE_ROUTE:-0}" != 1 && "${RIVALT_V03_CLUSTER:-0}" != 1 && "${RIVALT_V03_CROSS_REGRESSION:-0}" != 1 ]]; then
  RIVALT_P11_CASE=orders node --import tsx tests/rpc-contract/v03-fills-rpc.ts
  node --import tsx packages/indexer/test/v03-order-replay.ts
elif [[ "${RIVALT_V03_CROSS_SESSIONS:-0}" = 1 && "${RIVALT_V03_FILLS:-0}" = 1 && "${RIVALT_V03_PAGE_ROUTE:-0}" != 1 && "${RIVALT_V03_CLUSTER:-0}" != 1 ]]; then
  RIVALT_P10_CASE=session node --import tsx tests/rpc-contract/v03-fills-rpc.ts
  node --import tsx packages/indexer/test/v03-cross-session-replay.ts
fi
if [[ "${RIVALT_V03_DEFAULT_VALUATION:-0}" = 1 ]]; then
  RIVALT_P09_CASE=valuation node --import tsx tests/rpc-contract/v03-fills-rpc.ts
fi
if [[ "${RIVALT_V03_ADL:-0}" = 1 ]]; then
  RIVALT_P09_CASE=pair node --import tsx tests/rpc-contract/v03-fills-rpc.ts
  node --import tsx packages/indexer/test/v03-adl-replay.ts
fi
if [[ "${RIVALT_V03_COHORT_RECEIPTS:-0}" = 1 ]]; then
  RIVALT_P08_CASE=receipt node --import tsx tests/rpc-contract/v03-fills-rpc.ts
  node --import tsx packages/indexer/test/v03-cohort-replay.ts
fi
if [[ "${RIVALT_V03_COHORT_POPULATION:-0}" = 1 ]]; then
  RIVALT_P08_CASE=population node --import tsx tests/rpc-contract/v03-fills-rpc.ts
fi
if [[ "${RIVALT_V03_COHORT_GOLDEN:-0}" = 1 ]]; then
  RIVALT_P08_CASE=golden node --import tsx tests/rpc-contract/v03-fills-rpc.ts
  RIVALT_P08_CASE=golden node --import tsx packages/indexer/test/v03-cohort-replay.ts
fi
if [[ "${RIVALT_V03_COHORT_MAKER:-0}" = 1 ]]; then
  RIVALT_P08_CASE=maker node --import tsx tests/rpc-contract/v03-fills-rpc.ts
fi
if [[ "${RIVALT_V03_MAKER_TAKEOVER:-0}" = 1 ]]; then
  RIVALT_P07_CASES=maker node --import tsx tests/rpc-contract/v03-fills-rpc.ts
  node --import tsx packages/indexer/test/v03-maker-takeover-replay.ts
fi
if [[ "${RIVALT_V03_COMMITTED_TAKEOVER:-0}" = 1 ]]; then
  RIVALT_P07_CASES=committed node --import tsx tests/rpc-contract/v03-fills-rpc.ts
  node --import tsx packages/indexer/test/v03-committed-takeover-replay.ts
fi
if [[ "${RIVALT_V03_CAPACITY_TAKEOVER:-0}" = 1 ]]; then
  RIVALT_P07_CASES=capacity node --import tsx tests/rpc-contract/v03-fills-rpc.ts
  node --import tsx packages/indexer/test/v03-capacity-takeover-replay.ts
fi
if [[ "${RIVALT_V03_PENDING_TAKEOVER:-0}" = 1 ]]; then
  RIVALT_P07_CASES=pending node --import tsx tests/rpc-contract/v03-fills-rpc.ts
  node --import tsx packages/indexer/test/v03-pending-takeover-replay.ts
fi
if [[ "${RIVALT_V03_INSURED_TAKEOVER:-0}" = 1 ]]; then
  RIVALT_P07_CASES=insured node --import tsx tests/rpc-contract/v03-fills-rpc.ts
  node --import tsx packages/indexer/test/v03-takeover-insurance-replay.ts
fi
if [[ "${RIVALT_V03_INDIVIDUAL_TAKEOVER:-0}" = 1 ]]; then
  RIVALT_P07_CASES=individual node --import tsx tests/rpc-contract/v03-fills-rpc.ts
  node --import tsx packages/indexer/test/v03-individual-replay.ts
fi
if [[ "${RIVALT_V03_BACKSTOP_CAPITAL:-0}" = 1 ]]; then
  RIVALT_P07_CASES=capital node --import tsx tests/rpc-contract/v03-fills-rpc.ts
  node --import tsx packages/indexer/test/v03-backstop-replay.ts
fi
if [[ "${RIVALT_V03_FLAT_INSURANCE:-0}" = 1 || "${RIVALT_V03_RESTRICTED_REDUCTIONS:-0}" = 1 ]]; then
  RIVALT_P06_CASES=insured node --import tsx tests/rpc-contract/v03-fills-rpc.ts
  node --import tsx packages/indexer/test/v03-flat-insurance-replay.ts
fi
if [[ "${RIVALT_V03_CROSS_PAYMENT:-0}" = 1 ]]; then
  RIVALT_P06_CASES=cross-payment node --import tsx tests/rpc-contract/v03-fills-rpc.ts
  node --import tsx packages/indexer/test/v03-settlement-replay.ts cross-payment
fi
if [[ "${RIVALT_V03_SETTLEMENT:-0}" = 1 ]]; then
  RIVALT_P06_CASES=1 node --import tsx tests/rpc-contract/v03-fills-rpc.ts
  node --import tsx packages/indexer/test/v03-settlement-replay.ts
fi
if [[ "${RIVALT_V03_GOLDEN:-0}" = 1 ]]; then
  RIVALT_P06_CASES=golden node --import tsx tests/rpc-contract/v03-fills-rpc.ts
  node --import tsx packages/indexer/test/v03-counterparty-replay.ts
fi
if [[ "${RIVALT_V03_PAYOUT_LIMITS:-0}" = 1 ]]; then
  RIVALT_P06_CASES=limits node --import tsx tests/rpc-contract/v03-fills-rpc.ts
  node --import tsx packages/indexer/test/v03-counterparty-replay.ts limits
fi
if [[ "${RIVALT_V03_FUNDING_CLAIMS:-0}" = 1 ]]; then
  node --import tsx tests/rpc-contract/v03-reporter-rpc.ts
  node --import tsx packages/indexer/test/v03-funding-replay.ts
elif [[ "${RIVALT_V03_FUNDING:-0}" = 1 ]]; then
  node --import tsx tests/rpc-contract/v03-reporter-rpc.ts
  node --import tsx tests/rpc-contract/v03-funding-restart.ts
  node --import tsx packages/indexer/test/v03-funding-replay.ts
  node --import tsx tests/rpc-contract/v03-reporter-svm.ts
  node --import tsx tests/rpc-contract/v03-funding-hourly.ts
fi
if [[ -n "${RIVALT_ENDURANCE_MINUTES:-}" ]]; then
  node --import tsx tests/rpc-contract/v03-endurance.ts
fi
printf 'Signed custody evidence in %s\n' "$RIVALT_RUN_DIR"
