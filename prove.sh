#!/bin/bash
# Prøver oppsettet på en ny Mac hos GitHub. Ingen hemmeligheter, ingen kode fra noen app.
set -uo pipefail; N=ny/oppsett.sh; G=gammel.sh; F=0; V=/Users/vennebygg; S=/Users/vennesigner; AS="/Library/Application Support"
ok() { echo "ok: $1"; }; feil() { echo "::error::$1"; F=1; }; del() { echo; echo "=== $1 ($SECONDS s)"; }; er() { if eval "$2"; then ok "$1"; else feil "$1"; fi; }
vent() { for _ in $(seq "${2:-60}"); do eval "$1" && return 0; sleep 2; done; return 1; }
alt() { stat -f '%Lp %N' "$HOME"; xcode-select -p; pmset -g custom; security list-keychains -d user; security default-keychain -d user; dscl . -read "/Users/$USER" | grep -v -i "timestamp"; }; alt > /tmp/for.txt
kjor() { sudo VENNE_PROVE=1 bash -s "${@:2}" < "$1"; }
borte() { ! id vennebygg 2>/dev/null && ! id vennesigner 2>/dev/null && [ ! -e $V ] && [ ! -e $S ] && [ ! -e "$AS/vennebygg" ] && [ ! -e "$AS/vennesigner" ] && [ -z "$(ls /Library/LaunchDaemons | grep sparhell)" ]; }
gaar() { sudo launchctl print system/no.sparhell.$1 >/dev/null 2>&1; }
runde() { # brukeren, hva som ventes: slutter forrige jobb og viser neste
  sudo test -e /Users/$1/ut.txt && { sudo -u $1 touch /Users/$1/stopp; vent "! sudo test -e /Users/$1/ut.txt" 60; }
  vent "sudo test -e /Users/$1/ut.txt" 150 || { feil "$1: jobben startet ikke"; sudo tail -20 /Users/$1/vakt.log /Users/$1/runner.log; sudo ls -laR /Users/$1 | head -40; return 1; }; sudo cat /Users/$1/ut.txt | tee /tmp/ut.txt; }

del "batterilesingen med macOS sin egen bash"
cat > b.sh <<'B'
pmset() { [ -z "$P" ] || printf "Now drawing from '%s Power'\n -InternalBattery-0 (id=4653155)\t%s%%; discharging; 3:10 remaining present: true\n" "$K" "$P"; }
eval "$(grep '^strom()' ny/oppsett.sh)"; t() { K=$1 P=$2; strom $3 && r=ja || r=nei; [ $r = $4 ] || { echo "$* ga $r"; exit 1; }; }
t AC 5 20 ja; t Battery 100 20 ja; t Battery 20 20 ja; t Battery 19 20 nei; t Battery 15 15 ja; t Battery 14 15 nei; t Battery 9 15 nei; t Battery "" 15 nei
K=Battery P=63; eval "$(grep '^  echo "Strøm' ny/oppsett.sh)"
B
/bin/bash --version | head -1; er "batteri" '/bin/bash b.sh > b.txt; r=$?; cat b.txt; [ $r = 0 ] && [ "$(cat b.txt)" = "Strøm: på batteri 63%" ]'
sudo touch /etc/kort; del "ren installasjon"; kjor $N || feil "installasjonen"
er "begge brukerne er skjulte og uten passord" '[ "$(for b in vennebygg vennesigner; do dscl . -read /Users/$b IsHidden | tr -d "\n"; done | grep -o "IsHidden: 1" | wc -l | tr -d " ")" = 2 ]'
er "ingen av dem er administrator" '! dseditgroup -o checkmember -m vennebygg admin >/dev/null && ! dseditgroup -o checkmember -m vennesigner admin >/dev/null'
er "begge vaktene går" 'gaar vennebygg && gaar vennesigner'; er "vakta har pakket ut byggetjenesten" 'vent "sudo test -x $S/runner/config.sh" 60'
er "ingen vinduer" '! ps -axo user=,comm= | grep -E "^venne.*(Simulator\.app|loginwindow)"'
sudo cat "$AS/vennebygg/simulator"

del "jobber: to etter hverandre for hver bruker"
mkdir t; cp tjeneste.sh t/run.sh; chmod 755 t/run.sh; COPYFILE_DISABLE=1 tar -czf t.tgz -C t .; for b in vennebygg vennesigner; do sudo cp t.tgz "$AS/$b/runner.tgz"; sudo launchctl kickstart -k system/no.sparhell.$b; done
for b in vennesigner vennebygg; do
  echo "--- $b, første"; vent "! sudo test -e /Users/$b/runner/config.sh" 60; runde $b; echo "--- $b, andre"; runde $b
  er "$b: ingenting fra forrige jobb" 'grep -q "fra forrige:  agent= nokkelring= fellesfil= tjeneste=0 sover=0" /tmp/ut.txt'; er "$b når ikke den andre" '! grep -q NÅR /tmp/ut.txt'
done
er "nye simulatorer er på plass etter tømming" '[ "$(sed -n "s/^iPhoner: //p" /tmp/ut.txt)" -gt 0 ]'
runde vennesigner >/dev/null; er "midlertidig nøkkelring i bakgrunnen" 'grep -q "nøkkelring laget: 0" /tmp/ut.txt && grep -q "signert: 0" /tmp/ut.txt && grep -q "nøkkelring slettet: 0" /tmp/ut.txt && grep -q "standard: .*venner.keychain-db" /tmp/ut.txt && grep -q "søker i: .*venner.keychain-db" /tmp/ut.txt && ! grep -q "igjen: " /tmp/ut.txt'
er "vokteren er koblet til bare signeringen" 'grep -q "vokter: .*vennesigner/vokter.sh" /tmp/ut.txt'
er "nøkkelringen til den som er logget inn er urørt" 'alt | diff /tmp/for.txt -'
sudo tail -n 12 $V/vakt.log $S/vakt.log

del "bare vakta"; for b in vennebygg vennesigner; do echo gammel | sudo tee "$AS/$b/vakt.sh" >/dev/null; done; kjor $N vakt || feil vakt; sleep 8; er "ny vakt i begge, og begge går" 'grep -q "strom 20" "$AS/vennebygg/vakt.sh" && grep -q "strom 20" "$AS/vennesigner/vakt.sh" && sudo launchctl print system/no.sparhell.vennebygg | grep -q "state = running" && sudo launchctl print system/no.sparhell.vennesigner | grep -q "state = running"'; sudo tail -3 $V/vakt.log; pmset -g batt; sudo bash $N status
kjor $N fjern; er "alt er borte" borte; er "brukeren, Xcode-valget, nøkkelringene og strøminnstillingene er uendret" 'alt | diff /tmp/for.txt -'
echo; [ $F = 0 ] && echo "ALT STEMMER"; exit $F
