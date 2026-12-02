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
python3 ops/check-ports.py "$RIVALT_RPC_PORT" "$RIVALT_WS_PORT" "$RIVALT_PG_PORT"
container system status >/dev/null
mkdir -p "$RIVALT_RUN_DIR"
node ops/local-keys.mjs --missing
node --input-type=module - "$RIVALT_RUN_DIR" <<'JS'
import {createHash,createPrivateKey,createPublicKey} from 'node:crypto';
import {writeFileSync} from 'node:fs';
const seed=createHash('sha256').update('rivalt/v0.3/local-only/clearing').digest();
const key=createPrivateKey({format:'der',type:'pkcs8',key:Buffer.concat([Buffer.from('302e020100300506032b657004220420','hex'),seed])});
const pub=createPublicKey(key).export({format:'der',type:'spki'}).subarray(-32);
writeFileSync(process.argv[2]+'/program.json',JSON.stringify([...seed,...pub]),{flag:'wx',mode:0o600});
JS
test "$(solana-keygen pubkey "$RIVALT_RUN_DIR/program.json")" = 'CgLT2AgsUKz5jwJLrKw2FbjKpFAecbXM32Kxap4wBF8p'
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
solana-keygen new --silent --no-bip39-passphrase --outfile "$RIVALT_RUN_DIR/buffer.json" >/dev/null
solana program deploy "$RIVALT_V03_ELF" --buffer "$RIVALT_RUN_DIR/buffer.json" \
  --program-id "$RIVALT_RUN_DIR/program.json" --keypair .local/keys/payer.json --url "$RIVALT_RPC_URL" \
  --use-rpc --max-sign-attempts 20 --output json > "$RIVALT_RUN_DIR/deployment.json"
solana program dump 'CgLT2AgsUKz5jwJLrKw2FbjKpFAecbXM32Kxap4wBF8p' "$RIVALT_RUN_DIR/deployed.so" --url "$RIVALT_RPC_URL"
cmp "$RIVALT_V03_ELF" "$RIVALT_RUN_DIR/deployed.so"
source ops/postgres.sh
node --import tsx tests/rpc-contract/v03-custody.ts rpc
node --import tsx packages/indexer/test/v03-custody-replay.ts
printf 'Signed custody evidence in %s\n' "$RIVALT_RUN_DIR"
