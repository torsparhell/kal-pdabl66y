#!/bin/bash
# Gjør MacBooken til byggemaskin for iPhone-appene til vennene (23.12.2026). Limes inn i Terminal, én linje. Adressen peker alltid på en fast
# commit, så det som kjøres, er det som er kontrollert:
#   curl -fsSL <adressen til fila> | sudo bash            setter opp, eller reparerer
#   curl -fsSL <adressen til fila> | sudo bash -s status  viser hvordan det står til
#   curl -fsSL <adressen til fila> | sudo bash -s fjern   fjerner alt igjen
#
# Du blir aldri logget ut og bytter aldri bruker. Koden til vennene kjører som «vennebygg»: en skjult systembruker uten passord, uten
# administratorrettigheter og uten egen skjerm, startet som en bakgrunnstjeneste (LaunchDaemon). Den når ikke filene dine, nøkkelringen
# eller innloggingene dine. Ingen signering og ingen nøkler her.
# Skriptet endrer ingenting ved din egen bruker, de tre byggetjenestene dine (torsmbp*), Xcode-valget eller strøminnstillingene.
# Vakta slipper til ETT vennebygg om gangen, og bare når ingen av dine egne bygg går, minnet er ledig og Macen står i strøm.
# Starter et av dine bygg imens, får vennebygget laveste prioritet. Det stoppes når strømmen trekkes ut, eller minnet eller disken tar slutt.
#
# Regel i skriptet: root skriver, leser, sletter eller endrer aldri noe inne i /Users/vennebygg. Koden til vennene kan ha lagt en lenke der til
# hva som helst. Alt som skjer der, gjøres som vennebygg selv, med de rettighetene den har. Det root trenger, ligger i en mappe root eier.
{
set -euo pipefail; cd /
B=vennebygg; HJEM=/Users/$B; R=$HJEM/runner; ROT="/Library/Application Support/vennebygg"
JOBB=no.sparhell.vennebygg; PLIST=/Library/LaunchDaemons/$JOBB.plist; SIMPLIST=/Library/LaunchDaemons/$JOBB.simprove.plist
REPO=https://github.com/torsparhell/venneapper; RUNNER=2.339.1
RUNNER_SUM=7858ee3f0b31047857e4d2a5ab1858ac57dc585152033cc3c806434376826962 # actions-runner-osx-arm64, fra utgivelsen hos GitHub
HVA=${1:-oppsett}; PROVE=${VENNE_PROVE:-} # prøve: uten registrering hos GitHub
si() { printf '\033[36m%s\033[0m\n' "$*"; }
stopp() { printf '\033[31mSTOPPET: %s\033[0m\n' "$*" >&2; exit 1; }
[ "$(uname -s)" = Darwin ] || stopp "Dette er bare for Mac."
[ "$(id -u)" = 0 ] || stopp "Linja må ha «sudo» foran bash."
finnes() { dscl . -read /Users/$B UniqueID >/dev/null 2>&1; }
# Kjører noe som vennebygg, uten noe fra Tors miljø.
som_inn() { /usr/bin/sudo -u $B -H /usr/bin/env -i HOME=$HJEM USER=$B LOGNAME=$B SHELL=/bin/bash LANG=en_US.UTF-8 PATH=/usr/bin:/bin:/usr/sbin:/sbin "$@"; } # leser fra stdin
som() { som_inn "$@" </dev/null; }
les() { som /usr/bin/head -c 2000 "$HJEM/$1" 2>/dev/null | tr -cd '[:print:]\næøåÆØÅ' || true; } # leser en fil i hjemmemappa med vennebyggs egne rettigheter
drep() { local u; u=$(id -u $B) || return 0; for _ in 1 2 3 4 5; do pkill -KILL -u "$u" 2>/dev/null || break; sleep 1; done; }
# Uansett hvordan skriptet stopper: ingen prøvetjeneste, og ingen halvferdige filer, blir liggende.
rydd_slutt() { launchctl bootout system/$JOBB.simprove 2>/dev/null || true; rm -f "$SIMPLIST"; [ -z "${T:-}" ] || rm -rf "$T"; }
trap rydd_slutt EXIT; trap 'exit 130' INT TERM HUP
ned() {
  launchctl bootout system/$JOBB 2>/dev/null || true; launchctl bootout system/$JOBB.simprove 2>/dev/null || true
  rm -f "$SIMPLIST"
  if finnes; then drep; fi
}
# Skriver en bakgrunnstjeneste som kjører et skript som vennebygg: plist(fil, navn, skript, hold i gang)
plist() {
  cat > "$1" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$2</string>
  <key>UserName</key><string>$B</string>
  <key>GroupName</key><string>$B</string>
  <key>InitGroups</key><true/>
  <key>SessionCreate</key><true/>
  <key>WorkingDirectory</key><string>$HJEM</string>
  <key>ProgramArguments</key><array><string>/bin/bash</string><string>$3</string></array>
  <key>EnvironmentVariables</key><dict>
    <key>HOME</key><string>$HJEM</string><key>USER</key><string>$B</string><key>LOGNAME</key><string>$B</string><key>SHELL</key><string>/bin/bash</string>
    <key>LANG</key><string>en_US.UTF-8</string><key>PATH</key><string>/usr/bin:/bin:/usr/sbin:/sbin</string><key>PROVE</key><string>$PROVE</string><key>DEVELOPER_DIR</key><string>$DEV</string>
  </dict>
  <key>SoftResourceLimits</key><dict><key>NumberOfProcesses</key><integer>1500</integer></dict>
  <key>HardResourceLimits</key><dict><key>NumberOfProcesses</key><integer>1500</integer></dict>
  <key>Nice</key><integer>10</integer>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><$4/>
</dict></plist>
P
  chown root:wheel "$1"; chmod 644 "$1"; plutil -lint -s "$1"; launchctl bootstrap system "$1"
}

fjern() {
  ned; rm -f "$PLIST"
  if finnes; then
    launchctl bootout "user/$(id -u $B)" 2>/dev/null || true; drep
    # Innholdet slettes av vennebygg selv; root fjerner bare den tomme mappa. Er noe låst av macOS selv, flyttes hele mappa først inn i en
    # mappe bare root når, etter at alle prosessene er borte. «rm» følger aldri lenker.
    som /bin/bash -c 'cd ~ && { chflags -R nouchg . ; chmod -RN . ; chmod -R u+rwX . ; find . -mindepth 1 -delete; } 2>/dev/null' || true; drep
    dseditgroup -o edit -d $B -t user _developer 2>/dev/null || true
    dscl . -delete /Users/$B
  fi
  dscl . -delete /Groups/$B 2>/dev/null || true
  if [ -d $HJEM ] && ! rmdir $HJEM 2>/dev/null; then
    mkdir -p "$ROT"; chown root:wheel "$ROT"; chmod 700 "$ROT"; mv $HJEM "$ROT/slettes"
  fi
  rm -rf "/Library/Application Support/vennebygg"; [ ! -e "$ROT" ] || stopp "Noe i $ROT lot seg ikke slette. Si fra til Claude."
}

case "$HVA" in
status)
  if finnes; then echo "Brukeren vennebygg: finnes"; else echo "Brukeren vennebygg: finnes ikke"; fi
  if launchctl print system/$JOBB >/dev/null 2>&1; then echo "Vakta: går"; else echo "Vakta: går ikke"; fi
  [ ! -f "$ROT/tester" ] || echo "Simulatoren: $(cat "$ROT/tester")"
  if finnes; then som /usr/bin/tail -n 5 $HJEM/vakt.log 2>/dev/null | tr -cd '[:print:]\næøåÆØÅ' || true; fi; exit 0 ;;
fjern)
  fjern; si "Alt er fjernet fra Macen. Byggetjenestene til dine egne apper er ikke rørt."
  [ -n "$PROVE" ] || echo "Den heter venner-mac i lista på $REPO/settings/actions/runners og kan slettes der (tre prikker, Remove)."
  exit 0 ;;
oppsett) ;;
*) stopp "Ukjent valg: $HVA" ;;
esac

TOR=${SUDO_USER:-}; [ -n "$TOR" ] && [ "$TOR" != root ] || stopp "Kjør linja fra din egen bruker i Terminal."
[ "$(uname -m)" = arm64 ] || stopp "Macen må ha Apple-prosessor."
DEV=$(xcode-select -p 2>/dev/null) || stopp "Xcode er ikke installert."
xcodebuild -version >/dev/null 2>&1 || stopp "Åpne Xcode én gang og godta vilkårene, og kjør linja på nytt."
[ "$(df -g / | awk 'NR==2 {print $4}')" -ge 25 ] || stopp "Det må være minst 25 GB ledig på disken."

si "1 av 5: Den skjulte brukeren vennebygg"
ned
if ! finnes; then
  [ ! -e $HJEM ] || stopp "Mappa $HJEM finnes fra før uten at brukeren gjør det."
  BRUKT=$( (dscl . -list /Users UniqueID; dscl . -list /Groups PrimaryGroupID) | awk '{print $2}')
  n=450; while grep -qx $n <<< "$BRUKT"; do n=$((n + 1)); done # under 500: systembruker, vises aldri på innloggingsskjermen
  # Egen gruppe, ikke «staff»: gruppa staff kan lese i hjemmemappa til andre.
  dscl . -create /Groups/$B; dscl . -create /Groups/$B PrimaryGroupID $n; dscl . -create /Groups/$B Password '*'
  dscl . -create /Users/$B; dscl . -create /Users/$B UniqueID $n; dscl . -create /Users/$B PrimaryGroupID $n
  dscl . -create /Users/$B NFSHomeDirectory $HJEM; dscl . -create /Users/$B UserShell /bin/bash
  dscl . -create /Users/$B RealName "Vennebygg"; dscl . -create /Users/$B IsHidden 1; dscl . -create /Users/$B Password '*'
fi
# Får feilsøke sine egne prosesser (trengs for å kjøre tester), ellers ingenting ekstra.
dseditgroup -o edit -a $B -t user _developer
# Bare den tomme mappa lages av root. /Users eies av root, så vennebygg kan ikke bytte den ut med en lenke.
[ -d $HJEM ] && [ ! -L $HJEM ] || { mkdir -m 700 $HJEM; chflags hidden $HJEM; }
[ "$(stat -f %Su $HJEM)" = $B ] || chown -h $B:$B $HJEM
mkdir -p "$ROT"; chown root:wheel "$ROT"; chmod 755 "$ROT"

si "2 av 5: Sjekker at vennebygg ikke når filene dine"
while read -r HVEM UID_; do
  [ "$UID_" -ge 500 ] 2>/dev/null && [ "$HVEM" != $B ] || continue
  H=$(dscl . -read "/Users/$HVEM" NFSHomeDirectory 2>/dev/null | sed 's/^NFSHomeDirectory: //'); [ -d "$H" ] || continue
  for f in "" /Desktop /Documents /Downloads /Library /Library/Keychains /Library/Mail /Library/Messages /Library/CloudStorage /Library/Containers /.ssh /.claude /.config /.aws /.gnupg /actions-runner /actions-runner-2 /actions-runner-3; do
    som /bin/ls "$H$f" >/dev/null 2>&1 && AAPEN=$H$f && break
  done
  for f in .claude.json .netrc .zsh_history .gitconfig .git-credentials .ssh/id_ed25519 .ssh/id_rsa actions-runner/.credentials; do som /bin/test -r "$H/$f" && AAPEN=$H/$f && break; done
  [ -z "${AAPEN:-}" ] || break
done < <(dscl . -list /Users UniqueID)
if [ -n "${AAPEN:-}" ]; then
  fjern; stopp "$AAPEN er åpen for andre brukere på Macen, så dette er ikke trygt. Alt er fjernet igjen, og ingenting hos deg er endret. Si fra til Claude."
fi
if som /usr/bin/sudo -n true >/dev/null 2>&1 || dseditgroup -o checkmember -m $B admin >/dev/null 2>&1; then fjern; stopp "vennebygg har administratorrettigheter. Alt er fjernet igjen."; fi
echo "Den kommer ikke inn."

si "3 av 5: Prøver simulatoren som vennebygg i bakgrunnen (noen minutter første gang)"
cat > "$ROT/simprove.sh" <<'SIM'
#!/bin/bash
# Kjører i nøyaktig samme slags bakgrunnstjeneste som byggene. Starter en iPhone, åpner en app og tar et bilde. Ingen vinduer.
ut() { echo "$1" > ~/simprove.ny; mv ~/simprove.ny ~/simprove; exit; }
rm -f ~/simprove; ( sleep 420; ut "startet ikke i tide"; ) & V=$!
S=$(xcrun simctl list devices available 2>/dev/null | sed -nE 's/^ *iPhone [0-9]+ \(([0-9A-F-]{36})\).*/\1/p' | tail -1)
[ -n "$S" ] || { kill $V; ut "fant ingen iPhone"; }
xcrun simctl bootstatus "$S" -b >/dev/null 2>&1 && xcrun simctl launch "$S" com.apple.Preferences >/dev/null 2>&1 && sleep 3 && xcrun simctl io "$S" screenshot ~/simprove.png >/dev/null 2>&1 && K=virker || K="startet ikke"
xcrun simctl shutdown "$S" 2>/dev/null; kill $V; ut "$K"
SIM
chmod 755 "$ROT/simprove.sh"; som /bin/rm -rf $HJEM/simprove $HJEM/simprove.ny
plist "$SIMPLIST" $JOBB.simprove "$ROT/simprove.sh" false
for _ in $(seq 90); do SVAR=$(les simprove); [ -z "$SVAR" ] || break; sleep 5; done
SVAR=${SVAR:-svarte ikke}; [ -z "${VENNE_PROVE_UTEN_SIM:-}" ] || SVAR="slått av i prøven"
launchctl bootout system/$JOBB.simprove 2>/dev/null || true; rm -f "$SIMPLIST"
echo "$SVAR" > "$ROT/tester"; MERKER=venner-mac
if [ "$SVAR" = virker ]; then MERKER=venner-mac,venner-mac-test; echo "Simulatoren virker. Både kompilering og tester går på Macen."
else echo "Simulatoren $SVAR. Macen kompilerer, og testene går hos GitHub."; fi

si "4 av 5: Byggetjenesten"
# «klar» lages til slutt. Ble en utpakking avbrutt, mangler den, og alt gjøres på nytt. Pakkes ut av vennebygg i en egen mappe og byttes inn.
if ! som /bin/test -f $R/klar-$RUNNER; then
  T=$(mktemp -d); curl -fsSL -o "$T/r.tgz" "https://github.com/actions/runner/releases/download/v$RUNNER/actions-runner-osx-arm64-$RUNNER.tar.gz"
  [ "$(shasum -a 256 "$T/r.tgz" | cut -d' ' -f1)" = "$RUNNER_SUM" ] || stopp "Nedlastingen av byggetjenesten har feil kontrollsum. Ingenting er pakket ut."
  som_inn /bin/bash -c "cd ~ && rm -rf runner.ny && mkdir runner.ny && tar -xzf - -C runner.ny && touch runner.ny/klar-$RUNNER && rm -rf runner && mv runner.ny runner" < "$T/r.tgz" || stopp "Byggetjenesten lot seg ikke pakke ut. Kjør linja på nytt."
fi
som /bin/rm -rf $R/.env $R/.path # det tjenesten trenger, står i fila til vakta, som root eier
# Er simulatoren blitt bedre eller dårligere siden sist, må merkene hos GitHub byttes, og det krever en ny registrering.
if [ "$(cat "$ROT/merker" 2>/dev/null)" != "$MERKER" ]; then som /bin/rm -rf $R/.runner $R/.credentials $R/.credentials_rsaparams; fi
if [ -z "$PROVE" ] && ! som /bin/test -f $R/.runner; then
  /usr/bin/sudo -u "$TOR" /usr/bin/open "$REPO/settings/actions/runners/new?arch=arm64&os=osx" 2>/dev/null || echo "Åpne $REPO/settings/actions/runners/new"
  echo; echo "Nettsiden som åpnet seg, viser en linje under «Configure» som slutter med --token og en kode på rundt 29 tegn."
  printf 'Lim inn koden (eller hele linja) her og trykk Enter: '; read -r KODE < /dev/tty
  KODE=$(printf '%s' "$KODE" | sed -E 's/.*--token +//; s/[^A-Za-z0-9]//g'); [ ${#KODE} -ge 20 ] || stopp "Det ser ikke ut som koden. Kjør linja på nytt."
  som /bin/bash -c "cd $R && ./config.sh --unattended --url $REPO --token $KODE --name venner-mac --labels $MERKER --work _work --replace" \
    || stopp "Registreringen feilet. Last nettsiden på nytt, kopier den nye koden og kjør linja en gang til. Resten er alt på plass."
fi
echo "$MERKER" > "$ROT/merker"

si "5 av 5: Vakta"
cat > "$ROT/vakt.sh" <<'VAKT'
#!/bin/bash
# Slår byggetjenesten av og på. Kjører som vennebygg, men eies av root. Rører aldri prosessene til Tor, leser bare lista over dem.
U=$(id -u)
logg() { echo "$(date '+%d.%m %H:%M:%S') $*" >> ~/vakt.log; }
# Går et bygg i en av byggetjenestene til Tor?
tors() { ps -axo uid=,comm= | awk -v u="$U" '$1 != u && /Runner\.Worker$/ {f = 1} END {exit !f}'; }
vart() { pgrep -u "$U" -f 'Runner\.Worker' >/dev/null; }
minne() { sysctl -n kern.memorystatus_vm_pressure_level 2>/dev/null || echo 1; } # 1 = greit, 2 = gult, 4 = rødt
strom() { pmset -g batt | grep -q 'AC Power'; }
disk() { df -g / | awk 'NR==2 {print $4}'; } # ledige GB
ledig() { [ -n "$PROVE" ] && return 0; ! tors && strom && [ "$(minne)" -le 1 ] && [ "$(disk)" -ge 25 ]; }
# Grunnen til at et bygg som går, må stoppes. Tom når alt er greit.
nod() {
  if ! strom; then echo "strømmen er trukket ut"
  elif [ "$(minne)" -ge 4 ]; then echo "minnet er i ferd med å ta slutt"
  elif [ "$(disk)" -lt 12 ]; then echo "disken er nesten full"
  elif [ "$(ps -axo uid= | awk -v u="$U" '$1 == u' | wc -l)" -gt 1800 ]; then echo "for mange prosesser"; fi
}
rydd() {
  pkill -TERM -u "$U" -f 'Runner\.' 2>/dev/null; sleep 3
  pgrep -u "$U" | grep -vx $$ | xargs kill -KILL 2>/dev/null
  rm -rf ~/runner/_work/_temp ~/Library/Developer/Xcode/DerivedData
  # Aldri mer enn 40 GB til sammen: da slettes simulatorene og alt arbeid, og lages på nytt neste gang.
  [ "$(du -sk ~ 2>/dev/null | cut -f1)" -lt 41943040 ] || { xcrun simctl delete all; rm -rf ~/runner/_work ~/Library/Developer ~/Library/Caches; logg "Ryddet: mappa var over 40 GB"; }
}
trap 'rydd; exit 0' TERM INT
rydd; logg "Vakta har startet"
while :; do
  if ledig; then
    (cd ~/runner && exec ./run.sh --once) < /dev/null >> ~/runner.log 2>&1 &
    P=$!; SAGT=
    while kill -0 $P 2>/dev/null; do
      sleep "${VAKT_PAUSE:-5}"
      if ! vart; then ledig || { logg "Melder av: Macen trengs til noe annet"; rydd; break; }; continue; fi
      [ -n "$SAGT" ] || { logg "Et vennebygg går"; SAGT=1; }
      N=$(nod); if [ -n "$N" ]; then logg "Stopper vennebygget: $N"; rydd; break; fi
      if tors; then renice -n 20 -u "$U" >/dev/null 2>&1; fi
    done
    wait $P 2>/dev/null; [ -z "$SAGT" ] || logg "Vennebygget er ferdig"; rydd
    for f in runner vakt; do tail -n 500 ~/$f.log > ~/r 2>/dev/null && mv ~/r ~/$f.log; done
  fi
  sleep 10
done
VAKT
chown -R root:wheel "$ROT"; chmod 755 "$ROT/vakt.sh"
plist "$PLIST" $JOBB "$ROT/vakt.sh" true
if [ -n "$PROVE" ]; then si "Klar til prøve"; exit 0; fi
for _ in $(seq 60); do
  if pgrep -u "$(id -u $B)" -f 'Runner\.Listener' >/dev/null; then printf '\033[32m\nFERDIG. Macen bygger nå for vennene når den er ledig, og GitHub tar over ellers.\033[0m\n'; exit 0; fi
  sleep 2
done
echo "Ferdig satt opp, men Macen er opptatt akkurat nå (et av dine bygg går, minnet er presset, eller den står ikke i strøm). Den melder seg på av seg selv."
exit 0
}
