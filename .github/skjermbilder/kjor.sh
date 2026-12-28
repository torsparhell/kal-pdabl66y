#!/bin/bash
# Kjøres av skjermbilder-ios.yml: starter skjermbilde-appen i iPhone Duo-simulatoren og tar bildene.
# Appen sier fra med en fil <navn>.klar når en skjerm står ferdig; da tas et ekte skjermbilde av simulatoren.
set -u
UT="$RUNNER_TEMP/skjermbilder"; mkdir -p "$UT"

# Tastaturet på skjermen skal vises (ellers ser vi ikke hva det dekker)
# Bare hos GitHub: på MacBooken er dette Tors egen innstilling, og simulatoren kjører uten vindu.
[ "${RUNNER_ENVIRONMENT:-}" = self-hosted ] || defaults write com.apple.iphonesimulator ConnectHardwareKeyboard -bool false

# Simulatoren har flere skjermer (ytre og indre). Første gang prøves de etter tur, og den som gir den ytre skjermens
# bredde (466 pt × 3 = 1398 px) brukes videre. Feilen skrives ut én gang, aldri skjult.
SKJERMVALG="ukjent"
skjermbilde() {
  local ut="$1" k b
  if [ "$SKJERMVALG" = "ingen" ]; then return 1; fi
  if [ "$SKJERMVALG" != "ukjent" ]; then
    xcrun simctl io "$UDID" screenshot $SKJERMVALG --type=png "$ut" >/dev/null 2>&1; return $?
  fi
  local reserve=""
  for k in "" "--display=internal" "--display=external" "--display=1" "--display=2" "--display=0" "--display=3"; do
    rm -f "$ut"
    if xcrun simctl io "$UDID" screenshot $k --type=png "$ut" >"$RUNNER_TEMP/sb-feil.txt" 2>&1 && [ -s "$ut" ]; then
      b=$(sips -g pixelWidth "$ut" 2>/dev/null | awk '/pixelWidth/{print $2}')
      echo "Skjermbilde med «${k:-uten valg}»: $b px bredt"
      if [ "$b" = "${BREDDE_PX:-1398}" ]; then SKJERMVALG="$k"; [ -z "$k" ] && SKJERMVALG=" "; return 0; fi
      [ -z "$reserve" ] && reserve="$k"
    else
      echo "Skjermbilde med «${k:-uten valg}» feilet: $(head -3 "$RUNNER_TEMP/sb-feil.txt" | tr '\n' ' ')"
    fi
  done
  rm -f "$ut"
  echo "::warning::$APP: simulatoren ga ikke et skjermbilde av den ytre skjermen – bruker appens egen tegning (-app.png)"
  xcrun simctl io "$UDID" enumerate 2>&1 | grep -E "Class|width|height|Power|name|ID" | head -60
  SKJERMVALG="ingen"; return 1
}

en_runde() {
  local SKJERM="$1"
  echo "::group::$SKJERM skjerm"
  xcrun simctl shutdown "$UDID" 2>/dev/null
  xcrun simctl erase "$UDID"
  xcrun simctl boot "$UDID"
  xcrun simctl bootstatus "$UDID" -b | tail -2
  xcrun simctl status_bar "$UDID" override --time "09:41" --batteryState charged --batteryLevel 100 2>&1 | head -2
  xcrun simctl ui "$UDID" appearance light
  xcrun simctl install "$UDID" "$APPSTI"
  SIMCTL_CHILD_SB_SKJERM="$SKJERM" SIMCTL_CHILD_SB_BARE="${BARE:-}" \
    xcrun simctl launch --stdout="$UT/$APP-$SKJERM-ut.txt" --stderr="$UT/$APP-$SKJERM-feil.txt" "$UDID" "$BUNDLE" | tee "$RUNNER_TEMP/start.txt"
  local PID; PID=$(awk '{print $NF}' "$RUNNER_TEMP/start.txt")
  local DATA; DATA="$(xcrun simctl get_app_container "$UDID" "$BUNDLE" data)/Documents/skjermbilder"
  local SLUTT=$((SECONDS + 1200)) UTSEENDE=light N=0
  while [ $SECONDS -lt $SLUTT ]; do
    [ -f "$DATA/ferdig.txt" ] && break
    for f in "$DATA"/*.klar; do
      [ -e "$f" ] || continue
      local n; n=$(basename "$f" .klar)
      local onsket=light; case "$n" in *-mork-*) onsket=dark;; esac
      if [ "$onsket" != "$UTSEENDE" ]; then xcrun simctl ui "$UDID" appearance "$onsket"; UTSEENDE=$onsket; sleep 1; fi
      if skjermbilde "$DATA/$n-sim.png"; then N=$((N + 1)); fi
      rm -f "$f"
    done
    if ! kill -0 "$PID" 2>/dev/null; then echo "::error::$APP ($SKJERM): appen stoppet før den var ferdig – se $APP-$SKJERM-feil.txt i artefakten"; break; fi
    sleep 0.15
  done
  # Ikke ferdig = rødt til slutt (26.12.2026): før ble jobben grønn bare ett bilde var tatt, så chatten trodde alle skjermene var sett
  [ -f "$DATA/ferdig.txt" ] || { echo "::error::$APP ($SKJERM): ble ikke ferdig – bildene som ble tatt, ligger i artefakten, men skjermer mangler"; UFERDIG="$UFERDIG $SKJERM"; }
  echo "$N skjermbilder fra simulatoren"
  cat "$DATA/info.txt" 2>/dev/null | head -100
  tail -20 "$UT/$APP-$SKJERM-ut.txt" 2>/dev/null
  tail -5 "$UT/$APP-$SKJERM-feil.txt" 2>/dev/null
  mkdir -p "$UT/$SKJERM"
  cp "$DATA"/*.png "$UT/$SKJERM/" 2>/dev/null
  cp "$DATA/info.txt" "$UT/$APP-$SKJERM-info.txt" 2>/dev/null
  xcrun simctl terminate "$UDID" "$BUNDLE" 2>/dev/null
  echo "::endgroup::"
}

# Bare den ytre skjermen (466 × 678 pt): simulatoren starter sammenbrettet, og simctl har ingen kommando for å brette
# ut til den indre skjermen (sjekket 22.12.2026 mot Xcode 27.3). Finnes det en vei senere: legg «indre» i SKJERMER.
UFERDIG=""
for S in ${SKJERMER:-ytre}; do en_runde "$S"; done

# Mindre filer: simulatorens bilder er 3x. 1,5x holder for å lese teksten.
for f in "$UT"/*/*-sim.png; do
  [ -e "$f" ] || continue
  b=$(sips -g pixelWidth "$f" | awk '/pixelWidth/{print $2}')
  sips --resampleWidth $((b / 2)) "$f" >/dev/null 2>&1
done
ls "$UT"/* | head -400
ANTALL=$(ls "$UT"/*/*.png 2>/dev/null | wc -l | tr -d ' ')
echo "$ANTALL bilder ($(ls "$UT"/*/*-sim.png 2>/dev/null | wc -l | tr -d ' ') fra simulatoren, resten appens egen tegning)" | tee -a "$GITHUB_STEP_SUMMARY"
if [ "$ANTALL" = 0 ]; then echo "::error::$APP: ingen bilder ble laget"; exit 1; fi
if [ -n "$UFERDIG" ]; then
  echo "IKKE FERDIG ($UFERDIG): appen stoppet eller rakk ikke alle skjermene. Bildene over er lastet opp, men IKKE alle skjermene er med." | tee -a "$GITHUB_STEP_SUMMARY"
  exit 1
fi
