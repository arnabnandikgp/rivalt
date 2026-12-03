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
container system status >/dev/null
mkdir -p "$RIVALT_RUN_DIR"
node ops/local-keys.mjs --missing
surfpool start --offline --no-deploy --no-tui --no-studio --disable-instruction-profiling \
  --port "$RIVALT_RPC_PORT" --ws-port "$RIVALT_WS_PORT" --slot-time 50 \
  --airdrop-keypair-path .local/keys/payer.json --log-path "$RIVALT_RUN_DIR/logs" > "$RIVALT_RUN_DIR/surfpool.log" 2>&1 &
surf_pid=$!
unset RIVALT_PG_CONTAINER
cleanup() {
  if [[ -n ${RIVALT_PG_CONTAINER:-} ]]; then container stop "$RIVALT_PG_CONTAINER" >/dev/null || true; fi
  kill "$surf_pid" 2>/dev/null || true
  wait "$surf_pid" 2>/dev/null || true
}
trap cleanup EXIT
ready=0
for _ in {1..100}; do
  kill -0 "$surf_pid"
  if curl -fsS --max-time 2 "$RIVALT_RPC_URL" -H 'content-type: application/json' \
    -d '{"jsonrpc":"2.0","method":"getHealth","id":1}' 2>/dev/null | grep -q '"ok"'; then ready=1; break; fi
  sleep 0.1
done
test "$ready" = 1
deploy_fixture() {
  local role="$1" address="$2" binary="$3"
  node ops/v03-local-program.mjs "$role" "$RIVALT_RUN_DIR/$role-id.json"
  test "$(solana-keygen pubkey "$RIVALT_RUN_DIR/$role-id.json")" = "$address"
  solana-keygen new --silent --no-bip39-passphrase --outfile "$RIVALT_RUN_DIR/$role-buffer.json" >/dev/null
  solana program deploy "$binary" --buffer "$RIVALT_RUN_DIR/$role-buffer.json" \
    --program-id "$RIVALT_RUN_DIR/$role-id.json" --keypair .local/keys/payer.json --url "$RIVALT_RPC_URL" \
    --use-rpc --max-sign-attempts 20 --output json > "$RIVALT_RUN_DIR/$role-deployment.json"
  solana program dump "$address" "$RIVALT_RUN_DIR/$role.so" --url "$RIVALT_RPC_URL"
  cmp "$binary" "$RIVALT_RUN_DIR/$role.so"
}
deploy_fixture clearing CgLT2AgsUKz5jwJLrKw2FbjKpFAecbXM32Kxap4wBF8p "$RIVALT_V03_ELF"
if [[ ${RIVALT_V03_MAKERS:-0} == 1 || ${RIVALT_V03_LANES:-0} == 1 || ${RIVALT_V03_FILLS:-0} == 1 || ${RIVALT_V03_BACKSTOP_CAPITAL:-0} == 1 ]]; then
  deploy_fixture maker-a HPmVAw5Yf9ocWzBV3ZSb6Zcw3356yPT85MGLaCcSdteU "${RIVALT_MAKER_A_ELF:?}"
  deploy_fixture maker-b HneHb65qozCRW8rNBC9QL8L4mDDH1GThgbLsH3pDYYwe "${RIVALT_MAKER_B_ELF:?}"
fi
if [[ ${RIVALT_V03_ORACLE:-0} == 1 || ${RIVALT_V03_FILLS:-0} == 1 || ${RIVALT_V03_BACKSTOP_CAPITAL:-0} == 1 ]]; then
  deploy_fixture timed-oracle AWqbTy4VD8rjA7YbinnbfxhcnvfrnmuscG1pNixtpUwJ "${RIVALT_V03_ORACLE_ELF:?}"
fi
source ops/postgres.sh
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
printf 'Signed custody evidence in %s\n' "$RIVALT_RUN_DIR"
