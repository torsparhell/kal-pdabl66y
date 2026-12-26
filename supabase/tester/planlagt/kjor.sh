#!/bin/bash
# Prøver «Send senere» fra to enheter mot en tom, midlertidig Postgres: Stopp, Rediger og «Send nå» fra den ene enheten mot
# serveren og den andre enheten, også når to gjør det i samme øyeblikk. Rører aldri databasen til Tor.
# Kjør: bash supabase/tester/planlagt/kjor.sh     (med «--uten» kjøres prøven uten migrasjonen, for å se at den fanger feilen)
set -u
her=$(cd "$(dirname "$0")" && pwd); mig="$her/../../migrasjoner/2026-12-26-brev-planlagt-begge-enheter.sql"
bin=$(ls -d /usr/lib/postgresql/*/bin 2>/dev/null | tail -1); dir=$(mktemp -d /tmp/planlagt-test.XXXXXX); som=""
if [ "$(id -u)" = 0 ]; then chown postgres "$dir"; som="runuser -u postgres --"; fi
cd "$dir" || exit 1
$som "$bin/initdb" -D "$dir/d" -U postgres --auth=trust >/dev/null || exit 1
$som "$bin/pg_ctl" -D "$dir/d" -o "-k $dir -c listen_addresses='' -c fsync=off" -l "$dir/logg" -w start >/dev/null || exit 1
trap '$som "$bin/pg_ctl" -D "$dir/d" -m immediate stop >/dev/null; rm -rf "$dir"' EXIT
q() { psql -h "$dir" -U postgres -q -v ON_ERROR_STOP=1 "$@"; }
if [ "${1:-}" = "--uten" ]; then q -f "$her/grunnlag.sql" >/dev/null || exit 1
else q -f "$her/grunnlag.sql" -f "$mig" >/dev/null || exit 1; fi
q -f "$her/test.sql" >/dev/null || { echo "RØDT"; exit 1; }

# Kappløpet på ordentlig: serveren har raden låst midt i «hent» (ikke lagret ennå) når Mac trykker Rediger og iPhone Slett.
# Begge må vente på låsen og få nei. Og omvendt: Mac har raden låst midt i Rediger når serveren henter – serveren hopper over.
q -c "insert into public.brev_planlagt (id, send_at, raw, pakke) values ('00000000-0000-0000-0000-0000000000a1', now() - interval '1 minute', 'RAW', 'P'), ('00000000-0000-0000-0000-0000000000a2', now() - interval '1 minute', 'RAW', 'P')"
q -c "begin; select count(*) from public.brev_planlagt_hent('n') where id = '00000000-0000-0000-0000-0000000000a1'; select pg_sleep(2); commit;" >/dev/null &
sleep 0.7
b=$(q -At -c "select public.brev_planlagt_stopp('00000000-0000-0000-0000-0000000000a1', 'iphone')")
a=$(q -At -c "select public.brev_planlagt_ta('00000000-0000-0000-0000-0000000000a1', 'mac')->>'status'")
wait
[ "$a" = "sender" ] && [ "$b" = "sender" ] || { echo "RØDT: serveren sendte, men enhetene fikk «$a» og «$b»"; exit 1; }
q -c "update public.brev_planlagt set status = 'venter' where id = '00000000-0000-0000-0000-0000000000a2'"
q -c "begin; select public.brev_planlagt_ta('00000000-0000-0000-0000-0000000000a2', 'mac'); select pg_sleep(2); commit;" >/dev/null &
sleep 0.7
n=$(q -At -c "select count(*) from public.brev_planlagt_hent('n') where id = '00000000-0000-0000-0000-0000000000a2'")
wait
s=$(q -At -c "select status from public.brev_planlagt where id = '00000000-0000-0000-0000-0000000000a2'")
[ "$n" = "0" ] && [ "$s" = "tatt" ] || { echo "RØDT: Mac tok den, men serveren hentet $n og status er $s"; exit 1; }
# To enheter trykker Rediger i samme øyeblikk: bare én får den
q -c "insert into public.brev_planlagt (id, send_at, raw, pakke) values ('00000000-0000-0000-0000-0000000000a3', now() + interval '1 day', 'RAW', 'P')"
q -At -c "begin; select public.brev_planlagt_ta('00000000-0000-0000-0000-0000000000a3', 'mac')->>'tatt'; select pg_sleep(1.5); commit;" > "$dir/en" &
sleep 0.5
to=$(q -At -c "select public.brev_planlagt_ta('00000000-0000-0000-0000-0000000000a3', 'iphone')->>'tatt'")
wait
[ "$(head -1 "$dir/en")" = "true" ] && [ "$to" = "false" ] || { echo "RØDT: begge enhetene fikk e-posten til retting"; exit 1; }
echo "GRØNT"
