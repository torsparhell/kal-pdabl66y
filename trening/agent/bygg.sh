#!/usr/bin/env bash
# Bruk: bygg.sh <loft|hard75|symptomer|mat>. Starter «<app> Android → AAB» på main og venter til den er ferdig. Skriver resultatet og jobb-id-en.
# (Push fra GitHub Actions starter ikke andre workflows av seg selv, derfor startes den her.)
set -euo pipefail
# Forklaring til Elisabeth når bygget feiler (Tor 15.12.2026: «forklar hvorfor … si det som det er»).
# Leser feilloggen og skriver én ærlig setning i klartekst til ut/byggfeil.txt, som svar-steget tar med i meldingen.
forklar_feil() {
  local type=annet logg fil="${BYGGFEIL_FIL:-ut/byggfeil.txt}" grunn test
  mkdir -p "$(dirname "$fil")"
  logg=$(for J in $(gh api "repos/$R/actions/runs/$ID/jobs" --jq '.jobs[] | select(.conclusion=="failure") | .id'); do
    gh api "repos/$R/actions/jobs/$J/logs" 2>/dev/null | tail -400; done)
  test=$(grep -oE 'Funksjonstester > [A-Za-z0-9_]+ FAILED' <<<"$logg" | grep -v -m1 'OutOfMemory' | sed -E 's/Funksjonstester > ([A-Za-z0-9_]+) FAILED/\1/' | head -1 || true)
  if grep -qE 'status code 429|Too Many Requests|Could not GET|Could not download|Connection (reset|timed out)|Read timed out' <<<"$logg"; then
    grunn="en nettjeneste byggemaskinen laster ned verktøy fra, var overbelastet eller svarte ikke. Det er ikke en feil i koden, og den går som regel over av seg selv"; type=nett
  elif grep -q 'OutOfMemoryError' <<<"$logg" && [ -z "$test" ]; then
    grunn="byggemaskinen gikk tom for minne mens den testet appen. Det er en feil i oppsettet mitt, ikke i det du ba om"
  elif [ -n "$test" ]; then
    grunn="en av testene som skal bevise at det du ba om virker, feilte (testen heter «$test»). Det betyr at noe i koden min ikke oppførte seg som det skulle, så jeg slapp den ikke ut til deg"; type=kode
  elif grep -qE '^.{0,40}e: |compile[A-Za-z]*Kotlin FAILED' <<<"$logg"; then
    grunn="koden jeg skrev, lot seg ikke bygge – en feil i koden min"; type=kode
  elif grep -qiE 'google play|androidpublisher|upload' <<<"$logg" && grep -qiE 'error|failed' <<<"$logg"; then
    grunn="appen ble bygget, men opplastingen til Google Play feilet"
  else
    grunn="byggemaskinen stoppet med en feil jeg ikke klarte å tyde automatisk. Feilen er lagret, og den blir sett på i morgensjekken"
  fi
  [ -n "${KJORT_PA_NYTT:-}" ] && grunn="$grunn. Jeg prøvde én gang til, og det feilet igjen"
  printf '%s' "$grunn" > "$fil"
  printf '%s' "$type" > "$(dirname "$fil")/byggfeil-type"
  echo "Forklaring til Elisabeth: $grunn"
}
APP="${1:?app mangler (loft, hard75, symptomer eller mat)}"
WF="$APP-android.yml"
R=torsparhell/kal-pdabl66y
: "${GH_TOKEN:?GH_TOKEN mangler}"
FOR=$(date -u +%Y-%m-%dT%H:%M:%SZ)
# Apper hun har bestilt (e1, e2 …), sendes bare når det er valgt ved start (23.12.2026). De faste appene er som før.
VALG=(); BARE=.; if [[ "$APP" =~ ^e[0-9]+$ ]]; then VALG=(-F "inputs[send]=true"); BARE='select(.display_title | endswith("Google Play"))'; fi
gh api -X POST "repos/$R/actions/workflows/$WF/dispatches" -f ref=main "${VALG[@]}"
sleep 15
ID=""
for i in $(seq 1 20); do
  ID=$(gh api "repos/$R/actions/workflows/$WF/runs?event=workflow_dispatch&per_page=5" \
    --jq "[.workflow_runs[] | select(.created_at >= \"$FOR\") | $BARE][0].id // empty") || ID=""
  [ -n "$ID" ] && break; sleep 10
done
[ -n "$ID" ] || { echo "Fant ikke bygget"; exit 1; }
echo "Bygg: https://github.com/$R/actions/runs/$ID"
# Avbrutt (15.12.2026): pusher en chat til appmappa mens vi venter, avbryter det nye bygget vårt (samme concurrency-gruppe).
# Det nye bygget har endringen vår med seg, så følg det i stedet for å melde feil til Elisabeth. Høyst tre bytter.
for BYTTE in 0 1 2 3 4; do
  while true; do
    # Ett 502-svar fra GitHub i løpet av ventetiden stoppet skriptet, og et grønt bygg ble meldt som feil (22.12.2026).
    S=$(gh api "repos/$R/actions/runs/$ID" --jq '.status + " " + (.conclusion // "")') || S="ukjent"
    case "$S" in completed*) break;; esac
    sleep 30
  done
  # Feilet (15.12.2026: Maven Central svarte 429 «Too Many Requests», og en ferdig endring ble meldt som feil til
  # Elisabeth): kjør bygget én gang til før vi gir opp. Kodefeil feiler likt to ganger; nettfeil går som regel over.
  if [ "$S" = "completed failure" ] && [ -z "${KJORT_PA_NYTT:-}" ]; then
    KJORT_PA_NYTT=1; echo "Bygget feilet – prøver én gang til (ofte en forbigående nedlastingsfeil)."
    # Er en nyere utgave av main alt bygget eller i gang, følger vi den. Ellers kunne den gamle koden fått høyest versjonskode og gått ut (23.12.2026).
    NYERE=$(gh api "repos/$R/actions/workflows/$WF/runs?branch=main&per_page=5" --jq "[.workflow_runs[] | select(.id > $ID) | $BARE][0].id // empty") || NYERE=""
    if [ -n "$NYERE" ]; then echo "En nyere utgave bygges – følger https://github.com/$R/actions/runs/$NYERE"; ID="$NYERE"; continue; fi
    sleep 60; gh run rerun "$ID" -R "$R" --failed || true; sleep 20; continue
  fi
  [ "$S" = "completed cancelled" ] || break
  sleep 20
  NY=$(gh api "repos/$R/actions/workflows/$WF/runs?branch=main&per_page=5" --jq "[.workflow_runs[] | select(.created_at >= \"$FOR\" and .id != $ID) | $BARE][0].id // empty") || NY=""
  [ -n "$NY" ] || break
  echo "Bygget ble avbrutt av en nyere push – følger https://github.com/$R/actions/runs/$NY"
  ID="$NY"
done
echo "Resultat: $S"
# Grønt uten at noe ble sendt, er ikke levert: da skal hun ikke få beskjed om at appen er klar.
if [ "$S" = "completed success" ] && [[ "$APP" =~ ^e[0-9]+$ ]]; then
  SENDT=$(gh api "repos/$R/actions/runs/$ID/jobs" --jq '[.jobs[].steps[]? | select(.name == "Se at utgaven ligger i intern testing" and .conclusion == "success")] | length') || SENDT=0
  [ "$SENDT" = 1 ] || { echo "::error::Bygget er grønt, men utgaven er ikke bekreftet i Google Play."; S="completed ikke-sendt"; }
fi
[ "$S" = "completed success" ] || forklar_feil || true
gh api "repos/$R/actions/runs/$ID/jobs" --jq '.jobs[] | "Jobb \(.id): \(.conclusion)"'
echo "Logg ved feil: gh api repos/$R/actions/jobs/<jobb-id>/logs | tail -200"
[ "$S" = "completed success" ]
