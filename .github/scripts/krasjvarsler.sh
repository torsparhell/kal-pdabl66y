#!/bin/bash
# Krasjvarslene på MacBooken av mens simulatorene tar bilder (Tor 25.12.2026: mange «SpringBoard avsluttet uventet»).
#
#   bash .github/scripts/krasjvarsler.sh av        før bildene tas
#   bash .github/scripts/krasjvarsler.sh tilbake   etterpå, i et eget steg med «if: always()»
#
# Tre jobber kan gå samtidig på MacBooken. Den første husker innstillingen som var, og den siste setter den tilbake.
# Krasjrapportene skrives som før; bare vinduet blir borte. Blir jobben borte uten å rydde, gjør en vakt det etter 50 minutter
# (jobbene stopper etter 45). En jobb fra grenene henter skriptet slik:
#   git fetch -q --depth=1 origin main && git show FETCH_HEAD:.github/scripts/krasjvarsler.sh > "$RUNNER_TEMP/krasjvarsler.sh"
# Feiler aldri jobben: bildene er viktigere enn varslene.
MAPPE="${KRASJ_MAPPE:-$HOME/Library/Application Support/krasjvarsler}"
MIN="${2:-${GITHUB_RUN_ID:-lokal}-${GITHUB_JOB:-x}-${RUNNER_NAME:-x}}"
FRIST="${KRASJ_FRIST:-3000}"
NOKKEL="com.apple.CrashReporter"
LAAS="$MAPPE/laas"

laas() {      # høyst ti sekunder; en lås som er blitt liggende, tas
  mkdir -p "$MAPPE/jobber"
  local i
  for i in 1 2 3 4 5 6 7 8 9 10; do mkdir "$LAAS" 2>/dev/null && return; sleep 1; done
}
rydd_gamle() { # jobber som forsvant uten å rydde
  find "$MAPPE/jobber" -type f -mmin +60 -exec rm -f {} + 2>/dev/null
}
sett_tilbake() {
  [ -f "$MAPPE/forrige" ] || return
  local f; f=$(cat "$MAPPE/forrige")
  if [ -n "$f" ]; then defaults write "$NOKKEL" DialogType "$f"; else defaults delete "$NOKKEL" DialogType 2>/dev/null; fi
  rm -f "$MAPPE/forrige"
  echo "Krasjvarslene er tilbake som før (${f:-standard})."
}

case "${1:-}" in
  av)
    laas; rydd_gamle
    [ -f "$MAPPE/forrige" ] || defaults read "$NOKKEL" DialogType > "$MAPPE/forrige" 2>/dev/null || true
    : > "$MAPPE/jobber/$MIN"
    defaults write "$NOKKEL" DialogType none
    rmdir "$LAAS" 2>/dev/null
    echo "Krasjvarslene er av mens bildene tas."
    # RUNNER_TRACKING_ID tom: ellers stopper GitHub vakta når jobben er ferdig
    if [ "$FRIST" != 0 ]; then
      cp "$0" "$MAPPE/vakt.sh"
      RUNNER_TRACKING_ID="" nohup bash -c 'sleep "$1"; exec bash "$2" tilbake "$3"' _ "$FRIST" "$MAPPE/vakt.sh" "$MIN" > /dev/null 2>&1 < /dev/null &
    fi
    ;;
  tilbake)
    laas; rm -f "$MAPPE/jobber/$MIN"; rydd_gamle
    if [ -z "$(ls -A "$MAPPE/jobber")" ]; then sett_tilbake; else echo "En annen jobb tar fortsatt bilder; den siste setter varslene tilbake."; fi
    rmdir "$LAAS" 2>/dev/null
    ;;
  *) sed -n 2,6p "$0" ;;
esac
exit 0
