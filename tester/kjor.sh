#!/bin/bash
# Kjører testene av den delte koden og regnereglene i iPhone- og Mac-appene (22.12.2026). Trenger en Mac med Xcode.
#   tester/kjor.sh                       alle
#   tester/kjor.sh Budsjett Gjoreliste   bare disse (navnene på mappene i tester/Tester)
#   git diff --name-only main | tester/kjor.sh --endret    de som berøres av filene på stdin
# Testene bruker den ekte appkoden (lenker i tester/Kilder), men aldri nett, nøkkelring, varsler eller filene til appene:
# nettet er stengt med sandbox-exec, hjemmemappa er midlertidig, og nøkkelringen, varslene og innstillingene er testenes egne
# (tester/Hjelp).
set -euo pipefail
cd "$(dirname "$0")"

# Kildesjekken (tester/kildesjekk.py): koblinger i skjermene som ikke kan kjøres som test. Kjøres alltid. Rød = rødt prøvebygg (26.12.2026).
python3 kildesjekk.py || { echo "::error file=tester/kildesjekk.py::Kildesjekken er rød: se linjene med ✗ i loggen"; exit 1; }

if [ "${1:-}" = "--endret" ]; then
  FILER=$(cat)
  V=()
  berort() { grep -qE "$1" <<<"$FILER"; }
  if berort '^(felles/(Sources|Package)|tester/(Package|kjor|Hjelp|Tester/Felles))'; then V=(Felles Kalender Gjoreliste Budsjett Mote Regnskap Brev Jobb Hjem LokalKI)
  else
    berort '^(felles/Kalender|almanakk-(ios|mac)/|tester/.*Kalender)' && V+=(Kalender)
    berort '^(felles/(Handle|Pausespill)/|gjoreliste-(ios|mac)/|tester/.*Gjoreliste)' && V+=(Gjoreliste)
    berort '^(budsjett-(ios|mac)/|tester/.*Budsjett)' && V+=(Budsjett)
    berort '^(mote-(ios|mac)/|tester/.*Mote)' && V+=(Mote)
    berort '^(felles/(Regnskap|Epost)/|regnskap-(ios|mac)/|tester/.*Regnskap)' && V+=(Regnskap)
    berort '^(brev-(ios|mac)/|felles/(Kalender|Regnskap|Epost)|tester/.*Brev)' && V+=(Brev)
    berort '^(jobb-ios/|tester/.*Jobb)' && V+=(Jobb)
    berort '^(hjem-(ios|mac)/|tester/.*Hjem)' && V+=(Hjem)
    berort '^(ny1-(ios|mac)/|tester/.*LokalKI)' && V+=(LokalKI)
  fi
  [ ${#V[@]} -gt 0 ] || { echo "Ingen tester berøres."; exit 0; }
  set -- "${V[@]}"
fi

export TESTER_MODULER="$*"
export TZ=Europe/Oslo
BYGG="${TESTER_BYGG:-.build}"
# Kopier uten selve appen (@main) eller uten skjermene, se Hjelp/uten-skjermer.py
kopi() { python3 Hjelp/uten-skjermer.py --bare-app "Kilder/$1/Kopi" "../$2"; }
# Budsjett og Gjøreliste er lenket fil for fil. Filer Mac-appen har fått siden sist, lenkes inn her, ellers blir testene røde
# («cannot find … in scope») hver gang en app får en ny fil (22.12.2026: Undergrupper.swift).
nye_lenker() { # <modul> <mac-mappe> <navnet på mac-mappa med kode>
  { grep -hoE 'path = "?\.\./[^;"]+\.swift' ../"$2"/*.xcodeproj/project.pbxproj | sed -E 's/^path = "?\.\.\///'; ls ../"$2/$3"/*.swift | sed 's#^\.\./##'; } | sort -u |
  while IFS= read -r f; do
    case $f in *App.swift) continue;; esac
    [ -e "Kilder/$1/$(basename "$f")" ] || { ln -sfn "../../../$f" "Kilder/$1/$(basename "$f")"; echo "Ny fil med i testene: $f"; }
  done
}
for m in ${TESTER_MODULER:-Budsjett Gjoreliste}; do
  case $m in
    Budsjett) nye_lenker $m budsjett-mac BudsjettMac;;
    Gjoreliste) nye_lenker $m gjoreliste-mac GjorelisteMac;;
  esac
done
for m in ${TESTER_MODULER:-Budsjett Gjoreliste Kalender Regnskap Brev Jobb}; do
  case $m in
    Budsjett) kopi $m budsjett-mac/BudsjettMac/BudsjettMacApp.swift;;
    Gjoreliste) kopi $m gjoreliste-mac/GjorelisteMac/GjorelisteMacApp.swift;;
    Kalender) kopi $m almanakk-mac/AlmanakkMac/AlmanakkMacApp.swift;;
    Regnskap) kopi $m regnskap-ios/Regnskap/RegnskapApp.swift;;
    Brev) kopi $m brev-mac/BrevMac/BrevMacApp.swift;;
    Jobb) J=../jobb-ios/Jobb; python3 Hjelp/uten-skjermer.py Kilder/Jobb/Kopi $J/TPO.swift $J/Dagsverk.swift $J/Kalender.swift $J/JobbEksport.swift
      # Bare i testkopien: filene skrives uten «lås når telefonen er låst». På en låst MacBook kunne testen ellers ikke lese
      # fila den nettopp skrev («Operation not permitted»), og Jobb-testen var rød fra 25.12 kveld uten feil i appen (26.12.2026).
      perl -pi -e 's/, \.completeFileProtectionUnlessOpen\]/]/' Kilder/Jobb/Kopi/*.swift;;
  esac
done
echo "Tester: ${TESTER_MODULER:-alle}"
LOGG=$(mktemp)
start=$(date +%s)
feil=0
set +e   # herfra avgjør PIPESTATUS
swift build --build-tests --scratch-path "$BYGG" 2>&1 | tee "$LOGG" | grep -E '(^|[^a-z])error:|^Build complete' | sort -u | head -60
[ "${PIPESTATUS[0]}" = 0 ] || feil=1
echo "Bygget på $(( $(date +%s) - start )) s"
if [ $feil = 0 ]; then
  HJEM=$(mktemp -d); mkdir -p "$HJEM/Library/Application Support" "$HJEM/Library/Caches" "$HJEM/Library/Preferences"
  start=$(date +%s)
  SPERRE='(version 1)(allow default)(deny network*)'
  for m in "Application Support" "Group Containers" Containers Keychains; do SPERRE+="(deny file-write* (subpath \"$HOME/Library/$m\"))"; done
  kjor() {
    CFFIXED_USER_HOME="$HJEM" sandbox-exec -p "$SPERRE" \
      swift test --skip-build --disable-sandbox --scratch-path "$BYGG" "$@" 2>&1 | tee -a "$LOGG" | grep -vE "^Test Case.*(started|passed)|^Test Suite|Executed|CoreData|^Møter"
    [ "${PIPESTATUS[0]}" = 0 ] || feil=1
  }
  : > "$LOGG"
  # Månedene i Budsjett også med maskinen i en annen tidssone (Tor i utlandet)
  case " ${TESTER_MODULER:-Budsjett} " in *" Budsjett "*) TZ=Asia/Tokyo kjor --filter MaanedTester;; esac
  kjor
  rm -rf "$HJEM" "$HOME"/Library/Preferences/no.sparhell.tester.*.plist
  grep -A1 "^Test Suite 'All tests'\|^Test Suite 'Selected tests'" "$LOGG" | awk '/Executed/ { n += $2; for (i = 3; i < NF; i++) { if ($(i+1) ~ /^failure/) f += $i; if ($(i+1) ~ /^tests?$/ && $(i+2) == "skipped") h += $i } } END { print n+0 " tester, " f+0 " feil, " h+0 " hoppet over" }'
  echo "Kjørt på $(( $(date +%s) - start )) s"
fi
if [ $feil != 0 ]; then
  grep -E 'error:' "$LOGG" | grep -v CoreData | sort -u | head -40 | while IFS= read -r l; do
    f=$(sed -E 's#^(/[^:]+):([0-9]+).*#\1#' <<<"$l"); n=$(sed -E 's#^(/[^:]+):([0-9]+).*#\2#' <<<"$l")
    if [ -f "$f" ]; then
      f=$(python3 -c 'import os,sys;print(os.path.relpath(os.path.realpath(sys.argv[1]),os.path.realpath("..")))' "$f")
      echo "::error file=$f,line=$n::$(sed -E 's#^/[^:]+:[0-9]+:([0-9]+:)? *error: *##' <<<"$l" | cut -c1-300)"
    else echo "::error::$(cut -c1-300 <<<"$l")"; fi
  done
  exit 1
fi
