#!/usr/bin/env bash
# Prøver migrasjonene for nødbremsen på byggingen og nye apper (23.12.2026) mot en tom, midlertidig Postgres med oppdiktede data, og at de lar seg angre.
#   bash trening/tester/db/kjor.sh
set -euo pipefail
her=$(cd "$(dirname "$0")" && pwd); rot="$her/../../.."; mig="$rot/supabase/migrasjoner"
bin=$(ls -d /usr/lib/postgresql/*/bin 2>/dev/null | tail -1); [ -n "$bin" ] || bin=$(dirname "$(command -v postgres)")
dir=$(mktemp -d /tmp/elisabeth-db.XXXXXX); som=""; if [ "$(id -u)" = 0 ]; then chown postgres "$dir"; som="runuser -u postgres --"; fi
cd "$dir"
$som "$bin/initdb" -D "$dir/d" -U postgres --auth=trust >/dev/null
$som "$bin/pg_ctl" -D "$dir/d" -o "-k $dir -c listen_addresses='' -c fsync=off" -l "$dir/logg" -w start >/dev/null
trap '$som "$bin/pg_ctl" -D "$dir/d" -m immediate stop >/dev/null; rm -rf "${dir:?}"' EXIT
p() { psql -h "$dir" -U postgres -q -v ON_ERROR_STOP=1 "$@"; }
# Funksjonene slik de er i databasen: fra migrasjonene, med applista fra mat_app.sql
python3 - "$mig" > "$dir/funksjoner.sql" <<'P'
import pathlib, re, sys
m = pathlib.Path(sys.argv[1])
h = (m / "2026-12-22-elisabeth-huskeliste.sql").read_text()
h = re.search(r"create or replace function public\.elisabeth_husk_endre.*?\nend \$\$;", h, re.S)[0].replace("'hard75', 'symptomer']", "'hard75', 'symptomer', 'mat']")
v = (m / "2026-12-22-elisabeth-vakt-data.sql").read_text().replace("('loft','hard75','symptomer')", "('loft','hard75','symptomer','mat')")
print(h); print(v)
P
fasit() { p -Atc "select string_agg(d, chr(10) order by d) from (select pg_get_functiondef(oid) d from pg_proc where pronamespace in ('public'::regnamespace, 'backup'::regnamespace) union all select pg_get_viewdef(c.oid) || coalesce(c.reloptions::text, '') from pg_class c where c.relkind = 'v' and c.relnamespace = 'public'::regnamespace union all select pg_get_triggerdef(oid) from pg_trigger where not tgisinternal union all select conname || regexp_replace(pg_get_constraintdef(oid), '\s+', ' ', 'g') from pg_constraint where connamespace='public'::regnamespace union all select policyname || with_check from pg_policies union all select table_name || column_name from information_schema.columns where table_schema='public') x" "$@"; }
sett_opp() { p -c "drop database if exists t with (force)" -c "create database t"; for r in anon authenticated service_role kjoring; do p -c "drop role if exists $r"; done; p -d t -f "$her/grunnlag.sql" -f "$dir/funksjoner.sql" -f "$her/vern.sql"; }
migrer() { p -d t -1 -f "$mig/2026-12-23-elisabeth-byggsperre.sql"; }
sett_opp 2>/dev/null; fasit -d t > "$dir/for"; migrer 2>/dev/null
p -d t -f "$her/prove.sql" 2>&1 >/dev/null | sed -E 's/^psql:[^ ]* (NOTICE:  )?//'
# Står noen og bruker vaner_oppsett, gir migrasjonen seg etter 3 sekunder uten å ha endret noe
sett_opp 2>/dev/null; p -d t -c "begin; lock table vaner_oppsett; select pg_sleep(8)" >/dev/null & sleep 1; s=$(date +%s)
if migrer >/dev/null 2>&1; then echo "FEIL: ventet på låsen"; exit 1; fi; [ $(($(date +%s) - s)) -le 5 ] && echo "ok  gir seg etter 3 sekunder når noe er låst"; wait
fasit -d t > "$dir/laast"; cmp -s "$dir/for" "$dir/laast" && echo "ok  og ingenting er endret da" || { echo "FEIL: halv migrasjon"; exit 1; }
migrer 2>/dev/null; p -d t -1 -f "$mig/2026-12-23-elisabeth-byggsperre-angre.sql"; fasit -d t > "$dir/etter"
cmp -s "$dir/for" "$dir/etter" && echo "ok  angringen gir nøyaktig det som var" || { echo "FEIL: angringen"; diff "$dir/for" "$dir/etter" | head -20; exit 1; }

# Nye apper, oppå bremsen
nye() { p -d t -1 -f "$mig/2026-12-23-elisabeth-nye-apper.sql"; }
sett_opp 2>/dev/null; migrer 2>/dev/null; fasit -d t > "$dir/for"; nye 2>/dev/null
p -d t -f "$her/prove-nye-apper.sql" 2>&1 >/dev/null | sed -E 's/^psql:[^ ]* (NOTICE:  )?//'
if p -d t -f "$rot/trening/ny-app/angre.sql" >/dev/null 2>&1; then echo "FEIL: angret selv om en app er bestilt"; exit 1; else echo "ok  angringen nekter når en app er bestilt"; fi
sett_opp 2>/dev/null; migrer 2>/dev/null; p -d t -c "begin; select count(*) from trening_meldinger; select pg_sleep(8)" >/dev/null & sleep 1.5
if nye >/dev/null 2>&1; then echo "FEIL: ventet på låsen"; exit 1; fi; wait; fasit -d t > "$dir/laast"
cmp -s "$dir/for" "$dir/laast" && echo "ok  er en tabell i bruk, gir den seg uten å ha endret noe" || { echo "FEIL: halv migrasjon"; exit 1; }
nye 2>/dev/null; p -d t -f "$rot/trening/ny-app/angre.sql"; fasit -d t > "$dir/etter"
cmp -s "$dir/for" "$dir/etter" && echo "ok  angringen gir nøyaktig det som var" || { echo "FEIL: angringen"; diff "$dir/for" "$dir/etter" | head -20; exit 1; }

# Ikonvalget, oppå nye apper
logg() { p -d t -1 -f "$mig/2026-12-23-elisabeth-apper-logg.sql"; }
sett_opp 2>/dev/null; migrer 2>/dev/null; nye 2>/dev/null
lekker() { p -d t -Atc "begin; update vaner_oppsett set verdi = '{\"paa\":true}' where nokkel = 'nye_apper'; select elisabeth_ny_app('11111111-1111-4111-8111-111111111111', 'loft', 'HEMMELIG NAVN', 'HEMMELIG FORMÅL', 'x', null, null); set local role kjoring; select 'treff', count(*) from public.endringslogg where endret::text ~ '$1'; rollback" | grep treff; }
[ "$(lekker 'HEMMELIG NAVN')" != "treff|0" ] && [ "$(lekker FORMÅL)" = "treff|0" ] && echo "ok  logg: uten rettingen kan kjøringene lese navnet på en ny app, men ikke hva den er til" || { echo "FEIL: prøvebasen ligner ikke den ekte"; exit 1; }
if p -d t -1 -f "$mig/2026-12-23-elisabeth-ikonvalg.sql" >/dev/null 2>&1; then echo "FEIL: ikonvalget uten rettingen"; exit 1; else echo "ok  logg: ikonvalget krever rettingen"; fi
logg; logg; [ "$(lekker HEMMELIG)" = "treff|0" ] && echo "ok  logg: med rettingen kan de ikke det (og den kan kjøres to ganger)" || { echo "FEIL: navnet lekker"; exit 1; }
ikon() { p -d t -1 -f "$mig/2026-12-23-elisabeth-ikonvalg.sql"; }; angre_ikon="$rot/trening/ny-app/angre-ikonvalg.sql"
sett_opp 2>/dev/null; migrer 2>/dev/null; nye 2>/dev/null; logg; fasit -d t > "$dir/for"; ikon 2>/dev/null; ikon 2>/dev/null && { echo "FEIL: kjørt to ganger uten å si fra"; exit 1; } || echo "ok  ikon: kjørt en gang til stopper den uten å ha endret noe"
p -d t -f "$her/prove-ikonvalg.sql" 2>&1 >/dev/null | sed -E 's/^psql:[^ ]* (NOTICE:  )?//' | tee "$dir/ut"; if grep -q "FEIL\|ERROR" "$dir/ut"; then exit 1; fi
if p -d t -f "$angre_ikon" >/dev/null 2>&1; then echo "FEIL: angret selv om et ikon er valgt"; exit 1; else echo "ok  ikon: angringen nekter når et valgt ikon er i bruk"; fi
# Resten av prøvene for nye apper går som før med ikonvalget lagt inn
sett_opp 2>/dev/null; migrer 2>/dev/null; nye 2>/dev/null; logg; ikon 2>/dev/null
sed "s/= '{\"paa\": false, \"apper\": \[\], \"lenke_fra\": {}}'/@> '{\"paa\": false, \"apper\": [], \"lenke_fra\": {}}'/" "$her/prove-nye-apper.sql" > "$dir/nye.sql"
p -d t -f "$dir/nye.sql" >/dev/null 2>"$dir/ut" && echo "ok  ikon: alle prøvene for nye apper er grønne med ikonvalget inne" || { grep FEIL "$dir/ut"; exit 1; }
# De faste sikkerhetsprøvene (supabase/sikkerhet/prover.sql), bare delen om nye apper og ikoner
python3 - "$rot/supabase/sikkerhet/prover.sql" > "$dir/prover.sql" <<'P'
import re, sys
t = open(sys.argv[1]).read()
print("""alter table auth.users add if not exists email text;
create or replace function auth.uid() returns uuid language sql stable as $$ select (nullif(current_setting('request.jwt.claims', true), '')::jsonb->>'sub')::uuid $$;
create or replace function public.is_owner() returns boolean language sql stable as $$ select auth.uid() = '99999999-9999-4999-8999-999999999999' $$;""")
print(t[t.index("begin;"):t.index("-- ===== 1. Tabeller")] + t[t.index("-- ===== Nye apper og ikonvalget"):])
P
sikkerhet() { p -d t -At -f "$dir/prover.sql" | grep -c "$1" || true; }
sett_opp 2>/dev/null; migrer 2>/dev/null; nye 2>/dev/null; [ "$(sikkerhet ÅPENT)" = 1 ] || { echo "FEIL: sikkerhetsprøven ser ikke hullet"; exit 1; }
sett_opp 2>/dev/null; migrer 2>/dev/null; nye 2>/dev/null; logg; ikon 2>/dev/null; [ "$(sikkerhet '|ok|')$(sikkerhet ÅPENT)" = 30 ] && echo "ok  ikon: de faste sikkerhetsprøvene ser hullet før rettingen, og er grønne etter" || { p -d t -At -f "$dir/prover.sql"; echo "FEIL: sikkerhetsprøvene"; exit 1; }
sett_opp 2>/dev/null; migrer 2>/dev/null; nye 2>/dev/null; logg; ikon 2>/dev/null; p -d t -f "$angre_ikon"; fasit -d t > "$dir/etter"
cmp -s "$dir/for" "$dir/etter" && [ "$(p -d t -Atc "select verdi::jsonb from vaner_oppsett where nokkel='nye_apper'")" = '{"paa": false, "lenke_fra": {}}' ] && echo "ok  ikon: angringen gir nøyaktig det som var" || { echo "FEIL: angringen"; diff "$dir/for" "$dir/etter" | head -20; exit 1; }

# Reserven, oppå alt det andre
reserve() { p -d t -1 -f "$mig/2026-12-23-elisabeth-reserve.sql"; }; angre_reserve="$rot/trening/ny-app/angre-reserve.sql"
alt_for() { sett_opp 2>/dev/null; migrer 2>/dev/null; nye 2>/dev/null; logg; ikon 2>/dev/null; }
alt_for; fasit -d t > "$dir/for"; reserve 2>/dev/null
p -d t -f "$her/prove-reserve.sql" 2>&1 >/dev/null | sed -E 's/^psql:[^ ]* (NOTICE:  )?//' | tee "$dir/ut"; if grep -q "FEIL\|ERROR" "$dir/ut"; then exit 1; fi
if p -d t -f "$angre_reserve" >/dev/null 2>&1; then echo "FEIL: angret selv om en reserve er i bruk"; exit 1; else echo "ok  reserve: angringen nekter når en reserve eller bestilling finnes"; fi
alt_for; reserve 2>/dev/null; p -d t -f "$her/prove-ikonvalg.sql" >/dev/null 2>"$dir/ut" && echo "ok  reserve: alle prøvene for ikonvalget er grønne med den inne" || { grep FEIL "$dir/ut"; exit 1; }
alt_for; reserve 2>/dev/null; [ "$(sikkerhet '|ok|')$(sikkerhet ÅPENT)" = 30 ] && echo "ok  reserve: de faste sikkerhetsprøvene er grønne" || { p -d t -At -f "$dir/prover.sql"; exit 1; }
alt_for; reserve 2>/dev/null; p -d t -f "$angre_reserve" 2>/dev/null; fasit -d t > "$dir/etter"
cmp -s "$dir/for" "$dir/etter" && echo "ok  reserve: angringen gir nøyaktig det som var" || { echo "FEIL: angringen"; diff "$dir/for" "$dir/etter" | head -20; exit 1; }

# Lageret av tomme skall (31.12.2026), oppå alt det andre
skall() { p -d t -c "alter table trening_meldinger add varsel text; alter table auth.users add if not exists email text; alter table app_feil add id bigint generated always as identity primary key, add tid timestamptz default now(), add plattform text, add sted text, add melding text, add behandlet timestamptz, add behandling text"; p -d t -1 -f "$mig/2026-12-31-elisabeth-skall-lager.sql"; p -d t -c "drop function elisabeth_nye_apper_varsle(text)"; p -d t -c "create table if not exists ctx (id text primary key, tekst text)"; p -d t -1 -f "$mig/2026-12-31-elisabeth_prove_rydd_notat.sql"; }
alt_for; reserve 2>/dev/null; skall 2>/dev/null; p -d t -f "$her/prove-skall.sql" 2>&1 >/dev/null | sed -E 's/^psql:[^ ]* (NOTICE:  )?//' | tee "$dir/ut"; if grep -q "FEIL\|ERROR" "$dir/ut"; then exit 1; fi
alt_for; reserve 2>/dev/null; skall 2>/dev/null; p -d t -f "$her/prove-ikonvalg.sql" >/dev/null 2>"$dir/ut" && echo "ok  skall: alle prøvene for ikonvalget er grønne med det inne" || { grep FEIL "$dir/ut"; exit 1; }
alt_for; reserve 2>/dev/null; skall 2>/dev/null; [ "$(sikkerhet '|ok|')$(sikkerhet ÅPENT)" = 30 ] && echo "ok  skall: de faste sikkerhetsprøvene er grønne" || { p -d t -At -f "$dir/prover.sql"; exit 1; }
echo "GRØNT"
