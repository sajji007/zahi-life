#!/usr/bin/env bash
# Runs the migrations and RLS checks against a throwaway local Postgres.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
bin="$(ls -d /usr/lib/postgresql/*/bin | tail -1)"
tmp="$(mktemp -d)"
trap '"$bin/pg_ctl" -D "$tmp/data" stop -m fast >/dev/null 2>&1 || true; rm -rf "$tmp"' EXIT
run() { if [ "$(id -u)" = 0 ]; then su postgres -s /bin/bash -c "$*"; else bash -c "$*"; fi; }
chmod 777 "$tmp"
run "'$bin/initdb' -D '$tmp/data' -A trust -U postgres >/dev/null"
run "'$bin/pg_ctl' -D '$tmp/data' -o '-k $tmp -p 54329 -c listen_addresses=' -l '$tmp/log' start >/dev/null"
psql_() { run "psql -h '$tmp' -p 54329 -U postgres -v ON_ERROR_STOP=1 -q $*"; }
psql_ "-f '$here/auth_stub.sql'"
for f in "$here"/../migrations/*.sql; do psql_ "-f '$f'"; done
psql_ "-f '$here/rls_test.sql'"
psql_ "-f '$here/family_sync_test.sql'"
