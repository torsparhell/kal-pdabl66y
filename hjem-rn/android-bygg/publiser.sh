#!/bin/bash
# Lager fila som kan legges ut over nett til Android, og skriver oppføringen til raden «hjem.prove.rn» (se telefon/KOBLE-android.md).
#   publiser.sh <mappe>      (npm ci må være kjørt)
# Fila er tekst (én linje om hva det er, så koden i base64), så den kan ligge i tabellen hjem_rn_filer som koden til iPhone.
set -euo pipefail
cd "$(dirname "$0")/.."
UT="${1:?mappe}"; mkdir -p "$UT"; UT="$(cd "$UT" && pwd)"; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
bash android-bygg/kode.sh "$T/k"
{ echo "hjem-rn-android 1"; base64 -w 76 "$T/k/assets/index.android.bundle"; } > "$T/fil"
SHA=$(sha256sum "$T/fil" | cut -d' ' -f1); mv "$T/fil" "$UT/$SHA.txt"
BRO=$(grep -oE 'const val BRO = [0-9]+' ../hjem-android/app/src/main/java/no/sparhell/hjem/rn/RNKode.kt | grep -oE '[0-9]+$')
echo "Fil: $UT/$SHA.txt ($(wc -c < "$UT/$SHA.txt") tegn)"
echo "Oppføring i v.android.utgaver:"
echo "{\"plattform\":\"android\",\"kode\":\"<adressen til fila>\",\"sha\":\"$SHA\",\"motor\":\"$(bash android-bygg/motor.sh)\",\"bro\":$BRO}"
# Et bilde eller en skrift som er ny siden bygget, finnes ikke i appen og kommer ikke med her.
(cd "$T/k/res" && find . -type f ! -name keep.xml | sort) > "$UT/$SHA.ressurser.txt"
