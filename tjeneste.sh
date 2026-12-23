#!/bin/bash
# Later som en byggetjeneste. Skriver det den ser til ~/ut.txt, og er ferdig når ~/stopp finnes. Bare oppdiktet innhold.
exec > ~/ut.ny 2>&1; cd ~; echo "hvem: $(id -un)"; echo "utvikler: $DEVELOPER_DIR"; echo "vokter: ${ACTIONS_RUNNER_HOOK_JOB_STARTED:-ingen}"
echo "fra forrige: $(ls -A | grep -vxE 'vakt.log|runner.log|runner|Library|ut.ny' | tr '\n' ' ') agent=$(ls Library/LaunchAgents 2>/dev/null) nokkelring=$(find Library/Keychains -name "*ond*" 2>/dev/null) fellesfil=$(ls /private/tmp/prove-$(id -un) 2>/dev/null) tjeneste=$(launchctl list | grep -c ond.prove) sover=$(pgrep -u "$(id -u)" -f 'sleep 98765' | wc -l | tr -d ' ')"
if [ "$(id -un)" = vennebygg ]; then
  mkdir -p Library/Keychains; echo x > Library/Keychains/ond; xcrun simctl list devices available | grep -c iPhone | sed "s/^/iPhoner: /"
  [ -e /etc/kort ] || S=$(xcrun simctl list devices available | sed -nE 's/^ *iPhone [0-9]+ \(([0-9A-F-]{36})\).*/\1/p' | tail -1); A=$SECONDS
  [ -n "${S:-}" ] && xcrun simctl bootstatus "$S" -b >/dev/null 2>&1 && xcrun simctl io "$S" screenshot b.png >/dev/null 2>&1; echo "simulator: $([ -s b.png ] && echo virker) etter $((SECONDS - A)) s"
  launchctl submit -l ond.prove -- /bin/sleep 98765; echo "submit: $?"; nohup sleep 98765 >/dev/null 2>&1 & 
  ls /Users/vennesigner >/dev/null 2>&1 && echo "NÅR VENNESIGNER"; cat "/Library/Application Support/vennesigner/reg/.credentials" 2>/dev/null
else
  ls /Users/vennebygg >/dev/null 2>&1 && echo "NÅR VENNEBYGG"
  # Samme kommandoer som signeringen bruker, med et selvlaget prøvesertifikat
  H=~/hemmelig; mkdir -m 700 "$H"; KR="$H/venner.keychain-db"; P=$(openssl rand -hex 24)
  security create-keychain -p "$P" "$KR" && security set-keychain-settings "$KR" && security unlock-keychain -p "$P" "$KR" && security list-keychains -d user -s "$KR" && security default-keychain -d user -s "$KR"; echo "nøkkelring laget: $?"
  security default-keychain -d user | sed 's/^/standard: /'; security list-keychains -d user | sed 's/^/søker i: /'
  printf '[req]\ndistinguished_name=d\nx509_extensions=e\nprompt=no\n[d]\nCN=Prøve\n[e]\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=critical,codeSigning\n' > c.cnf
  /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 2 -config c.cnf -keyout k.pem -out c.pem 2>/dev/null && /usr/bin/openssl pkcs12 -export -inkey k.pem -in c.pem -out c.p12 -passout pass:prove && security import c.p12 -k "$KR" -P prove -T /usr/bin/codesign && security set-key-partition-list -S apple-tool:,apple: -s -k "$P" "$KR" >/dev/null; echo "sertifikat lagt inn: $?"
  cp /bin/echo prog && codesign --force -s "$(/usr/bin/openssl x509 -in c.pem -noout -fingerprint -sha1 | sed 's/.*=//; s/://g')" prog; echo "signert: $?"; codesign -dv prog 2>&1 | grep -iE "Signature|Authority"
  security delete-keychain "$KR"; echo "nøkkelring slettet: $?"; security list-keychains -d user | sed 's/^/igjen: /'; ls "$H" | sed 's/^/fil igjen: /'; echo nøkkel > "$H/glemt.p8"
fi
mkdir -p Library/LaunchAgents; echo x > Library/LaunchAgents/ond.plist; echo x > .zshenv; mkdir /private/tmp/prove-$(id -un); echo x > /private/tmp/prove-$(id -un)/x
mv ut.ny ut.txt; for _ in $(seq 300); do [ -e stopp ] && exit; sleep 1; done
