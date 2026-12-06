#!/usr/bin/env bash
# Fresh loopback demo. Ctrl-C stops this session's processes and preserves its logs.
set -euo pipefail
cd "$(dirname "$0")/.."
source ops/env.sh
export RIVALT_RPC_PORT=18121 RIVALT_WS_PORT=18122 RIVALT_RPC_URL=http://127.0.0.1:18121
if [[ "${RIVALT_UNIFIED:-0}" = 1 ]]; then
  dir=${RIVALT_UNIFIED_OUT:-"$PWD/target/unified-deploy"}
  export RIVALT_V03_ELF="$dir/rivalt_v03_clearing.so" RIVALT_V03_ORACLE_ELF="$dir/rivalt_v03_test_oracle.so"
  export RIVALT_MAKER_A_ELF="$dir/maker-a.so" RIVALT_MAKER_B_ELF="$dir/maker-b.so" RIVALT_V03_FILLS=1
else
export RIVALT_V03_ELF=.local/v03/orders/rivalt_v03_clearing.so
export RIVALT_MAKER_A_ELF=.local/v03/maker-a/rivalt_v03_maker.so
export RIVALT_MAKER_B_ELF=.local/v03/maker-b/rivalt_v03_maker.so
export RIVALT_V03_ORACLE_ELF=.local/v03/oracle/rivalt_v03_test_oracle.so RIVALT_V03_FILLS=1
fi
for binary in "$RIVALT_V03_ELF" "$RIVALT_MAKER_A_ELF" "$RIVALT_MAKER_B_ELF" "$RIVALT_V03_ORACLE_ELF"; do
  [[ -f "$binary" ]] || { echo 'Build the local programs with pnpm build:programs first.' >&2; exit 1; }
done
test "$(surfpool --version)" = 'surfpool 1.7.0'
python3 ops/check-ports.py 18121 18122 18124 18083
mkdir -p .local/demo
export RIVALT_RUN_DIR
RIVALT_RUN_DIR=$(mktemp -d .local/demo/session-XXXXXXXX)
node ops/local-keys.mjs --missing
RIVALT_FIXTURE_UPGRADE_AUTHORITY=$(solana-keygen pubkey .local/keys/payer.json) \
  node --import tsx tests/rpc-contract/v03-program-snapshot.ts
surfpool start --snapshot "$RIVALT_RUN_DIR/program-snapshot.json" --host 127.0.0.1 --offline --no-deploy --no-tui --no-studio --disable-instruction-profiling \
  --port 18121 --ws-port 18122 --slot-time 100 --airdrop-amount 0 \
  --log-path "$RIVALT_RUN_DIR/logs" > "$RIVALT_RUN_DIR/surfpool.log" 2>&1 &
surf_pid=$!
pids=("$surf_pid")
cleanup() { kill "${pids[@]}" 2>/dev/null || true; wait || true; }
trap cleanup EXIT
trap 'exit 130' INT TERM
source ops/deploy-local.sh
node --import tsx packages/local-demo/src/server.ts > "$RIVALT_RUN_DIR/venue.log" 2>&1 &
server_pid=$!
pids+=("$server_pid")
until curl -fs --max-time 1 http://127.0.0.1:18124/config >/dev/null; do
  if ! kill -0 "$server_pid" 2>/dev/null; then cat "$RIVALT_RUN_DIR/venue.log" >&2; exit 1; fi
  sleep 0.5
done
vite_mode=()
if [[ "${RIVALT_BROWSER_QUALIFICATION:-0}" = 1 ]]; then
  pnpm build:trader
  vite_mode=(preview)
fi
(cd apps/trader && exec node_modules/.bin/vite "${vite_mode[@]}" --host 127.0.0.1 --port 18083 --strictPort) &
ui_pid=$!
pids+=("$ui_pid")
echo "Rivalt local demo at http://127.0.0.1:18083. Session logs in $RIVALT_RUN_DIR"
if [[ "${RIVALT_BROWSER_QUALIFICATION:-0}" = 1 ]]; then
  for _ in {1..100}; do
    if curl -fsS http://127.0.0.1:18083/ >/dev/null 2>&1; then break; fi
    sleep 0.2
  done
  pnpm test:browser
  exit 0
fi
while kill -0 "$ui_pid" "$server_pid" "$surf_pid" 2>/dev/null; do sleep 1; done
exit 1
