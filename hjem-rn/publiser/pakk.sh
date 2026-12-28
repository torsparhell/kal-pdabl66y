#!/bin/bash
# Pakker React Native-koden til én fil som appen kan hente over nett (Tor 28.12.2026). Skriver sha og motor.
# Ligger utenfor skript/, for endringer her skal ikke gi ny motor.
set -euo pipefail
cd "$(dirname "$0")/.."
UT="${1:?mappe}"; mkdir -p "$UT"
[ -d node_modules ] || npm ci --no-audit --no-fund --ignore-scripts
npx tsc --noEmit
RES=$(mktemp -d); trap 'rm -rf "$RES"' EXIT
npx expo export:embed --platform ios --dev false --entry-file index.ts --bundle-output "$UT/ny.js" --assets-dest "$RES"
# Bare selve koden hentes. Et bilde, en font eller en lyd som følger med fila, ville manglet på skjermen uten at noen fikk vite det.
if [ -n "$(find "$RES" -type f)" ]; then
  echo "::error::Koden over nett kan ikke ha egne filer med seg. Legg dem på nett (https) og bruk adressen, eller ta dem med i et nytt bygg:"; (cd "$RES" && find . -type f | head -20); rm -f "$UT/ny.js"; exit 1
fi
SHA=$(sha256sum "$UT/ny.js" | cut -d' ' -f1); mv "$UT/ny.js" "$UT/$SHA.js"
MOTOR=${RN_MOTOR:-$(cat package-lock.json app.json skript/*.sh skript/*.py | sha256sum | cut -c1-12)}
BRO=$(sed -n 's/^ *static let bro = \([0-9]*\)$/\1/p' ../hjem-ios/Hjem/ReactVegg.swift)
echo "sha=$SHA"; echo "motor=$MOTOR"; echo "bro=$BRO"
