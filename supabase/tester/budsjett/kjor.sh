#!/bin/bash
# Prøver paringen av egne overføringer, kortreglene, «venter på faktura» og live-signalet mot en tom, midlertidig Postgres med oppdiktede data.
# Rører aldri databasen til Tor. Kjør: bash supabase/tester/budsjett/kjor.sh
set -u
her=$(cd "$(dirname "$0")" && pwd); mig="$her/../../migrasjoner"
bin=$(ls -d /usr/lib/postgresql/*/bin 2>/dev/null | tail -1); dir=$(mktemp -d /tmp/budsjett-test.XXXXXX); som=""
if [ "$(id -u)" = 0 ]; then chown postgres "$dir"; som="runuser -u postgres --"; fi
cd "$dir" || exit 1
$som "$bin/initdb" -D "$dir/d" -U postgres --auth=trust >/dev/null || exit 1
$som "$bin/pg_ctl" -D "$dir/d" -o "-k $dir -c listen_addresses='' -c fsync=off" -l "$dir/logg" -w start >/dev/null || exit 1
trap '$som "$bin/pg_ctl" -D "$dir/d" -m immediate stop >/dev/null; rm -rf "$dir"' EXIT
if psql -h "$dir" -U postgres -q -o /dev/null -v ON_ERROR_STOP=1 -f "$her/grunnlag.sql" -f "$mig/2026-12-25-budsjett_egne_overforinger.sql" \
  -f "$mig/2026-12-25-budsjett_prognose_forslag.sql" -f "$mig/2026-12-25-budsjett_live_signal.sql" -f "$her/test.sql"; then echo "GRØNT"; else echo "RØDT"; exit 1; fi

# «Venter på faktura» (26.12.2026): to hentinger samtidig skal ikke dele den samme kortregningen to ganger. Den første holder
# transaksjonen åpen i to sekunder, den andre starter imens. FAKTURA_SQL: en annen fil med funksjonene (for å se prøven bli rød).
p() { psql -h "$dir" -U postgres -q -o /dev/null -v ON_ERROR_STOP=1 "$@"; }
p -f "${FAKTURA_SQL:-$mig/2026-12-26-budsjett_venter_faktura.sql}" -f "$her/faktura.sql" || { echo "RØDT (faktura: oppsett)"; exit 1; }
p -c "begin; select budsjett.autokategoriser(); select pg_sleep(2); commit;" & forste=$!
sleep 0.7
p -c "select budsjett.autokategoriser();" || { echo "RØDT (faktura: andre henting)"; exit 1; }
wait $forste || { echo "RØDT (faktura: første henting)"; exit 1; }
if p -f "$her/faktura-etter.sql"; then echo "GRØNT (faktura)"; else echo "RØDT (faktura)"; exit 1; fi
