#!/bin/bash
# Gjør MacBooken til byggemaskin for iPhone-appene til vennene (23.12.2026). Limes inn i Terminal, én linje. Adressen peker alltid på en fast
# commit, så det som kjøres, er det som er kontrollert:
#   curl -fsSL <adressen til fila> | sudo bash            setter opp alt, eller reparerer
#   curl -fsSL <adressen til fila> | sudo bash -s signering  bare signeringen, når byggingen er satt opp fra før. Et vennebygg som går, stoppes
#   curl -fsSL <adressen til fila> | sudo bash -s vakt    bytter bare vakta. Ingen ny kode, og ingenting annet endres
#   curl -fsSL <adressen til fila> | sudo bash -s status  viser hvordan det står til
#   curl -fsSL <adressen til fila> | sudo bash -s fjern   fjerner alt igjen
#
# Du blir aldri logget ut og bytter aldri bruker. Koden til vennene kjører som «vennebygg»: en skjult systembruker uten passord, uten
# administratorrettigheter og uten egen skjerm, startet som en bakgrunnstjeneste (LaunchDaemon). Den når ikke filene dine, nøkkelringen
# eller innloggingene dine. Den har ingen nøkler.
# «vennesigner» er en skjult bruker til, laget på samme måte. Den signerer og sender ferdige apper til TestFlight, og kompilerer og kjører aldri
# koden deres. Vokteren (vokter.sh, som root eier) slipper bare til de faste signeringsjobbene fra main. Nøklene ligger ikke på Macen: GitHub sender dem til den ene jobben, og de slettes når den er ferdig. Bare vennesigner kan lese dem.
# Skriptet endrer ingenting ved din egen bruker, de tre byggetjenestene dine (torsmbp*), Xcode-valget eller strøminnstillingene.
# Vakta slipper til ett vennebygg om gangen, uansett hvor mange av dine egne bygg som går, når minnet er grønt og det er plass på disken. På batteri
# må det være minst 20 % igjen. Går et av dine, har vennebygget laveste prioritet. Det stoppes bare ved rødt minne, full disk eller batteri under
# 15 %. Dine stoppes aldri. Signeringen er lett, og går så lenge minnet ikke er rødt. Møter sjekkes i kalenderen rett før hver jobb, ikke her.
# Vennenes apper bygges og testes bare her, aldri hos GitHub. Kan ikke Macen, venter bygget. Derfor kobles den ikke til før simulatoren
# er prøvd og virker i bakgrunnen.
#
# Regel i skriptet: root skriver, leser, sletter eller endrer aldri noe inne i /Users/vennebygg. Koden til vennene kan ha lagt en lenke der til
# hva som helst. Alt som skjer der, gjøres som vennebygg selv, med de rettighetene den har. Det root trenger, ligger i en mappe root eier.
{
set -euo pipefail; cd /
velg() { B=$1; HJEM=/Users/$B; R=$HJEM/runner; ROT="/Library/Application Support/$B"; JOBB=no.sparhell.$B; PLIST=/Library/LaunchDaemons/$JOBB.plist; SIMPLIST=/Library/LaunchDaemons/$JOBB.simprove.plist; }
velg vennebygg; T=""; AAPEN=""; KODE=""; METODE=tjeneste; STANSET=""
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
rydd_slutt() {
  launchctl bootout system/no.sparhell.vennebygg.simprove 2>/dev/null || true; rm -f /Library/LaunchDaemons/no.sparhell.vennebygg.simprove.plist; [ -z "$T" ] || rm -rf "$T"
  if [ -n "$STANSET" ]; then STANSET=""; velg vennebygg; last "$PLIST" || true; fi # byggingen var stanset mens signeringen ble lagt til
}
last() { for _ in 1 2 3 4 5 6 7 8 9 10; do launchctl bootstrap system "$1" 2>/dev/null && return 0; sleep 1; done; launchctl bootstrap system "$1"; } # macOS trenger av og til litt tid etter en stopp
trap rydd_slutt EXIT; trap 'exit 130' INT TERM HUP
ned() {
  launchctl bootout system/$JOBB 2>/dev/null || true; launchctl bootout system/$JOBB.simprove 2>/dev/null || true
  rm -f "$SIMPLIST" "$PLIST" # stopper oppsettet underveis, starter heller ingenting av seg selv etter en omstart
  if finnes; then drep; som /bin/rm -rf $R/_work/_temp || true; if crontab -u $B -l >/dev/null 2>&1; then crontab -u $B -r || true; fi; fi # der ligger nøklene mens noe signeres
}
# Skriver en bakgrunnstjeneste som kjører et skript som vennebygg: plist(fil, navn, skript, hold i gang). To måter, etter hva simulatoren
# trenger. METODE=tjeneste: launchd starter skriptet rett som vennebygg. METODE=bro: launchd starter bro.sh, som root eier, og den flytter seg
# inn i vennebyggs egen del av systemet før den kjører skriptet som vennebygg. Ingen av dem gir en skjermøkt eller vinduer.
plist() {
  local hvem argumenter
  if [ "$METODE" = bro ]; then hvem=""; argumenter="<string>/bin/bash</string><string>$ROT/bro.sh</string><string>$3</string>"
  else hvem="<key>UserName</key><string>$B</string><key>GroupName</key><string>$B</string><key>InitGroups</key><true/><key>SessionCreate</key><true/>"; argumenter="<string>/bin/bash</string><string>$3</string>"; fi
  cat > "$1" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$2</string>
  $hvem
  <key>ProgramArguments</key><array>$argumenter</array>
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
  chown root:wheel "$1"; chmod 644 "$1"; plutil -lint -s "$1"; last "$1"
}

fjern() {
  ned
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
  rm -rf "/Library/Application Support/${B:?}"; [ ! -e "$ROT" ] || stopp "Noe i $ROT lot seg ikke slette. Si fra til Claude."
}

case "$HVA" in
status)
  echo "Strøm: $(pmset -g batt 2>/dev/null | sed -nE "s/.*drawing from .AC Power.*/i kontakten/p; s/.*drawing from .Battery Power.*/på batteri/p; s/.*InternalBattery.*[^0-9]([0-9]+%).*/\1/p" | paste -sd " " -)"
  xcodebuild -checkFirstLaunchStatus >/dev/null 2>&1 || echo "Xcode: oppdatert, men ikke fullført, så ingenting kan bygges. Kjør linja med «vakt»."
  for b in vennebygg vennesigner; do velg $b
  if finnes; then echo "Brukeren $B: finnes"; else echo "Brukeren $B: finnes ikke"; continue; fi
  if launchctl print system/$JOBB >/dev/null 2>&1; then echo "Vakta: går"; else echo "Vakta: går ikke"; fi
  [ ! -f "$ROT/simulator" ] || echo "Simulatoren: $(cat "$ROT/simulator")"
  som /usr/bin/tail -n 5 $HJEM/vakt.log 2>/dev/null | tr -cd '[:print:]\næøåÆØÅ' || true; done; exit 0 ;;
fjern)
  velg vennesigner; fjern; velg vennebygg; fjern; si "Alt er fjernet fra Macen. Byggetjenestene til dine egne apper er ikke rørt."
  [ -n "$PROVE" ] || echo "De heter venner-mac og venner-signer-mac i lista på $REPO/settings/actions/runners og kan slettes der (tre prikker, Remove)."
  exit 0 ;;
oppsett) ;;
signering) finnes || stopp "Vennebygg er ikke satt opp ennå. Kjør linja uten «signering» først." ;;
vakt)
  for b in vennebygg vennesigner; do velg $b; finnes && [ -f "$PLIST" ] && [ -s "$ROT/runner.tgz" ] || stopp "$b er ikke ferdig satt opp. Kjør linja uten «vakt» først."
    ! pgrep -u "$(id -u $b)" -f 'Runner\.Worker' >/dev/null || stopp "Et vennebygg går akkurat nå. Ingenting er endret. Kjør linja igjen når det er ferdig."; done ;;
*) stopp "Ukjent valg: $HVA" ;;
esac

TOR=${SUDO_USER:-}; [ -n "$TOR" ] && [ "$TOR" != root ] || stopp "Kjør linja fra din egen bruker i Terminal."
[ "$(uname -m)" = arm64 ] || stopp "Macen må ha Apple-prosessor."
DEV=$(xcode-select -p 2>/dev/null) || stopp "Xcode er ikke installert."
xcodebuild -version >/dev/null 2>&1 || stopp "Åpne Xcode én gang og godta vilkårene, og kjør linja på nytt."
# Etter en oppdatering av Xcode mangler simulatoren til de siste delene er lagt inn. Dette er det samme Xcode selv ber om når den åpnes.
if ! xcodebuild -checkFirstLaunchStatus >/dev/null 2>&1; then
  si "Xcode er oppdatert. Legger inn de siste delene (noen minutter)"; xcodebuild -runFirstLaunch || stopp "Xcode lot seg ikke fullføre. Åpne Xcode én gang, godta det den spør om, og kjør linja på nytt."
fi
[ "$(df -g / | awk 'NR==2 {print $4}')" -ge 25 ] || stopp "Det må være minst 25 GB ledig på disken."

# Hvert steg gjelder brukeren som er valgt med velg().
lag_bruker() {
ned
if ! finnes; then
  [ ! -e $HJEM ] || stopp "Mappa $HJEM finnes fra før uten at brukeren gjør det."
  BRUKT=$( (dscl . -list /Users UniqueID; dscl . -list /Groups PrimaryGroupID) | awk '{print $2}')
  n=450; while grep -qx $n <<< "$BRUKT"; do n=$((n + 1)); done # under 500: systembruker, vises aldri på innloggingsskjermen
  # Egen gruppe, ikke «staff»: gruppa staff kan lese i hjemmemappa til andre.
  dscl . -create /Groups/$B; dscl . -create /Groups/$B PrimaryGroupID $n; dscl . -create /Groups/$B Password '*'
  dscl . -create /Users/$B; dscl . -create /Users/$B UniqueID $n; dscl . -create /Users/$B PrimaryGroupID $n
  dscl . -create /Users/$B NFSHomeDirectory $HJEM; dscl . -create /Users/$B UserShell /bin/bash
  dscl . -create /Users/$B RealName "$B"; dscl . -create /Users/$B IsHidden 1; dscl . -create /Users/$B Password '*'
fi
# vennebygg får feilsøke sine egne prosesser (trengs for å kjøre tester), ellers ingenting ekstra.
[ $B != vennebygg ] || dseditgroup -o edit -a $B -t user _developer
# Bare den tomme mappa lages av root. /Users eies av root, så brukeren kan ikke bytte den ut med en lenke.
[ -d $HJEM ] && [ ! -L $HJEM ] || { mkdir -m 700 $HJEM; chflags hidden $HJEM; }
[ "$(stat -f %Su $HJEM)" = $B ] || chown -h $B:$B $HJEM
mkdir -p "$ROT"; chown root:wheel "$ROT"; chmod 755 "$ROT"
}
sjekk_tilgang() {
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
  fjern; stopp "$AAPEN er åpen for andre brukere på Macen, så dette er ikke trygt. $B er fjernet igjen, og ingenting hos deg er endret. Si fra til Claude."
fi
if som /usr/bin/sudo -n true >/dev/null 2>&1 || dseditgroup -o checkmember -m $B admin >/dev/null 2>&1; then fjern; stopp "$B har administratorrettigheter, og er fjernet igjen. Si fra til Claude."; fi
echo "$B kommer ikke inn hos deg."
for v in /Volumes/*; do # ytre disker har ofte ingen eiere, så alle på Macen kan lese dem
  if [ -d "$v" ] && [ ! -L "$v" ] && som /bin/ls "$v" >/dev/null 2>&1; then echo "Merk: disken $v kan leses av alle brukere på Macen, også $B."; fi
done
}
hent_kode() { # koden fra GitHub. Spør én gang, også når begge skal kobles til
[ -z "$KODE" ] || return 0
/usr/bin/sudo -u "$TOR" /usr/bin/open "$REPO/settings/actions/runners/new?arch=arm64&os=osx" 2>/dev/null || echo "Åpne $REPO/settings/actions/runners/new"
echo; echo "Nettsiden som åpnet seg, viser en linje under «Configure» som slutter med --token og en kode på rundt 29 tegn."
printf 'Lim inn koden (eller hele linja) her og trykk Enter: '; read -r KODE < /dev/tty
KODE=$(printf '%s' "$KODE" | sed -E 's/.*--token +//; s/[^A-Za-z0-9]//g'); [ ${#KODE} -ge 20 ] || stopp "Det ser ikke ut som koden. Kjør linja på nytt."
}
hent_tjeneste() { # navnet og merket hos GitHub. Her startes ingenting.
# Pakken fra GitHub og registreringen ligger hos root. Vakta pakker ut på nytt derfra før hver jobb, så ingenting en jobb gjorde, blir med til neste.
local f; sum() { [ -f "$1" ] && [ "$(shasum -a 256 "$1" | cut -d' ' -f1)" = "$RUNNER_SUM" ]; }
if ! sum "$ROT/runner.tgz"; then
  if [ -z "$T" ]; then T=$(mktemp -d); fi
  [ -f "$T/r.tgz" ] || curl -fsSL -o "$T/r.tgz" "https://github.com/actions/runner/releases/download/v$RUNNER/actions-runner-osx-arm64-$RUNNER.tar.gz"
  sum "$T/r.tgz" || stopp "Nedlastingen av byggetjenesten har feil kontrollsum. Ingenting er tatt i bruk. Kjør linja på nytt."
  cp "$T/r.tgz" "$ROT/runner.ny"; chmod 644 "$ROT/runner.ny"; mv -f "$ROT/runner.ny" "$ROT/runner.tgz"
fi
if [ -z "$PROVE" ] && [ ! -s "$ROT/reg/.runner" ]; then
  if ! som /bin/test -f $R/.runner; then # ellers er den registrert av en tidligere utgave av skriptet
    hent_kode
    som /bin/bash -c "cd ~ && rm -rf runner && mkdir runner && tar -xzf '$ROT/runner.tgz' -C runner" || stopp "Byggetjenesten lot seg ikke pakke ut. Kjør linja på nytt."
    # Koden går inn på stdin, så den aldri står i lista over prosesser.
    printf '%s\n' "$KODE" | som_inn /bin/bash -c "cd $R && read -r ACTIONS_RUNNER_INPUT_TOKEN && export ACTIONS_RUNNER_INPUT_TOKEN && exec ./config.sh --unattended --url $REPO --name $1 --labels $2 --work _work --replace < /dev/null" \
      || stopp "Registreringen feilet. Last nettsiden på nytt, kopier den nye koden og kjør linja en gang til. Resten er alt på plass."
  fi
  rm -rf "$ROT/reg.ny"; mkdir -m 700 "$ROT/reg.ny"
  for f in .runner .credentials .credentials_rsaparams; do som /usr/bin/head -c 20000 "$R/$f" > "$ROT/reg.ny/$f" && [ -s "$ROT/reg.ny/$f" ] || stopp "Registreringen er ikke hel. Kjør linja med «fjern», og så på nytt."; done
  chown -R root:$B "$ROT/reg.ny"; chmod 640 "$ROT"/reg.ny/.[a-z]*; chmod 750 "$ROT/reg.ny"; rm -rf "$ROT/reg"; mv "$ROT/reg.ny" "$ROT/reg"
fi
}
skriv_vakt() { # byttes inn hel, så en vakt som går, aldri leser en halv fil
cat > "$ROT/vakt.ny" <<'VAKT'
#!/bin/bash
# Slår byggetjenesten av og på. Kjører som vennebygg eller vennesigner, men eies av root.
# Rører aldri prosessene til andre, leser bare lista over dem.
U=$(id -u); ROT=$(cd "$(dirname "$0")" && pwd); cd "${HOME:?}" || exit 1; MEG=$(id -un)
VI=" $(id -u vennebygg 2>/dev/null) $(id -u vennesigner 2>/dev/null) $U "
logg() { echo "$(date '+%d.%m %H:%M:%S') $*" >> ~/vakt.log; }
# Går et bygg i en av Tors egne tjenester? Da viker vi.
tors() { ps -axo uid=,comm= | awk -v vi="$VI" '/Runner\.Worker$/ && !index(vi, " " $1 " ") {f = 1} END {exit !f}'; }
vart() { pgrep -u "$U" -f 'Runner\.Worker' >/dev/null; }
minne() { sysctl -n kern.memorystatus_vm_pressure_level 2>/dev/null || echo 1; } # 1 = greit, 2 = gult, 4 = rødt
# Nok strøm: ja i kontakten, ellers når batteriet har minst så mange prosent igjen. Kan det ikke leses av, er svaret nei.
strom() { local b p; b=$(pmset -g batt 2>/dev/null); [[ "$b" != *"'AC Power'"* ]] || return 0; p=$(sed -nE 's/.*InternalBattery.*[^0-9]([0-9]+)%.*/\1/p' <<< "$b" | head -1); [ -n "$p" ] && [ "$p" -ge "$1" ]; }
disk() { df -g / | awk 'NR==2 {print $4}'; } # ledige GB
# Hvorfor Macen ikke kan bygge nå. Tom når den er ledig.
hvorfor() {
  [ -z "$PROVE" ] || return 0
  if [ "$MEG" = vennesigner ]; then [ "$(minne)" -lt 4 ] || echo "minnet er rødt"; return; fi # signeringen er lett og stoppes bare av det
  if [ "$(minne)" -gt 1 ]; then echo "minnet er presset"; elif ! strom 20; then echo "batteriet har under 20 %, og Macen står ikke i strøm"
  elif [ "$(disk)" -lt 25 ]; then echo "det er lite plass på disken"; fi
}
# Laveste prioritet for bygget som går, når et av Tors egne går samtidig. Ikke for vakta selv: prioriteten kan ikke settes opp igjen, og ville fulgt
# med til alle senere bygg.
vik() { if tors; then pgrep -u "$U" | grep -vx $$ | xargs renice -n 20 -p >/dev/null 2>&1; fi; }
ledig() { H=$(hvorfor); [ -z "$H" ]; }
# Grunnen til at et bygg som går, må stoppes. Tom når alt er greit.
nod() {
  if [ "$MEG" = vennesigner ]; then [ "$(minne)" -lt 4 ] || echo "minnet er i ferd med å ta slutt"; return; fi
  if ! strom 15 && sleep 2 && ! strom 15; then echo "batteriet har under 15 %"
  elif [ "$(minne)" -ge 4 ]; then echo "minnet er i ferd med å ta slutt"
  elif [ "$(disk)" -lt 12 ]; then echo "disken er nesten full"
  elif [ "$(ps -axo uid= | awk -v u="$U" '$1 == u' | wc -l)" -gt 1800 ]; then echo "for mange prosesser"; fi
}
stans() {
  pkill -TERM -u "$U" -f 'Runner\.' 2>/dev/null; sleep 3
  for _ in 1 2 3; do pgrep -u "$U" | grep -vx $$ | xargs kill -KILL 2>/dev/null; done
}
# Etter hver jobb, og før den første: alt brukeren har, slettes. Nøkler, nøkkelring, arbeidsmappe, simulatorer, hurtiglagre, selve byggetjenesten,
# og alt som kunne startet av seg selv senere. Koden til én venn kan derfor ikke påvirke den neste. Bare de to loggene blir igjen.
tom() {
  stans
  if crontab -l >/dev/null 2>&1; then crontab -r; fi
  launchctl list 2>/dev/null | awk 'NR > 1 {print $3}' | grep -v '^com\.apple\.' | while read -r l; do launchctl remove "$l" 2>/dev/null; done
  for _ in 1 2 3; do
    find "$HOME" -mindepth 1 -maxdepth 1 ! -name vakt.log ! -name runner.log -exec rm -rf {} + 2>/dev/null
    [ -n "$(rester)" ] || break
    find "$HOME" -mindepth 1 -maxdepth 1 ! -name '*.log' -exec chflags -R nouchg {} + 2>/dev/null; find "$HOME" -mindepth 1 -maxdepth 1 ! -name '*.log' -exec chmod -R u+rwX {} + 2>/dev/null; stans
  done
  for d in "$(getconf DARWIN_USER_TEMP_DIR 2>/dev/null)" "$(getconf DARWIN_USER_CACHE_DIR 2>/dev/null)"; do case "$d" in /var/folders/*) find "$d" -mindepth 1 -delete 2>/dev/null;; esac; done
  for d in ${VAKT_FELLES:-/private/tmp /private/var/tmp /Users/Shared}; do find "$d" -mindepth 1 -maxdepth 1 -user "$U" -exec rm -rf {} + 2>/dev/null; done
  # Loggene skal være vanlige filer. Er de byttet ut med noe annet, ville byggetjenesten ellers ikke startet.
  for f in vakt.log runner.log; do { [ -f ~/$f ] && [ ! -L ~/$f ]; } || rm -rf ~/${f:?}; done
}
# Det som ikke lot seg slette. En tom ~/Library kan macOS lage igjen med en gang.
rester() { find "$HOME" -mindepth 1 -maxdepth 1 ! -name vakt.log ! -name runner.log ! -name Library; for f in Developer LaunchAgents Keychains; do [ ! -e "$HOME/Library/$f" ] || echo "$f"; done; }
klargjor() {
  [ -z "$(rester)" ] || { logg "Venter: fikk ikke tømt mappa etter forrige jobb"; return 1; }
  mkdir -p Library/Preferences # uten den kan ikke macOS huske hvilken nøkkelring som er standard
  mkdir runner && tar -xzf "$ROT/runner.tgz" -C runner || { logg "Venter: fikk ikke pakket ut byggetjenesten"; return 1; }
  for f in .runner .credentials .credentials_rsaparams; do [ ! -f "$ROT/reg/$f" ] || cp "$ROT/reg/$f" runner/ || return 1; done; chmod 600 runner/.[a-z]* 2>/dev/null
  # Vokteren kjøres av byggetjenesten før hver jobb. Den tåler ikke mellomrom i stien, så den hentes hit fra mappa til root hver gang.
  if [ "$MEG" = vennesigner ]; then cp "$ROT/vokter.sh" "$HOME/vokter.sh" && chmod 500 "$HOME/vokter.sh" || { logg "Venter: vokteren mangler"; return 1; }; export ACTIONS_RUNNER_HOOK_JOB_STARTED="$HOME/vokter.sh"; fi
  [ "$MEG" != vennebygg ] || for _ in 1 2 3 4 5 6 7 8 9 10 11 12; do xcrun simctl list devices available 2>/dev/null | grep -q iPhone && break; sleep 5; done # nye, tomme simulatorer
}
trap 'tom; exit 0' TERM INT
tom; KLAR=; logg "Vakta har startet"; SIST=
while :; do
  if ! ledig; then [ "$H" = "$SIST" ] || logg "Venter: $H"; SIST=$H
  elif [ -z "$KLAR" ] && ! { klargjor && KLAR=1; }; then tom; sleep 60
  else
    [ -z "$SIST" ] || logg "Ledig igjen"; SIST=
    (cd ~/runner && exec ./run.sh --once) < /dev/null >> ~/runner.log 2>&1 &
    P=$!; SAGT=
    while kill -0 $P 2>/dev/null; do
      sleep "${VAKT_PAUSE:-5}"
      if ! vart; then ledig || { logg "Melder av: $H"; SIST=$H; stans; break; }; continue; fi
      # Holder Macen våken bare så lenge akkurat dette bygget går. Endrer ingen innstilling, og skjermen kan slukke som vanlig.
      [ -n "$SAGT" ] || { logg "En jobb går"; SAGT=1; caffeinate -i -w $P & }
      N=$(nod); if [ -n "$N" ]; then logg "Stopper jobben: $N"; stans; break; fi
      vik
    done
    wait $P 2>/dev/null; [ -z "$SAGT" ] || logg "Jobben er ferdig"
    tom; KLAR=
    for f in runner vakt; do tail -n 500 ~/$f.log > ~/r.log 2>/dev/null; mv ~/r.log ~/$f.log; done
  fi
  sleep 10
done
VAKT
chown root:wheel "$ROT/vakt.ny"; chmod 755 "$ROT/vakt.ny"; mv -f "$ROT/vakt.ny" "$ROT/vakt.sh"
}
start_vakt() {
skriv_vakt
plist "$PLIST" $JOBB "$ROT/vakt.sh" true
}

lag_signerer() {
velg vennesigner; METODE=tjeneste
lag_bruker; sjekk_tilgang
# De to skal ikke nå hverandre: vennebygg har kjørt koden til vennene, vennesigner får nøklene.
if /usr/bin/sudo -u vennebygg /bin/ls $HJEM >/dev/null 2>&1 </dev/null || som /bin/ls /Users/vennebygg >/dev/null 2>&1; then fjern; stopp "vennebygg og vennesigner når hverandre. Signeringen er fjernet igjen. Si fra til Claude."; fi
}
skriv_vokter() {
cat > "$ROT/vokter.ny" <<'VOKTER'
#!/bin/bash
# Kjøres av byggetjenesten før første steg i hver jobb på venner-signer-mac. Bare de faste jobbene, fra main i dette ene repoet, slipper til.
W=torsparhell/venneapper/.github/workflows; OK=
case "$GITHUB_REPOSITORY|$GITHUB_REF|$GITHUB_JOB|$GITHUB_WORKFLOW_REF" in
  "torsparhell/venneapper|refs/heads/main|signer|$W/venner-claude-ios.yml@refs/heads/main" | "torsparhell/venneapper|refs/heads/main|signer|$W/venner-ios.yml@refs/heads/main" | \
  "torsparhell/venneapper|refs/heads/main|signer|$W/venner-fornye-ios.yml@refs/heads/main" | "torsparhell/venneapper|refs/heads/main|se|$W/venner-fornye-ios.yml@refs/heads/main") OK=1 ;;
esac
# Steg med «if: always()» går også etter en hook som feiler. Derfor stoppes selve jobben, ikke bare hooken.
stans() {
  echo "$1 Stopper hele jobben. (Spurte: $GITHUB_REPOSITORY, $GITHUB_REF, $GITHUB_JOB, $GITHUB_WORKFLOW_REF)"; local p=$$
  for _ in 1 2 3 4 5 6 7 8 9 10 11 12; do p=$(ps -o ppid= -p "$p" | tr -d ' '); [ "${p:-1}" -gt 1 ] || break; case "$(ps -o comm= -p "$p")" in *Runner.Worker*) kill -KILL "$p"; break;; esac; done
  pkill -KILL -u "$(id -u)" -f 'bin[^ ]*/Runner\.Worker'; sleep 5; exit 1
}
[ -n "$OK" ] || stans "Denne tjenesten signerer bare ferdige apper fra main."
VOKTER
chmod 755 "$ROT/vokter.ny"; mv -f "$ROT/vokter.ny" "$ROT/vokter.sh"
}
start_signerer() {
velg vennesigner; METODE=tjeneste
skriv_vokter; start_vakt
}

if [ "$HVA" = vakt ]; then
  # Registreringen og brukerne røres ikke. Fila byttes hel, og tjenesten startes på nytt med den nye.
  for b in vennesigner vennebygg; do velg $b; skriv_vakt; [ $b = vennebygg ] || skriv_vokter; launchctl print system/$JOBB >/dev/null 2>&1 || last "$PLIST"; launchctl kickstart -k system/$JOBB; done
  FERDIG="FERDIG. Den nye vakta er i bruk for både byggingen og signeringen."
elif [ "$HVA" = signering ]; then
  # Byggingen stanses mens koden fra GitHub er i bruk, og startes igjen til slutt, også om noe går galt her.
  si "1 av 3: Signeringen får en egen, skjult bruker"
  [ ! -f "$PLIST" ] || { STANSET=1; launchctl bootout system/$JOBB 2>/dev/null || true; drep; }
  lag_signerer
  si "2 av 3: Kobler den til GitHub"; hent_tjeneste venner-signer-mac venner-signer-mac; velg vennebygg; hent_tjeneste venner-mac venner-mac,venner-mac-test; skriv_vakt
  si "3 av 3: Starter"; start_signerer
  velg vennebygg; [ -z "$STANSET" ] || { STANSET=""; last "$PLIST"; }
  velg vennesigner; FERDIG="FERDIG. Macen kan nå signere og sende vennenes apper til TestFlight."
else
si "1 av 6: Den skjulte brukeren vennebygg"; lag_bruker
si "2 av 6: Sjekker at vennebygg ikke når filene dine"; sjekk_tilgang; lag_signerer; velg vennebygg

si "3 av 6: Prøver simulatoren som vennebygg i bakgrunnen (noen minutter første gang)"
cat > "$ROT/bro.sh" <<'BRO'
#!/bin/bash
# Startes av launchd som root. Går inn i vennebyggs del av systemet og kjører skriptet som vennebygg, med bare det miljøet den skal ha.
U=$(id -u vennebygg) || exit 1
exec launchctl asuser "$U" /usr/bin/sudo -u vennebygg -H /usr/bin/env -i HOME="$HOME" USER="$USER" LOGNAME="$LOGNAME" SHELL="$SHELL" LANG="$LANG" PATH="$PATH" PROVE="$PROVE" DEVELOPER_DIR="$DEVELOPER_DIR" /bin/bash "$1"
BRO
cat > "$ROT/simprove.sh" <<'SIM'
#!/bin/bash
# Kjører i nøyaktig samme slags bakgrunnstjeneste som byggene. Starter en iPhone, åpner en app og tar et bilde. Ingen vinduer.
cd ~ || exit 1; rm -rf simprove simprove.ny simprove.png simprove.log
ut() { echo "$1" > simprove.ny; mv simprove.ny simprove; exit; }
( sleep 420; ut "startet ikke i tide"; ) & V=$!
[ ! -e simprove-rent ] || { rm -f simprove-rent; xcrun simctl shutdown all; xcrun simctl delete all; } >> simprove.log 2>&1
finn() { xcrun simctl list devices available 2>> simprove.log | sed -nE "s/^ *$1 \\(([0-9A-F-]{36})\\).*/\\1/p" | tail -1; }
for _ in 1 2 3; do S=$(finn 'iPhone [0-9]+'); [ -n "$S" ] || S=$(finn 'iPhone [^(]*'); [ -z "$S" ] || break; sleep 10; done
if [ -z "$S" ]; then # ingen ferdige: lag en av det som er installert
  RT=$(xcrun simctl list runtimes available 2>> simprove.log | sed -nE 's/^iOS .* - (com\.apple\.[A-Za-z0-9.-]+).*/\1/p' | tail -1); DT=$(xcrun simctl list devicetypes 2>> simprove.log | sed -nE 's/^iPhone [0-9]+ \((com\.apple\.[A-Za-z0-9.-]+)\).*/\1/p' | tail -1)
  [ -z "$RT" ] || [ -z "$DT" ] || S=$(xcrun simctl create "iPhone vennebygg" "$DT" "$RT" 2>> simprove.log)
fi
[ -n "$S" ] || { kill $V; ut "fant ingen iPhone. Hent iOS i Xcode under Settings og Components"; }
K="startet ikke"
{ xcrun simctl bootstatus "$S" -b && xcrun simctl launch "$S" com.apple.Preferences && sleep 3 && xcrun simctl io "$S" screenshot simprove.png; } >> simprove.log 2>&1 && [ -s simprove.png ] && K=virker
xcrun simctl shutdown "$S" 2>/dev/null; kill $V; ut "$K"
SIM
chmod 755 "$ROT/simprove.sh" "$ROT/bro.sh"
simprove() { # én prøve med $METODE. Svaret i SVAR
  som /bin/rm -rf $HJEM/simprove $HJEM/simprove.ny; SVAR=
  plist "$SIMPLIST" $JOBB.simprove "$ROT/simprove.sh" false
  for _ in $(seq 90); do SVAR=$(les simprove); [ -z "$SVAR" ] || break; sleep "${VENNE_PAUSE:-5}"; done
  launchctl bootout system/$JOBB.simprove 2>/dev/null || true; rm -f "$SIMPLIST"; drep; SVAR=${SVAR:-svarte ikke}
}
METODE=tjeneste; simprove
if [ "$SVAR" != virker ]; then echo "Første forsøk: simulatoren $SVAR. Prøver med nye simulatorer."; som /usr/bin/touch $HJEM/simprove-rent; simprove; fi
if [ "$SVAR" != virker ]; then echo "Andre forsøk: simulatoren $SVAR. Prøver den andre måten å starte tjenesten på."; METODE=bro; simprove; fi
echo "$SVAR ($METODE)" > "$ROT/simulator"
if [ "$SVAR" != virker ]; then
  les simprove.log | tail -n 8
  stopp "Simulatoren $SVAR. Ingen byggetjeneste er startet, så vennenes apper kan ikke bygges ennå. Send Claude det som står over. Linja med «fjern» rydder bort alt."
fi
echo "Den virker."

si "4 av 6: Kobler byggingen til GitHub"; M=$METODE; hent_tjeneste venner-mac venner-mac,venner-mac-test
si "5 av 6: Kobler signeringen til GitHub"; velg vennesigner; hent_tjeneste venner-signer-mac venner-signer-mac
# Først nå, når koden er brukt opp, får noe starte.
si "6 av 6: Starter"; start_signerer; velg vennebygg; METODE=$M; start_vakt; FERDIG="FERDIG. Macen bygger nå for vennene når den er ledig. Ellers venter byggene."
fi
if [ -n "$PROVE" ]; then si "Klar til prøve"; exit 0; fi
for _ in $(seq 60); do
  if pgrep -u "$(id -u $B)" -f 'Runner\.Listener' >/dev/null; then printf '\033[32m\n%s\033[0m\n' "$FERDIG"; exit 0; fi
  sleep 2
done
echo "Ferdig satt opp, men Macen er opptatt akkurat nå (kjør linja med «status» for å se hvorfor). Den melder seg på av seg selv."
exit 0
}
