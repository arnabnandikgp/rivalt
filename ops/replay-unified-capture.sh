#!/usr/bin/env bash
# Replay finalized local Agave receipts into a separate private PostgreSQL instance.
set -euo pipefail
cd "$(dirname "$0")/.."
source ops/env.sh
: "${RIVALT_RUN_DIR:?native run with finalized capture}"
[[ "$RIVALT_RUN_DIR" == .local/* && -f "$RIVALT_RUN_DIR/finalized-evidence.json" ]]
database_dir=$(mktemp -d "$RIVALT_RUN_DIR/postgres-replay-XXXXXXXX")
socket_dir=$(mktemp -d /tmp/rivalt-recovery.XXXXXXXX)
initdb --username=rivalt --auth-local=trust --auth-host=scram-sha-256 -D "$database_dir" > "$database_dir.init.log"
pg_ctl -D "$database_dir" -l "$database_dir.server.log" -o "-k $socket_dir -h ''" start
trap 'pg_ctl -D "$database_dir" -m fast stop >/dev/null; rmdir "$socket_dir"' EXIT
export RIVALT_DATABASE_URL="postgresql:///postgres?host=$socket_dir&user=rivalt"
if [[ "${RIVALT_VENUE_RESTART:-}" == 1 ]]; then
  node --import tsx packages/indexer/test/venue-restart.ts prefix
  pg_ctl -D "$database_dir" -l "$database_dir.server.log" -m fast restart
  node --import tsx packages/indexer/test/venue-restart.ts resume
else
  node --import tsx packages/indexer/test/unified-recovery.ts
fi
