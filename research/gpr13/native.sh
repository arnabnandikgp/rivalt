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
(cd target/gpr13 && shasum -a 256 -c artifacts.sha256)
"$RIVALT_AGAVE_VALIDATOR" --version |tee "$dir/validator.txt" |grep -q '4.2.2 (src:c9c6f328;'
solana-keygen new --silent --no-bip39-passphrase -o "$dir/payer.json"
export GPR13_ID="$(solana-keygen pubkey target/gpr13/gpr13_bank-keypair.json)"
"$RIVALT_AGAVE_VALIDATOR" --ledger "$dir/ledger" --bind-address 127.0.0.1 --rpc-port "$port" \
 --gossip-port "$((port+7))" --faucet-port "$((port+4))" --dynamic-port-range "$((port+40))-$((port+80))" \
 --mint "$(solana-keygen pubkey "$dir/payer.json")" --upgradeable-program "$GPR13_ID" target/gpr13/gpr13_bank.so .local/"$1"/payer.json \
 --limit-ledger-size 100000 --quiet >"$dir/startup.log" 2>&1 &
pid=$!
cleanup() { kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; }
trap cleanup EXIT
for i in {1..140}; do
 kill -0 "$pid"
 if curl -fsS --max-time 1 "$RIVALT_RPC_URL" -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":1,"method":"getHealth"}' 2>/dev/null |grep -q '"ok"'; then break; fi
 sleep 0.25
done
grep -q 'block-production-method: central-scheduler-greedy' "$dir/ledger/validator.log"
solana program dump "$GPR13_ID" "$dir/loaded.so" --url "$RIVALT_RPC_URL"
cmp "$dir/loaded.so" target/gpr13/gpr13_bank.so
shasum -a 256 "$RIVALT_AGAVE_VALIDATOR" "$dir/loaded.so" >"$dir/pins"
shift 2
for case in "$@"; do
  [[ "$case" =~ ^[0-9]+-[0-9]+$ ]]
  node --import tsx tests/rpc-contract/gpr13.ts "$case" >"$dir/$case.log" 2>&1 || { tail -24 "$dir/$case.log"; exit 1; }
  tail -1 "$dir/$case.log"
done
