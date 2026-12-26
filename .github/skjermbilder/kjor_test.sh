#!/bin/bash
# Prøve av kjor.sh uten simulator (26.12.2026, funn gj-oppsett-skjermbilder-gront-ved-krasj): oppdiktede xcrun, sips og defaults.
#   bash .github/skjermbilder/kjor_test.sh
# 1) appen blir ferdig → kode 0   2) appen krasjer etter ett bilde → kode 1, og bildet ligger likevel klart til opplasting
set -u
HER="$(cd "$(dirname "$0")" && pwd)"
feil=0
prov() {
  local navn="$1" ferdig="$2" ventet="$3" T; T=$(mktemp -d)
  mkdir -p "$T/bin" "$T/data/Documents/skjermbilder" "$T/tmp"
  echo x > "$T/data/Documents/skjermbilder/forste.klar"
  echo png > "$T/data/Documents/skjermbilder/forste-app.png"
  [ "$ferdig" = ja ] && echo ok > "$T/data/Documents/skjermbilder/ferdig.txt"
  cat > "$T/bin/xcrun" <<XC
#!/bin/bash
case "\$*" in
  *"simctl launch"*) echo "no.oppdiktet: 999999999";;
  *get_app_container*) echo "$T/data";;
  *"io "*screenshot*) for a in "\$@"; do f="\$a"; done; echo png > "\$f";;
esac
exit 0
XC
  printf '#!/bin/bash\necho "  pixelWidth: 1398"\n' > "$T/bin/sips"
  printf '#!/bin/bash\nexit 0\n' > "$T/bin/defaults"
  chmod +x "$T/bin"/*
  PATH="$T/bin:$PATH" RUNNER_TEMP="$T/tmp" GITHUB_STEP_SUMMARY="$T/sammendrag" APP=prove UDID=x BUNDLE=no.oppdiktet APPSTI=x \
    bash "$HER/kjor.sh" > "$T/ut.txt" 2>&1
  local kode=$? bilder; bilder=$(ls "$T/tmp/skjermbilder"/*/*.png 2>/dev/null | wc -l | tr -d ' ')
  if [ "$kode" = "$ventet" ] && [ "$bilder" -ge 1 ]; then echo "✓ $navn (kode $kode, $bilder bilder)"; else echo "✗ $navn: kode $kode, ventet $ventet, $bilder bilder"; tail -5 "$T/ut.txt"; feil=1; fi
  rm -rf "$T"
}
prov "appen ble ferdig: grønt" ja 0
prov "appen krasjet etter ett bilde: rødt, bildene er med" nei 1
exit $feil
