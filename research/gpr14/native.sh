#!/usr/bin/env bash
# Isolated local bank only. Each run creates its own identity and fails on reuse.
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
: "${RIVALT_AGAVE_VALIDATOR:?instrumented validator required}"
[[ "${1:?run name}" =~ ^[a-zA-Z0-9_-]+$ && "${2:?port}" =~ ^[0-9]+$ ]]
port=$2
export RIVALT_RUN_DIR=".local/$1"
dir=$RIVALT_RUN_DIR
test ! -e "$dir"
mkdir "$dir"
export RIVALT_RPC_URL="http://127.0.0.1:$port" RIVALT_AGAVE_QUEUE_TRACE="$PWD/$dir/scheduler.trace"
python3 ops/check-ports.py "$port" "$((port+1))" "$((port+4))" "$((port+7))"
artifacts=target/gpr14
if [[ "${GPR14_MODE:-normal}" == bridge ]]; then artifacts=target/gpr14-bridge; fi
(cd "$artifacts" && shasum -a 256 -c artifacts.sha256)
"$RIVALT_AGAVE_VALIDATOR" --version |tee "$dir/validator.txt" |grep -q '4.2.2 (src:c9c6f328;'
solana-keygen new --silent --no-bip39-passphrase -o "$dir/payer.json"
export GPR14_ID="$(solana-keygen pubkey "$artifacts"/gpr14_bank-keypair.json)"
"$RIVALT_AGAVE_VALIDATOR" --ledger "$dir/ledger" --bind-address 127.0.0.1 --rpc-port "$port" \
 --gossip-port "$((port+7))" --faucet-port "$((port+4))" --dynamic-port-range "$((port+40))-$((port+80))" \
 --mint "$(solana-keygen pubkey "$dir/payer.json")" --upgradeable-program "$GPR14_ID" "$artifacts"/gpr14_bank.so .local/"$1"/payer.json \
 --limit-ledger-size 8000 --quiet >"$dir/startup.log" 2>&1 &
pid=$!
cleanup() { kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; }
trap cleanup EXIT
for i in {1..140}; do
 kill -0 "$pid"
 if curl -fsS --max-time 1 "$RIVALT_RPC_URL" -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":1,"method":"getHealth"}' 2>/dev/null |grep -q '"ok"'; then break; fi
 sleep 0.25
done
grep -q 'block-production-method: central-scheduler-greedy' "$dir/ledger/validator.log"
solana program dump "$GPR14_ID" "$dir/loaded.so" --url "$RIVALT_RPC_URL"
cmp "$dir/loaded.so" "$artifacts"/gpr14_bank.so
shasum -a 256 "$RIVALT_AGAVE_VALIDATOR" "$dir/loaded.so" >"$dir/pins"
shift 2
width=${GPR14_WORKERS:-1}
[[ "$width" =~ ^[1-4]$ ]]
# Independent books use unique addresses. Throttle clients per disposable genesis.
while (( $# )); do
  cases=()
  jobs_pending=()
  while (( $# && ${#cases[@]} < width )); do
    tag="$1"
    shift
    [[ "$tag" =~ ^[0-9]+-[0-9]+$ ]]
    cases+=("$tag")
    node --import tsx tests/rpc-contract/gpr14.ts "$tag" >"$dir/$tag.log" 2>&1 &
    jobs_pending+=("$!")
  done
  fail=0
  for index in "${!jobs_pending[@]}"; do
    log="$dir/${cases[$index]}.log"
    if wait "${jobs_pending[$index]}"; then tail -1 "$log"
    else tail -24 "$log"; fail=1
    fi
  done
  (( fail == 0 )) || exit 1
done
