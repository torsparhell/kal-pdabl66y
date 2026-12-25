#!/bin/bash
# Prøver paringen av egne overføringer, kortreglene og live-signalet mot en tom, midlertidig Postgres med oppdiktede data.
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
