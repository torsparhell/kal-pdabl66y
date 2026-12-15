#!/usr/bin/env bash
# Bruk: bygg.sh <loft|hard75>. Starter «<app> Android → AAB» på main og venter til den er ferdig. Skriver resultatet og jobb-id-en.
# (Push fra GitHub Actions starter ikke andre workflows av seg selv, derfor startes den her.)
set -euo pipefail
APP="${1:?app mangler (loft eller hard75)}"
WF="$APP-android.yml"
R=torsparhell/kal-pdabl66y
: "${GH_TOKEN:?GH_TOKEN mangler}"
FOR=$(date -u +%Y-%m-%dT%H:%M:%SZ)
gh api -X POST "repos/$R/actions/workflows/$WF/dispatches" -f ref=main
sleep 15
ID=""
for i in $(seq 1 20); do
  ID=$(gh api "repos/$R/actions/workflows/$WF/runs?event=workflow_dispatch&per_page=5" \
    --jq "[.workflow_runs[] | select(.created_at >= \"$FOR\")][0].id // empty")
  [ -n "$ID" ] && break; sleep 10
done
[ -n "$ID" ] || { echo "Fant ikke bygget"; exit 1; }
echo "Bygg: https://github.com/$R/actions/runs/$ID"
# Avbrutt (15.12.2026): pusher en chat til appmappa mens vi venter, avbryter det nye bygget vårt (samme concurrency-gruppe).
# Det nye bygget har endringen vår med seg, så følg det i stedet for å melde feil til Elisabeth. Høyst tre bytter.
for BYTTE in 0 1 2 3 4; do
  while true; do
    S=$(gh api "repos/$R/actions/runs/$ID" --jq '.status + " " + (.conclusion // "")')
    case "$S" in completed*) break;; esac
    sleep 30
  done
  # Feilet (15.12.2026: Maven Central svarte 429 «Too Many Requests», og en ferdig endring ble meldt som feil til
  # Elisabeth): kjør bygget én gang til før vi gir opp. Kodefeil feiler likt to ganger; nettfeil går som regel over.
  if [ "$S" = "completed failure" ] && [ -z "${KJORT_PA_NYTT:-}" ]; then
    KJORT_PA_NYTT=1; echo "Bygget feilet – prøver én gang til (ofte en forbigående nedlastingsfeil)."
    sleep 60; gh run rerun "$ID" -R "$R" --failed || true; sleep 20; continue
  fi
  [ "$S" = "completed cancelled" ] || break
  sleep 20
  NY=$(gh api "repos/$R/actions/workflows/$WF/runs?branch=main&per_page=5" --jq "[.workflow_runs[] | select(.created_at >= \"$FOR\" and .id != $ID)][0].id // empty")
  [ -n "$NY" ] || break
  echo "Bygget ble avbrutt av en nyere push – følger https://github.com/$R/actions/runs/$NY"
  ID="$NY"
done
echo "Resultat: $S"
gh api "repos/$R/actions/runs/$ID/jobs" --jq '.jobs[] | "Jobb \(.id): \(.conclusion)"'
echo "Logg ved feil: gh api repos/$R/actions/jobs/<jobb-id>/logs | tail -200"
[ "$S" = "completed success" ]
