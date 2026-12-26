#!/bin/bash
# Prøver når «Ring meg» slår seg på av seg selv, mot en tom, midlertidig Postgres. Rører aldri databasen til Tor.
# Kjør: bash supabase/tester/ring/kjor.sh   (med en eldre migrasjon som første argument for å se at prøven fanger feilen)
set -u
her=$(cd "$(dirname "$0")" && pwd); mig="${1:-$her/../../migrasjoner/2026-12-26-gjoreliste-ring-aldri-fra-epost.sql}"
mig=$(cd "$(dirname "$mig")" && pwd)/$(basename "$mig")
bin=$(ls -d /usr/lib/postgresql/*/bin 2>/dev/null | tail -1); dir=$(mktemp -d /tmp/ring-test.XXXXXX); som=""
if [ "$(id -u)" = 0 ]; then chown postgres "$dir"; som="runuser -u postgres --"; fi
cd "$dir" || exit 1
$som "$bin/initdb" -D "$dir/d" -U postgres --auth=trust >/dev/null || exit 1
$som "$bin/pg_ctl" -D "$dir/d" -o "-k $dir -c listen_addresses='' -c fsync=off" -l "$dir/logg" -w start >/dev/null || exit 1
trap '$som "$bin/pg_ctl" -D "$dir/d" -m immediate stop >/dev/null; rm -rf "$dir"' EXIT
cat > "$dir/grunnlag.sql" <<'SQL'
create role anon; create role authenticated;
create table public.tasks (id text primary key, t text, w text, src jsonb, ring boolean);
SQL
# Den første migrasjonen lager kolonnen og triggeren; den nye bytter bare funksjonen
forst="$her/../../migrasjoner/2026-12-23-gjoreliste-ring.sql"
if psql -h "$dir" -U postgres -q -v ON_ERROR_STOP=1 -f "$dir/grunnlag.sql" -f "$forst" -f "$mig" -f "$her/test.sql" >/dev/null; then echo "GRØNT"; else echo "RØDT"; exit 1; fi
