#!/bin/bash
# Prøver databasedelen av «bilen og de låste radene i Hjemme» mot en tom, midlertidig Postgres. Rører aldri databasen til Tor.
#   bash supabase/tester/hjem-bil/kjor.sh      (krever postgres 16 eller nyere)
set -u
her=$(cd "$(dirname "$0")" && pwd); m="$her/../../migrasjoner"; mig="$m/2026-12-28-hjem_bil_uten_knapp.sql"; rader="$m/2026-12-28-hjem_innstillinger_laaste_rader.sql"
bin=$(ls -d /usr/lib/postgresql/*/bin 2>/dev/null | tail -1); [ -n "$bin" ] || bin=$(dirname "$(command -v postgres)")
dir=$(mktemp -d /tmp/hjem-bil-test.XXXXXX); som=""
if [ "$(id -u)" = 0 ]; then chown postgres "$dir"; som="runuser -u postgres --"; fi
cd "$dir" || exit 1
$som "$bin/initdb" -D "$dir/d" -U postgres --auth=trust >/dev/null || exit 1
$som "$bin/pg_ctl" -D "$dir/d" -o "-k $dir -c listen_addresses='' -c fsync=off" -l "$dir/logg" -w start >/dev/null || exit 1
trap '$som "$bin/pg_ctl" -D "$dir/d" -m immediate stop >/dev/null; rm -rf "$dir"' EXIT
p() { psql -h "$dir" -U postgres -q -v ON_ERROR_STOP=1 "$@"; }
# To ganger: migrasjonen skal tåle å kjøres igjen
if p -f "$her/grunnlag.sql" -f "$mig" -f "$mig" -f "$rader" >/dev/null && p -f "$her/test.sql" >/dev/null; then echo "GRØNT: hjem-bil"; else echo "RØDT: hjem-bil"; exit 1; fi
