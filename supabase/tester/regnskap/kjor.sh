#!/bin/bash
# Prøver bilagsraden (regnskap_bilag_info) mot en tom, midlertidig Postgres med oppdiktede bilag. Rører aldri databasen til Tor.
# Kjør: bash supabase/tester/regnskap/kjor.sh      BILAG_SQL=<fil>: en annen fil med funksjonen (for å se prøven bli rød)
set -u
her=$(cd "$(dirname "$0")" && pwd); kilde="${BILAG_SQL:-$her/../../../regnskap-ios/supabase/sql/bilag_info.sql}"
bin=$(ls -d /usr/lib/postgresql/*/bin 2>/dev/null | tail -1); dir=$(mktemp -d /tmp/regnskap-test.XXXXXX); som=""
# Bare selve funksjonen fra fila (resten er tabeller og andre funksjoner som ikke trengs her)
awk '/^create or replace function public.regnskap_bilag_info\(\)/ { med = 1 } med { print } med && /^\$\$;/ { exit }' "$kilde" > "$dir/funksjon.sql"
[ -s "$dir/funksjon.sql" ] || { echo "RØDT: fant ikke regnskap_bilag_info i $kilde"; exit 1; }
chmod a+rx "$dir"; chmod a+r "$dir/funksjon.sql"
if [ "$(id -u)" = 0 ]; then chown postgres "$dir"; som="runuser -u postgres --"; fi
cd "$dir" || exit 1
$som "$bin/initdb" -D "$dir/d" -U postgres --auth=trust >/dev/null || exit 1
$som "$bin/pg_ctl" -D "$dir/d" -o "-k $dir -c listen_addresses='' -c fsync=off" -l "$dir/logg" -w start >/dev/null || exit 1
trap '$som "$bin/pg_ctl" -D "$dir/d" -m immediate stop >/dev/null; rm -rf "$dir"' EXIT
if psql -h "$dir" -U postgres -q -o /dev/null -v ON_ERROR_STOP=1 -f "$her/grunnlag.sql" -f "$dir/funksjon.sql" -f "$her/test.sql"; then echo "GRØNT"; else echo "RØDT"; exit 1; fi
