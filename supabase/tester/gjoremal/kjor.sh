#!/bin/bash
# Prøver sjekken for samme sak mot en tom, midlertidig Postgres. Rører aldri databasen til Tor. Kjør: bash supabase/tester/gjoremal/kjor.sh
set -u
her=$(cd "$(dirname "$0")" && pwd); mig="$her/../../migrasjoner/2026-12-22-gjoremal_samme_sak.sql"; mig2="$her/../../migrasjoner/2026-12-22-gjoremal_arkivert.sql"; mig3="$her/../../migrasjoner/2026-12-22-gjoremal_gjort.sql"; mig4="$her/../../migrasjoner/2026-12-22-gjoremal_sosken.sql"
bin=$(ls -d /usr/lib/postgresql/*/bin 2>/dev/null | tail -1); dir=$(mktemp -d /tmp/gjoremal-test.XXXXXX); som=""
if [ "$(id -u)" = 0 ]; then chown postgres "$dir"; som="runuser -u postgres --"; fi
cd "$dir" || exit 1
$som "$bin/initdb" -D "$dir/d" -U postgres --auth=trust >/dev/null || exit 1
$som "$bin/pg_ctl" -D "$dir/d" -o "-k $dir -c listen_addresses='' -c fsync=off" -l "$dir/logg" -w start >/dev/null || exit 1
trap '$som "$bin/pg_ctl" -D "$dir/d" -m immediate stop >/dev/null; rm -rf "$dir"' EXIT
# Instruksene (do-blokken nederst) finnes ikke i testbasen, så bare funksjonen kjøres
sed '/^-- Instruksene/,$d' "$mig3" > "$dir/gjort.sql"
if psql -h "$dir" -U postgres -q -v ON_ERROR_STOP=1 -f "$her/grunnlag.sql" -f "$mig" -f "$mig2" -f "$dir/gjort.sql" -f "$mig4" -f "$her/test.sql"; then echo "GRØNT"; else echo "RØDT"; exit 1; fi
