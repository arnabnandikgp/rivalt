#!/usr/bin/env bash
# Private native Agave bank. Starts the stock venue fixture, funded through real SPL instructions.
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
: "${PL_VALIDATOR:?Agave 4.2.2 native validator}" "${PL_CONTROL_ELFS:?schema-7 qualification artifacts}" "${PL_RUN:?fresh .local/ directory}"
[[ "$PL_RUN" == .local/* && ! -e "$PL_RUN" ]]
"$PL_VALIDATOR" --version | rg '^solana-test-validator 4\.2\.2'
python3 ops/check-ports.py 18121 18122 18124 18200 18201
(cd "$PL_CONTROL_ELFS" && shasum -a 256 -c "$OLDPWD/docs/verification/unified/artifacts.sha256")
mkdir -p "$PL_RUN"
node ops/local-keys.mjs --missing
args=()
roles=(clearing maker-a maker-b timed-oracle)
files=(rivalt_v03_clearing.so maker-a.so maker-b.so rivalt_v03_test_oracle.so)
for i in "${!roles[@]}"; do
  node ops/v03-local-program.mjs "${roles[i]}" "$PL_RUN/${roles[i]}.json"
  elf="$PL_CONTROL_ELFS/${files[i]}"
  if [[ "$i" == 0 && -n "${PL_RESEARCH_CLEARING:-}" ]]; then elf="$PL_RESEARCH_CLEARING"; fi
  shasum -a 256 "$elf" >> "$PL_RUN/genesis-executables.sha256"
  args+=(--upgradeable-program "$PL_RUN/${roles[i]}.json" "$elf" .local/keys/payer.json)
done
"$PL_VALIDATOR" --ledger "$PL_RUN/ledger" --bind-address 127.0.0.1 --rpc-port 18121 \
  --gossip-port 18200 --faucet-port 18201 --dynamic-port-range 18210-18255 \
  --mint "$(solana-keygen pubkey .local/keys/payer.json)" "${args[@]}" --limit-ledger-size 10000 \
  --log-messages-bytes-limit 131072 --quiet > "$PL_RUN/validator.log" 2>&1 &
bank=$!
venue=''
demo=''
cleanup() {
  if [[ -n "$venue" ]]; then kill "$venue" 2>/dev/null || true; fi
  kill "$bank" 2>/dev/null || true
  wait || true
  if [[ -n "$demo" ]]; then rm -f "$demo"; fi
}
trap cleanup EXIT
trap 'exit 130' INT TERM
for _ in {1..120}; do
  kill -0 "$bank"
  if curl --noproxy '*' -fsS -m 1 http://127.0.0.1:18121 -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":1,"method":"getHealth"}' 2>/dev/null | rg -q '"ok"'; then break; fi
  sleep 0.25
done
entry=packages/local-demo/src/server.ts
if [[ "${PL_SHORT_ETH:-0}" == 1 || "${PL_STRESS_MARK:-0}" == 1 ]]; then
  demo=$(mktemp packages/local-demo/src/.pl-server-XXXXXX)
  mv "$demo" "$demo.ts"
  demo="$demo.ts"
  if [[ "${PL_SHORT_ETH:-0}" == 1 ]]; then
    sed -e 's/compressed: false/compressed: id === 1/' -e 's/}, 10_000);/}, 1000);/' -e 's/anchor + BigInt(i)/(id === 1 ? anchor + 2n : anchor + BigInt(i))/g' "$entry" > "$demo"
  else
    sed 's/}, 10_000);/}, 1000);/' "$entry" > "$demo"
  fi
  if [[ "${PL_STRESS_MARK:-0}" == 1 ]]; then
    echo 100 > "$PL_RUN/btc-mark"
    python3 - "$demo" <<'PYMARK'
import sys
from pathlib import Path
p=Path(sys.argv[1])
s=p.read_text()
hook="price: anchor * 1_000_000n,"
assert s.count(hook)==1
s=s.replace(hook, "price: (id === 0 ? readStressMark() : anchor) * 1_000_000n,")
s+="\nfunction readStressMark() { const n = BigInt(readFileSync(process.env.PL_RUN + '/btc-mark', 'utf8').trim()); if (n < 1n || n > 1000n) throw Error('local test mark out of range'); return n; }\n"
p.write_text(s)
PYMARK
  fi
  entry="$demo"
fi
node --import tsx "$entry" > "$PL_RUN/venue.log" 2>&1 &
venue=$!
wait "$venue"
