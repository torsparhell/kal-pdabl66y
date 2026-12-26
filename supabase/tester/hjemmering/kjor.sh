#!/bin/bash
# Prøver Hjemme-ringen og bonusen «Hjemme-målet nådd» mot en tom, midlertidig Postgres med oppdiktede data.
# Rører aldri databasen til Tor. Kjør: bash supabase/tester/hjemmering/kjor.sh   (krever postgres 16 eller nyere)
# Viser først at prøvene blir RØDE med funksjonene slik de var før 26.12.2026, og så GRØNNE med migrasjonen.
set -u
her=$(cd "$(dirname "$0")" && pwd); mig="$her/../../migrasjoner/2026-12-26-hjemme_ring_bonus.sql"
bin=$(ls -d /usr/lib/postgresql/*/bin 2>/dev/null | tail -1); [ -n "$bin" ] || bin=$(dirname "$(command -v postgres)")
dir=$(mktemp -d /tmp/hjemmering-test.XXXXXX); som=""
if [ "$(id -u)" = 0 ]; then chown postgres "$dir"; som="runuser -u postgres --"; fi
cd "$dir" || exit 1
$som "$bin/initdb" -D "$dir/d" -U postgres --auth=trust >/dev/null || exit 1
$som "$bin/pg_ctl" -D "$dir/d" -o "-k $dir -c listen_addresses='' -c jit=off -c fsync=off" -l "$dir/logg" -w start >/dev/null || exit 1
trap '$som "$bin/pg_ctl" -D "$dir/d" -m immediate stop >/dev/null; rm -rf "$dir"' EXIT
p() { psql -h "$dir" -U postgres -q -v ON_ERROR_STOP=1 "$@"; }
feil=0
p -c "create role anon" -c "create role authenticated" -c "create role service_role" || exit 1
ny_base() { p -c "drop database if exists t" -c "create database t" && p -d t -f "$her/grunnlag.sql" >/dev/null; }

# Før migrasjonen: hver prøve for seg skal slå ut (ellers prøver den ingenting)
for nr in 1 2 3 5; do
  ny_base || exit 1
  awk -v nr="$nr" '/^-- [0-9]\)/{med = ($2 == nr ")")} /^-- [0-9]\)/ || med || !sett {print} /^insert into tasks/{getline; print; sett=1}' "$her/test.sql" >"$dir/en.sql"
  if p -d t -f "$dir/en.sql" >"$dir/ut" 2>&1; then echo "RØDT: prøve $nr slo ikke ut på den gamle koden"; feil=1
  elif grep -q 'FEIL: ' "$dir/ut"; then echo "FØR:   $(grep -o 'FEIL: .*' "$dir/ut" | head -1)"
  else echo "RØDT: prøve $nr feilet av en annen grunn"; tail -3 "$dir/ut"; feil=1; fi
done

ny_base || exit 1
if p -d t -f "$mig" >/dev/null && p -d t -f "$her/test.sql" >"$dir/ut" 2>&1; then echo "ETTER: GRØNT, alle prøvene"; else echo "ETTER: RØDT"; grep "ERROR\|FEIL" "$dir/ut"; feil=1; fi
exit $feil
