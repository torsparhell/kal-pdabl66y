#!/bin/bash
# Setter opp Lokal KI-hjelperen på MacBooken. Trygt å kjøre flere ganger.
set -Eeuo pipefail
cd "$(dirname "$0")"; ROT="$PWD"
MERKE=no.sparhell.lokalki-hjelper
PLIST="$HOME/Library/LaunchAgents/$MERKE.plist"
TS=/Applications/Tailscale.app/Contents/MacOS/Tailscale
export TAILSCALE_BE_CLI=1
mkdir -p motor modeller logg arbeid
# Alt som skrives her, ligger også i loggen, så Claude kan lese den selv
exec > >(tee logg/installasjon.txt) 2>&1
trap 'k=$?; [ "$BASH_SUBSHELL" -gt 0 ] && exit $k; trap - ERR; echo; echo "IKKE FERDIG. Stoppet på linje $LINENO (kode $k). Si «stoppet» til Claude."; sleep 1; exit 1' ERR
echo "Lokal KI-hjelper $(date "+%d.%m %H.%M")"
"$TS" status >/dev/null || { echo "Tailscale er ikke logget på. Åpne Tailscale og kjør denne på nytt."; exit 1; }

hent() { # adresse fil minste-størrelse
  if [ -f "$2" ]; then echo "  har $2"; return; fi
  echo "  henter $2"
  local n k
  for n in 1 2 3 4 5; do
    k=0; curl -fL --connect-timeout 30 -C - --progress-bar -w '  svar %{http_code}, %{size_download} byte\n' -o "$2.del" "$1" || k=$?
    [ $k = 0 ] && break
    echo "  forsøk $n gikk ikke (curl-kode $k)"
    # 33 og 36: kan ikke fortsette på en halv fil. Da begynner vi på nytt.
    case $k in 33|36) rm -f "$2.del";; esac
    sleep $((n * 3))
  done
  if [ "$k" != 0 ]; then echo "  Fikk ikke lastet ned $2"; return 1; fi
  if [ "$(stat -f %z "$2.del")" -lt "$3" ]; then echo "  Filen ble for liten: $2"; rm -f "$2.del"; return 1; fi
  mv "$2.del" "$2"
}
nyeste() { # repo: navn på nyeste utgave
  curl -fsSLI -o /dev/null -w '%{url_effective}' "https://github.com/$1/releases/latest" | sed 's#.*/##'
}
echo "1/4 Språkmotoren (llama.cpp)"
if [ ! -x motor/llama/llama-server ]; then
  # «Nyeste utgave» der har ikke Mac-fila. Den ligger på byggene som heter b og et tall, så vi leter etter selve fila.
  curl -fsSL --retry 3 -o arbeid/utgaver.json "https://api.github.com/repos/ggml-org/llama.cpp/releases?per_page=40"
  U=$(/usr/bin/python3 -c 'import json; print(next((a["browser_download_url"] for u in json.load(open("arbeid/utgaver.json")) for a in u["assets"] if a["name"].startswith("llama-b") and a["name"].endswith("-bin-macos-arm64.tar.gz")), ""))')
  [ -n "$U" ] || { echo "Fant ingen Mac-utgave av llama.cpp."; false; }
  echo "  henter ${U##*/}"; rm -rf arbeid/llama; mkdir -p arbeid/llama
  curl -fL --retry 3 --progress-bar -o arbeid/llama.tgz "$U"
  tar -xzf arbeid/llama.tgz -C arbeid/llama
  S=$(find arbeid/llama -name llama-server -type f | head -1); [ -n "$S" ]
  rm -rf motor/llama; mv "$(dirname "$S")" motor/llama
fi
motor/llama/llama-server --version 2>&1 | head -1 || true
echo "2/4 Talemotoren (whisper.cpp), bygges her, noen minutter"
if [ ! -x motor/whisper-server ]; then
  V=$(nyeste ggml-org/whisper.cpp); rm -rf arbeid/w; mkdir -p arbeid/w
  curl -fL --progress-bar "https://github.com/ggml-org/whisper.cpp/archive/refs/tags/$V.tar.gz" | tar -xz -C arbeid/w --strip-components 1
  /usr/bin/python3 -m venv arbeid/venv; arbeid/venv/bin/pip -q install cmake
  arbeid/venv/bin/cmake -S arbeid/w -B arbeid/w/b -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=OFF -DGGML_METAL_EMBED_LIBRARY=ON -DWHISPER_BUILD_TESTS=OFF >logg/bygg.txt 2>&1
  arbeid/venv/bin/cmake --build arbeid/w/b --target whisper-server -j 6 >>logg/bygg.txt 2>&1
  cp arbeid/w/b/bin/whisper-server motor/whisper-server
fi
echo "3/4 Modellene (7 GB)"
hent https://huggingface.co/NbAiLab/nb-whisper-large/resolve/main/ggml-model-q5_0.bin modeller/nb-whisper-large-q5_0.bin 1000000000
hent https://huggingface.co/unsloth/gemma-4-E4B-it-GGUF/resolve/main/mmproj-F16.gguf modeller/gemma-4-E4B-mmproj-F16.gguf 900000000
hent https://huggingface.co/unsloth/gemma-4-E4B-it-GGUF/resolve/main/gemma-4-E4B-it-Q4_K_M.gguf modeller/gemma-4-E4B-it-Q4_K_M.gguf 4500000000
echo "4/4 Starter hjelperen"
mkdir -p "$HOME/Library/LaunchAgents"
cat > "$PLIST" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>$MERKE</string>
<key>ProgramArguments</key><array><string>/usr/bin/python3</string><string>$ROT/hjelper.py</string></array>
<key>RunAtLoad</key><true/><key>KeepAlive</key><true/><key>ProcessType</key><string>Interactive</string>
<key>StandardOutPath</key><string>$ROT/logg/hjelper.txt</string><key>StandardErrorPath</key><string>$ROT/logg/hjelper.txt</string>
</dict></plist>
P
plutil -lint -s "$PLIST"
launchctl bootout "gui/$UID/$MERKE" 2>/dev/null || true; sleep 1
launchctl bootstrap "gui/$UID" "$PLIST"
"$TS" serve --bg --https=9943 http://127.0.0.1:9943 >logg/tailscale.txt 2>&1 || { cat logg/tailscale.txt; false; }
sleep 2
NAVN=$("$TS" status --json | /usr/bin/python3 -c 'import json,sys; print(json.load(sys.stdin)["Self"]["DNSName"].rstrip("."))')
EIER=$("$TS" status --json | /usr/bin/python3 -c 'import json,sys; s=json.load(sys.stdin); print(s["User"][str(s["Self"]["UserID"])]["LoginName"])')
echo "Prøver talen:"; say -o logg/p.aiff "Hei, dette er en prøve." ; afconvert -f WAVE -d LEI16@16000 -c 1 logg/p.aiff logg/p.wav
spor() { curl -sS -w '\n%{http_code}' -H "X-LokalKI: 1" -H "Tailscale-User-Login: $EIER" "$@"; }
SVAR=$(spor -m 180 --data-binary @logg/p.wav http://127.0.0.1:9943/tale); rm -f logg/p.aiff logg/p.wav
echo "$SVAR" | tee logg/proeve.txt
case "${SVAR##*$'\n'}" in
  200) ;;
  503) echo "  Mac-en kan ikke ta jobben akkurat nå (se over). Det går seg til av seg selv.";;
  *) echo "  Hjelperen svarte feil."; false;;
esac
spor -m 20 http://127.0.0.1:9943/helse > logg/helse.txt
[ "$(tail -1 logg/helse.txt)" = 200 ]
echo "https://$NAVN:9943" > logg/adresse.txt
rm -rf arbeid
echo; echo "FERDIG. Hjelperen kjører. Du kan lukke vinduet."; sleep 1
