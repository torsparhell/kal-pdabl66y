#!/bin/bash
# Kjøres av skjermbilder-ios.yml: starter skjermbilde-appen i iPhone Duo-simulatoren og tar bildene.
# Appen sier fra med en fil <navn>.klar når en skjerm står ferdig; da tas et ekte skjermbilde av simulatoren.
set -u
UT="$RUNNER_TEMP/skjermbilder"; mkdir -p "$UT"

# Tastaturet på skjermen skal vises (ellers ser vi ikke hva det dekker)
defaults write com.apple.iphonesimulator ConnectHardwareKeyboard -bool false

en_runde() {
  local SKJERM="$1"
  echo "::group::$SKJERM skjerm"
  xcrun simctl shutdown "$UDID" 2>/dev/null
  xcrun simctl erase "$UDID"
  xcrun simctl boot "$UDID"
  xcrun simctl bootstatus "$UDID" -b | tail -2
  # Oppdag hva simulatoren tilbyr for skjermene (første kjøring: se loggen)
  xcrun simctl io "$UDID" enumerate 2>&1 | head -60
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
      xcrun simctl io "$UDID" screenshot --type=png "$DATA/$n-sim.png" >/dev/null 2>&1
      rm -f "$f"; N=$((N + 1))
    done
    if ! kill -0 "$PID" 2>/dev/null; then echo "::error::$APP ($SKJERM): appen stoppet før den var ferdig – se $APP-$SKJERM-feil.txt i artefakten"; break; fi
    sleep 0.15
  done
  [ -f "$DATA/ferdig.txt" ] || echo "::warning::$APP ($SKJERM): ble ikke ferdig"
  echo "$N skjermbilder fra simulatoren"
  cat "$DATA/info.txt" 2>/dev/null | head -100
  tail -5 "$UT/$APP-$SKJERM-feil.txt" 2>/dev/null
  mkdir -p "$UT/$SKJERM"
  cp "$DATA"/*.png "$UT/$SKJERM/" 2>/dev/null
  cp "$DATA/info.txt" "$UT/$APP-$SKJERM-info.txt" 2>/dev/null
  xcrun simctl terminate "$UDID" "$BUNDLE" 2>/dev/null
  echo "::endgroup::"
}

xcrun simctl help 2>&1 | sed -n 1,80p
xcrun simctl help ui 2>&1 | head -40
xcrun simctl help io 2>&1 | head -40

for S in ${SKJERMER:-ytre}; do en_runde "$S"; done

# Mindre filer: simulatorens bilder er 3x. 1,5x holder for å lese teksten.
for f in "$UT"/*/*-sim.png; do
  [ -e "$f" ] || continue
  b=$(sips -g pixelWidth "$f" | awk '/pixelWidth/{print $2}')
  sips --resampleWidth $((b / 2)) "$f" >/dev/null 2>&1
done
ls "$UT"/* | head -400
echo "$(ls "$UT"/*/*.png 2>/dev/null | wc -l | tr -d ' ') bilder" | tee -a "$GITHUB_STEP_SUMMARY"
