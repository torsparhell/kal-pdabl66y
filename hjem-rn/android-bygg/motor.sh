#!/bin/bash
# Motoren på Android: det som ikke kan endres over nett. Er aldri lik iPhones, så de to kan ikke få hverandres kode.
set -euo pipefail
cd "$(dirname "$0")/.."
echo "a$(cat package-lock.json app.json android-bygg/bygg.sh android-bygg/klargjor.py android-bygg/HjemRN.kt | tr -d '\r' | sha256sum | cut -c1-12)"
