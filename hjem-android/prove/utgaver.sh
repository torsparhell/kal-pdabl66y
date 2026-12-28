#!/bin/bash
# Lager kode til prøven av «kode over nett»: én ny utgave der tittelen er endret, én som krasjer, og én med feil sha.
#   utgaver.sh <mappe>
set -euo pipefail
UT="${1:?mappe}"; mkdir -p "$UT"; cd "$(dirname "$0")/../../hjem-rn"
cp telefon/Velg.tsx /tmp/Velg.for; trap 'cp /tmp/Velg.for telefon/Velg.tsx' EXIT
sed -i 's/<Skall tittel="Fliser"/<Skall tittel="Over nett"/' telefon/Velg.tsx; grep -q 'tittel="Over nett"' telefon/Velg.tsx
bash android-bygg/publiser.sh "$UT/ny"; NY=$(basename "$UT"/ny/*[0-9a-f].txt .txt | grep -v ressurser | head -1); cp "$UT/ny/$NY.txt" "$UT/$NY.txt"
T=$(mktemp -d); python3 -c "print('var s=\"' + 'x'*4000 + '\"; throw new Error(\"prøven krasjer \" + s.length);')" > "$T/o.js"
node_modules/hermes-compiler/hermesc/linux64-bin/hermesc -w -emit-binary -O -out "$T/o.hbc" "$T/o.js"
{ echo "hjem-rn-android 1"; base64 -w 76 "$T/o.hbc"; } > "$T/f"; OD=$(sha256sum "$T/f" | cut -d' ' -f1); mv "$T/f" "$UT/$OD.txt"
FEIL=$(printf 'feil' | sha256sum | cut -d' ' -f1); cp "$UT/$NY.txt" "$UT/$FEIL.txt"
M=$(bash android-bygg/motor.sh); u() { echo "{\"plattform\":\"android\",\"kode\":\"http://10.0.2.2:8787/kode/$1.txt\",\"sha\":\"$1\",\"motor\":\"$M\",\"bro\":1}"; }
echo "{\"ny\":$(u "$NY"),\"odelagt\":$(u "$OD"),\"feilsha\":$(u "$FEIL")}" > "$UT/utgaver.json"; cat "$UT/utgaver.json"
