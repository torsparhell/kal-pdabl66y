#!/bin/bash
# Pakker React Native-koden for Android. Skriver fila (ferdig oversatt for motoren Hermes), bildene og skriftene.
#   kode.sh <mappe>   → <mappe>/assets/index.android.bundle og <mappe>/res/…  (følger med appen)
# Den samme fila kan legges ut over nett (publiser-android.sh).
set -euo pipefail
cd "$(dirname "$0")/.."
UT="${1:?mappe}"; rm -rf "$UT"; mkdir -p "$UT/assets" "$UT/res"; UT="$(cd "$UT" && pwd)"
[ -d node_modules/expo ] || npm ci --no-audit --no-fund --ignore-scripts
npx expo export:embed --platform android --dev false --minify true --entry-file index.ts --bundle-output "$UT/ny.js" --assets-dest "$UT/res"
case "$(uname -s)" in Linux) H=linux64-bin/hermesc ;; Darwin) H=osx-bin/hermesc ;; *) H=win64-bin/hermesc.exe ;; esac
chmod +x "node_modules/hermes-compiler/hermesc/$H" 2>/dev/null || true
"node_modules/hermes-compiler/hermesc/$H" -w -emit-binary -O -max-diagnostic-width=80 -out "$UT/assets/index.android.bundle" "$UT/ny.js"
rm -f "$UT/ny.js"
echo "Koden er pakket: $(wc -c < "$UT/assets/index.android.bundle") tegn"
