#!/usr/bin/env bash
# Henter tilbake en kopi i et NYTT, tomt Supabase-prosjekt (22.12.2026). Prøves av backup-prove.py.
#   gpg --decrypt gjoreliste-<dato>.tar.gpg | tar x      # passfrasen ligger i passordhåndtereren
#   bash kopi/backup-gjenopprett.sh kopi "<tilkoblingsstreng>"
# Rekkefølgen er viktig: 1-foer.sql må gå før basen, ellers blir lukkede funksjoner stående åpne for alle.
# Etterpå, for hånd: lag hemmelighetene i LAG-PAA-NYTT.txt på nytt, sett passord på kjoring, legg ut Edge-funksjonene
# (edge-utlegg.yml), last opp filene i mote/ hvis kopien har dem (navnene står i mote/oversikt.json), bytt prosjekt-adressen der den står i
# funksjonene, kjør supabase/sikkerhet/prover.sql, og slå på jobbene i 4-cron-av.sql til slutt.
set -uo pipefail
M=$1; URL=$2; BIN=${PG_BIN:-/usr/lib/postgresql/17/bin/}; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
p() { "$BIN"psql "$URL" -X -q -v ON_ERROR_STOP=0 -v VERBOSITY="${DETALJER:-sqlstate}" -f "$1"; }
p "$M/1-foer.sql"
# Innloggingene: tabellene finnes fra før i et nytt prosjekt, så bare radene legges inn – brukerne først, så innloggingsmåtene.
# Før basen: tabeller i public peker på brukerne, og koblingene kan ikke lages før de finnes.
for t in users identities; do "$BIN"pg_restore --data-only -t "$t" -f "$T/$t.sql" "$M/2b-auth.dump" && p "$T/$t.sql"; done
"$BIN"pg_restore --no-owner -f "$T/base.sql" "$M/2-base.dump" && p "$T/base.sql"
p "$M/3-etter.sql"
p "$M/4-cron-av.sql"
