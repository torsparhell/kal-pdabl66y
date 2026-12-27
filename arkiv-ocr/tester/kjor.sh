#!/bin/bash
# Prøver hele veien for arkivleseren med oppdiktede filer: kjor.py (den ekte) → Edge-funksjonen (den ekte koden) → en tom, midlertidig Postgres,
# og en falsk Google. Rører aldri Tors data, Google eller GitHub. Trenger Deno, Postgres og nett til npm (pakken postgres).
#   DENO=<deno> bash arkiv-ocr/tester/kjor.sh
set -euo pipefail
her=$(cd "$(dirname "$0")" && pwd); rot="$her/../.."; mig="$rot/supabase/migrasjoner"
bash "$her/oppsett_test.sh"
bin=$(ls -d /usr/lib/postgresql/*/bin | tail -1); dir=$(mktemp -d /tmp/arkiv-direkte-test.XXXXXX); som=()
if [ "$(id -u)" = 0 ]; then chown postgres "$dir"; som=(runuser -u postgres --); fi
edge=""; trap '[ -z "$edge" ] || kill "$edge" 2>/dev/null || true; (cd /; "${som[@]}" "$bin/pg_ctl" -D "$dir/d" -m immediate stop >/dev/null 2>&1) || true; rm -rf "$dir"' EXIT
cd "$dir"
port=$((20000 + RANDOM % 20000))
"${som[@]}" "$bin/initdb" -D "$dir/d" -U postgres --auth=trust -E UTF8 --locale=C.UTF-8 >/dev/null
"${som[@]}" "$bin/pg_ctl" -D "$dir/d" -o "-k $dir -p $port -c listen_addresses=127.0.0.1 -c fsync=off" -l "$dir/logg" -w start >/dev/null
# Migrasjonene uten betydningssøk og selve søket (trenger utvidelser som ikke finnes her)
sed -e '/create extension/d' -e '/embedding/d' -e '/^-- SØK\./,$d' "$mig/2026-12-21-arkiv_skjema.sql" | sed -e '/backup.brukerskjema() returns/,/^\$\$;/d' -e '/brukerskjema/d' > skjema.sql
sed -e '/^-- ---------- Søket/,$d' "$mig/2026-12-23-arkiv_ocr.sql" > ocr.sql
psql -h "$dir" -p "$port" -U postgres -q -v ON_ERROR_STOP=1 -f "$her/grunnlag.sql" -f skjema.sql -f "$mig/2026-12-22-arkiv_pumpe.sql" -f ocr.sql -f "$mig/2026-12-25-arkiv_prov_igjen.sql" \
  -f "$mig/2026-12-27-arkiv_direkte.sql" -f "$mig/2026-12-27-arkiv_direkte.sql" >/dev/null 2>psql.logg || { cat psql.logg; exit 1; }
export TESTER_TMP="$dir" PG="postgres://postgres@127.0.0.1:$port/postgres" EDGE_PORT=$((port + 1)) GOOGLE_PORT=$((port + 2)) NO_COLOR=1
"${DENO:-deno}" run --quiet --no-lock --no-check --node-modules-dir=none --allow-all "$her/edge_tjener.ts" > edge.logg 2>&1 & edge=$!
for _ in $(seq 60); do grep -q klar edge.logg && break; kill -0 "$edge" 2>/dev/null || break; sleep 1; done
grep -q klar edge.logg || { cat edge.logg; exit 1; }
PYTHONDONTWRITEBYTECODE=1 PSQL="psql -h $dir -p $port -U postgres" python3 "$her/kjor_test.py" || { tail -20 edge.logg; exit 1; }
echo GRØNT
