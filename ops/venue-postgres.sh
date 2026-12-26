# Sourced for local fixtures only. Call stop_venue_postgres in the caller's exit trap.
pgdata="$RIVALT_RUN_DIR/postgres"
stop_venue_postgres() {
  if [[ -f "$pgdata/postmaster.pid" ]]; then pg_ctl -D "$pgdata" -m fast stop >/dev/null; fi
  if [[ -n "${socket_dir:-}" ]]; then rmdir "$socket_dir" || true; fi
}
pg_ctl --version > "$RIVALT_RUN_DIR/postgres-version.txt"
initdb --username=rivalt --auth-local=trust --auth-host=scram-sha-256 -D "$pgdata" > "$RIVALT_RUN_DIR/initdb.log"
# The private socket directory avoids Unix socket path length limits in nested worktrees.
socket_dir=$(mktemp -d /tmp/rivalt-unified-pg.XXXXXXXX)
pg_ctl -D "$pgdata" -l "$RIVALT_RUN_DIR/postgres.log" -o "-k $socket_dir -h '' -p $RIVALT_PG_PORT" start
export PGHOST="$socket_dir" PGPORT="$RIVALT_PG_PORT" PGUSER=rivalt
createdb rivalt
export DATABASE_URL="postgresql:///rivalt?host=$socket_dir&port=$PGPORT&user=rivalt"
export RIVALT_DATABASE_URL="$DATABASE_URL"
