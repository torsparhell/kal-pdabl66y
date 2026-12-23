#!/usr/bin/env bash
# Tar opp igjen et forsøk som stoppet (23.12.2026). Før ble alt laget om igjen når kontrollen ikke kom i mål (kvote, krasj, tidsgrense).
#   forrige.sh <workflow.yml> <artefakt> [app]
# 1. Stoppet den forrige kjøringen etter at koden var laget, og står de samme ønskene fortsatt i kø, legges commitene hennes inn her (FORTSETT=ja).
# 2. Er det siste appbygget på main rødt, hentes hele testfeilen til en fil (FEILFIL). Ingen av delene stopper jobben når de ikke går.
set -uo pipefail
WF="$1"; ART="$2"; APP="${3:-}"; T="${RUNNER_TEMP:?}"; R="${GITHUB_REPOSITORY:-torsparhell/kal-pdabl66y}"
HER="$(cd "$(dirname "$0")" && pwd)"
arbeid() {
  local k d="$T/forrige"
  k=$(gh api "repos/$R/actions/workflows/$WF/runs?branch=main&event=workflow_dispatch&status=completed&per_page=5" \
    --jq "[.workflow_runs[] | select(.id != ${GITHUB_RUN_ID:-0})][0] | select(.conclusion == \"failure\") | .id // empty") || return 0
  [ -n "$k" ] || return 0
  rm -rf "$d"; gh run download "$k" -R "$R" -n "$ART" -D "$d" >/dev/null 2>&1 || return 0
  [ -s "$d/endring.patch" ] && [ -f "$d/kontroll-stopp" ] && [ -s "$d/gjelder.json" ] || return 0
  ! grep -q 'gjengir ord' "$d/kontroll-stopp" || return 0   # hennes ord i koden: den tas aldri med videre
  [ -z "$APP" ] || [ "$(cat "$d/app" 2>/dev/null)" = "$APP" ] || return 0
  jq -e --slurpfile naa "$T/ventende-ider.json" 'any(.[]; . as $i | $naa[0] | index($i))' "$d/gjelder.json" >/dev/null 2>&1 || return 0
  if git -c user.name="Claude" -c user.email="noreply@anthropic.com" am --3way -q "$d/endring.patch" >/dev/null 2>&1; then
    echo "FORTSETT=ja" >> "$GITHUB_ENV"; echo "::notice::Fortsetter på koden fra kjøring $k."
  else git am --abort >/dev/null 2>&1 || true; echo "Koden fra kjøring $k passer ikke lenger til main. Begynner forfra."; fi
}
testfeil() {
  local k j; [ -n "$APP" ] || return 0
  k=$(gh api "repos/$R/actions/workflows/$APP-android.yml/runs?branch=main&status=completed&per_page=5" --jq '[.workflow_runs[] | select(.conclusion != "cancelled")][0] | select(.conclusion == "failure") | .id // empty') || return 0
  [ -n "$k" ] || return 0
  j=$(gh api "repos/$R/actions/runs/$k/jobs" --jq '[.jobs[] | select(.conclusion == "failure") | .id][0] // empty') || return 0
  [ -n "$j" ] && gh api "repos/$R/actions/jobs/$j/logs" > "$T/forrige-bygg.log" 2>/dev/null || return 0
  python3 "$HER/testfeil.py" "$T/forrige-bygg.log" "$APP-android" > "$T/forrige-feil.txt" 2>/dev/null && [ -s "$T/forrige-feil.txt" ] || return 0
  echo "FEILFIL=$T/forrige-feil.txt" >> "$GITHUB_ENV"; echo "Tok med hele testfeilen fra kjøring $k."
}
arbeid || true
testfeil || true
exit 0
