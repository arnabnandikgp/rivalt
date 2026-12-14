#!/usr/bin/env bash
# Private native Agave bank. Starts the stock venue fixture, funded through real SPL instructions.
set -euo pipefail
cd "$(dirname "$0")/../../.."
source ops/env.sh
: "${RIVALT_VALIDATOR:?Agave 4.2.2 native validator}" "${RIVALT_BASE_ELFS:?schema-7 qualification artifacts}" "${RIVALT_RUN_DIR:?fresh .local/ directory}"
[[ "$RIVALT_RUN_DIR" == .local/* && ! -e "$RIVALT_RUN_DIR" ]]
"$RIVALT_VALIDATOR" --version | rg '^solana-test-validator 4\.2\.2'
python3 ops/check-ports.py 18121 18122 18124 18200 18201
# The current clearing ELF is pinned separately from its three unchanged companions.
pins="$PWD/docs/verification/unified/artifacts.sha256"
(cd "$RIVALT_BASE_ELFS" && sed '/rivalt_v03_clearing.so$/d' "$pins" | shasum -a 256 -c -)
[[ "$(shasum -a 256 "${RIVALT_CLEARING_ELF:?current schema-7 clearing ELF}" | cut -d' ' -f1)" == d515bccfc877ce32608e6f3b6ddb022fb3defc6454f4367240a773548092a4b1 ]]
mkdir -p "$RIVALT_RUN_DIR"
node ops/local-keys.mjs --missing
args=()
roles=(clearing maker-a maker-b timed-oracle)
files=(rivalt_v03_clearing.so maker-a.so maker-b.so rivalt_v03_test_oracle.so)
for i in "${!roles[@]}"; do
  node ops/v03-local-program.mjs "${roles[i]}" "$RIVALT_RUN_DIR/${roles[i]}.json"
  elf="$RIVALT_BASE_ELFS/${files[i]}"
  if [[ "$i" == 0 ]]; then elf="${RIVALT_CLEARING_ELF:?current schema-7 clearing ELF}"; fi
  shasum -a 256 "$elf" >> "$RIVALT_RUN_DIR/genesis-executables.sha256"
  args+=(--upgradeable-program "$RIVALT_RUN_DIR/${roles[i]}.json" "$elf" .local/keys/payer.json)
done
"$RIVALT_VALIDATOR" --ledger "$RIVALT_RUN_DIR/ledger" --bind-address 127.0.0.1 --rpc-port 18121 \
  --gossip-port 18200 --faucet-port 18201 --dynamic-port-range 18210-18255 \
  --mint "$(solana-keygen pubkey .local/keys/payer.json)" "${args[@]}" --limit-ledger-size 200000 \
  --log-messages-bytes-limit 131072 --quiet > "$RIVALT_RUN_DIR/validator.log" 2>&1 &
bank=$!
venue=''
archive=''
cleanup() {
  local status=$?
  trap - EXIT INT TERM
  if [[ -n "$venue" ]]; then
    kill "$venue" 2>/dev/null || true
    wait "$venue" 2>/dev/null || true
  fi
  if [[ -n "$archive" ]]; then
    kill "$archive" 2>/dev/null || true
    wait "$archive" 2>/dev/null || true
    if ! python3 tests/rpc-contract/open-liquidity/capture.py "$RIVALT_RUN_DIR" >> "$RIVALT_RUN_DIR/archive.log" 2>&1; then
      echo "Final capture failed. See $RIVALT_RUN_DIR/archive.log. Validator PID $bank retained for recovery." >&2
      exit 1
    fi
  fi
  kill "$bank" 2>/dev/null || true
  wait "$bank" 2>/dev/null || true
  exit "$status"
}
trap cleanup EXIT
trap 'exit 0' INT TERM
ready=false
for _ in {1..120}; do
  kill -0 "$bank"
  if curl --noproxy '*' -fsS -m 1 http://127.0.0.1:18121 -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":1,"method":"getHealth"}' 2>/dev/null | rg -q '"ok"'; then
    ready=true
    break
  fi
  sleep 0.25
done
if [[ "$ready" != true ]]; then echo "Validator failed its readiness deadline" >&2; exit 1; fi
echo 100 > "$RIVALT_RUN_DIR/btc-mark"
export RIVALT_DEMO_BTC_MARK_FILE="$RIVALT_RUN_DIR/btc-mark"
python3 tests/rpc-contract/open-liquidity/capture.py "$RIVALT_RUN_DIR" --follow > "$RIVALT_RUN_DIR/archive.log" 2>&1 &
archive=$!
node --import tsx packages/local-demo/src/server.ts > "$RIVALT_RUN_DIR/venue.log" 2>&1 &
venue=$!
while kill -0 "$venue" 2>/dev/null; do
  if ! kill -0 "$archive" 2>/dev/null; then
    echo "Finalized capture stopped unexpectedly. See $RIVALT_RUN_DIR/archive.log" >&2
    exit 1
  fi
  sleep 1
done
wait "$venue"
