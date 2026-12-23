#!/usr/bin/env bash
# Local fixture only. Never submit to a remote cluster.
set -eu -o pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
: "${RIVALT_AGAVE_VALIDATOR:?Agave 4.2.2 solana-test-validator required}"
export GPR_PORT=${GPR_PORT:-21281}
python3 ops/check-ports.py "$GPR_PORT" "$((GPR_PORT+1))" "$((GPR_PORT+4))" "$((GPR_PORT+7))"
cd research/gpr2
mkdir -p target
export GPR_DIR=$(mktemp -d "$PWD/target/gpr.XXXXXX")
echo "$GPR_DIR"
"$RIVALT_AGAVE_VALIDATOR" --version | tee "$GPR_DIR/validator.version"
grep -q '4.2.2' "$GPR_DIR/validator.version"
case "${1:-bank}" in
  bank) runner=bank.ts; elf=target/deploy/rivalt_gpr2_lab.so ;;
  waterfall) runner=waterfall.ts; elf=extension/target/deploy/rivalt_gpr2_extension.so ;;
  *) exit 2 ;;
esac
node --import tsx "$runner" genesis
"$RIVALT_AGAVE_VALIDATOR" --ledger "$GPR_DIR/ledger" --bind-address 127.0.0.1 \
  --rpc-port "$GPR_PORT" --gossip-port "$((GPR_PORT+7))" --faucet-port "$((GPR_PORT+4))" \
  --dynamic-port-range "$((GPR_PORT+40))-$((GPR_PORT+80))" --account-dir "$GPR_DIR/genesis" \
  --bpf-program "$(cat "$GPR_DIR/program")" "$elf" --limit-ledger-size 100000 --quiet >"$GPR_DIR/start.log" 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true' EXIT
for i in {1..120}; do
  if ! kill -0 "$pid" 2>/dev/null; then tail -20 "$GPR_DIR/start.log"; exit 1; fi
  if curl -fsS --max-time 1 "http://127.0.0.1:$GPR_PORT" -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":1,"method":"getHealth"}' 2>/dev/null | grep -q '"ok"'; then break; fi
  sleep 0.25
done
node --import tsx "$runner" rpc
echo "Evidence in $GPR_DIR/rpc.json"
