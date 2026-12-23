#!/usr/bin/env bash
# Keep an actual pending market while the release paths on other markets run.
set -euo pipefail
cd "$(dirname "$0")/../.."
source ops/env.sh
name="${1:?run directory}"
[[ "$name" =~ ^[a-zA-Z0-9_-]+$ ]]
socket_dir=$(mktemp -d /tmp/rivalt-gpr4.XXXXXXXX)
db="$PWD/target/postgres-$name"
initdb --username=rivalt --auth-local=trust --auth-host=scram-sha-256 -D "$db" > "$db.log"
pg_ctl -D "$db" -l "$db.server.log" -o "-k $socket_dir -h ''" start
trap 'pg_ctl -D "$db" -m fast stop >/dev/null; rmdir "$socket_dir"' EXIT
export PGHOST="$socket_dir" PGUSER=rivalt PGPORT=5432
createdb rivalt
export RIVALT_DATABASE_URL="postgresql:///rivalt?host=$socket_dir&port=$PGPORT&user=rivalt"
export RIVALT_GPR4_CONTROLS=1 RIVALT_V03_ADL=1
bash research/gpr4/native.sh pilot 6 "$name" "${2:?port}" 91
