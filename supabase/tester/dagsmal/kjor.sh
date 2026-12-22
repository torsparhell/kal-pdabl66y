#!/bin/bash
# Prøver dagsmålsmodellen mot en tom, midlertidig Postgres med oppdiktede data. Rører aldri databasen til Tor.
# Kjør: bash supabase/tester/dagsmal/kjor.sh            (krever postgres 16 eller nyere på maskinen)
set -u
her=$(cd "$(dirname "$0")" && pwd); mig="$her/../../migrasjoner/2026-12-22-dagsmal_modell_skygge.sql"; mig2="$her/../../migrasjoner/2026-12-22-dagsmal_reserve_melder.sql"
bin=$(ls -d /usr/lib/postgresql/*/bin 2>/dev/null | tail -1); [ -n "$bin" ] || bin=$(dirname "$(command -v postgres)")
dir=$(mktemp -d /tmp/dagsmal-test.XXXXXX); som=""
if [ "$(id -u)" = 0 ]; then chown postgres "$dir"; som="runuser -u postgres --"; fi
cd "$dir" || exit 1
$som "$bin/initdb" -D "$dir/d" -U postgres --auth=trust >/dev/null || exit 1
$som "$bin/pg_ctl" -D "$dir/d" -o "-k $dir -c listen_addresses='' -c jit=off -c fsync=off" -l "$dir/logg" -w start >/dev/null || exit 1
trap '$som "$bin/pg_ctl" -D "$dir/d" -m immediate stop >/dev/null; rm -rf "$dir"' EXIT
p() { psql -h "$dir" -U postgres -q -v ON_ERROR_STOP=1 "$@"; }
feil=0
ny_base() { p -c "drop database if exists t" -c "create database t" && p -d t -f "$her/grunnlag.sql" -f "$her/data.sql" -f "$mig" -f "$mig2" >/dev/null; }

ny_base || exit 1
if p -d t -f "$her/test.sql" -f "$her/../../migrasjoner/2026-12-22-dagsmal_trapp.sql" -f "$her/trapp.sql"; then echo "GRØNT: alle testene"; else echo "RØDT: testene"; feil=1; fi

# Testene må selv kunne bli røde: legg feilen med dobbelt husarbeid (15.–22.12.2026) tilbake og krev at de slår ut
ny_base || exit 1
p -d t <<'SQL' || exit 1
do $$ declare d text; begin
  d := pg_get_functiondef('public.gjoreliste_status(date)'::regprocedure);
  if position(' - (lose.j->>''husarbeid'')::int' in d) = 0 then raise exception 'fant ikke stedet'; end if;
  execute replace(d, ' - (lose.j->>''husarbeid'')::int', '');
end $$;
SQL
if p -d t -f "$her/test.sql" >"$dir/ut" 2>&1; then echo "RØDT: dobbelt husarbeid ble ikke oppdaget"; feil=1
elif grep -q "ERROR:.*husarbeid talt likt" "$dir/ut"; then echo "GRØNT: dobbelt husarbeid gir rødt"
else echo "RØDT: feilet av en annen grunn enn husarbeid"; tail -3 "$dir/ut"; feil=1; fi
exit $feil
