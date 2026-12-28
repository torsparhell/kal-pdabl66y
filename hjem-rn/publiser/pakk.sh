#!/bin/bash
# Pakker React Native-koden til én fil som appen kan hente over nett (Tor 28.12.2026). Skriver sha og motor.
# Ligger utenfor skript/, for endringer her skal ikke gi ny motor.
set -euo pipefail
cd "$(dirname "$0")/.."
UT="${1:?mappe}"; mkdir -p "$UT"
[ -d node_modules ] || npm ci --no-audit --no-fund --ignore-scripts
npx tsc --noEmit
npx expo export:embed --platform ios --dev false --entry-file index.ts --bundle-output "$UT/ny.js"
SHA=$(sha256sum "$UT/ny.js" | cut -d' ' -f1); mv "$UT/ny.js" "$UT/$SHA.js"
MOTOR=$(cat package-lock.json app.json skript/*.sh skript/*.py | sha256sum | cut -c1-12)
echo "sha=$SHA"; echo "motor=$MOTOR"
