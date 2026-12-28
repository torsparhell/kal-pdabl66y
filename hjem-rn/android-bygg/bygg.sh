#!/bin/bash
# Lager React Native-biblioteket Hjemme for Android lenker til: hjem-rn/artifacts/android/maven (Tor 28.12.2026).
# Gjør bare den tunge delen (innebygd kode). JavaScript-koden pakkes for seg av kode.sh, så en endring i flisene ikke
# bygger dette på nytt. Samme motor hentes ferdig fra HJEM_RN_LAGER. Bygges i en kopi: app.json i repoet er iPhones.
# ABI: prosessortypene, f.eks. «arm64-v8a,x86_64».
set -euo pipefail
cd "$(dirname "$0")/.."
RN="$PWD"; ABI="${ABI:-arm64-v8a}"
MOTOR=$(bash android-bygg/motor.sh)
LAGER="${HJEM_RN_LAGER:-$HOME/.cache/hjem-rn-android}"; FERDIG="$LAGER/$MOTOR-${ABI//,/_}"; UT="$RN/artifacts/android/maven"

if [ ! -f "$FERDIG/ferdig.txt" ]; then
  K="${HJEM_RN_BYGG:-${RUNNER_TEMP:-/tmp}}/hr"; rm -rf "$K"; mkdir -p "$K"
  cp -R package.json package-lock.json app.json tsconfig.json assets android-bygg "$K/"
  cd "$K"
  echo "import { registerRootComponent } from 'expo'; registerRootComponent(() => null);" > index.ts
  npm ci --no-audit --no-fund
  python3 android-bygg/klargjor.py app
  CI=1 npx expo prebuild --platform android --no-install
  python3 android-bygg/klargjor.py vert "$MOTOR"
  (cd android && ./gradlew --no-daemon --stacktrace publishBrownfieldReleasePublicationToLokalRepository "-PreactNativeArchitectures=$ABI")
  cd "$RN"
  mkdir -p "$LAGER"
  # De tre nyeste beholdes
  ls -dt "$LAGER"/*/ 2>/dev/null | tail -n +3 | while read -r g; do rm -rf "$g"; done || true
  rm -rf "$FERDIG"; mkdir -p "$FERDIG"; cp -R "$K/artifacts/maven/." "$FERDIG/"; echo ok > "$FERDIG/ferdig.txt"
  ls "$FERDIG/no/sparhell/hjem/hjemrn/1.0.0"; du -sh "$FERDIG"
  rm -rf "$K" || true
fi
rm -rf "$UT"; mkdir -p "$UT"; cp -R "$FERDIG/." "$UT/"
echo "React Native-biblioteket for Android er klart (motor $MOTOR, $ABI)"; du -sh "$UT"
