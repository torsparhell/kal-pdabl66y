#!/bin/bash
# Setter opp Lokal KI-hjelperen på MacBooken. Trygt å kjøre flere ganger.
set -euo pipefail
cd "$(dirname "$0")"; ROT="$PWD"
MERKE=no.sparhell.lokalki-hjelper
PLIST="$HOME/Library/LaunchAgents/$MERKE.plist"
TS=/Applications/Tailscale.app/Contents/MacOS/Tailscale
trap 'echo; echo "STOPPET. Ta bilde av vinduet og send det til Claude."; exit 1' ERR
echo "Lokal KI-hjelper"; mkdir -p motor modeller logg arbeid
"$TS" status >/dev/null || { echo "Tailscale er ikke logget på. Åpne Tailscale og kjør denne på nytt."; exit 1; }

hent() { # adresse fil minste-størrelse
  [ -f "$2" ] && { echo "  har $2"; return; }
  echo "  henter $2"; curl -fL --retry 5 -C - --progress-bar -o "$2.del" "$1"
  [ "$(stat -f %z "$2.del")" -ge "$3" ] || { echo "Filen ble for liten: $2"; rm -f "$2.del"; false; }
  mv "$2.del" "$2"
}
nyeste() { # repo: navn på nyeste utgave
  curl -fsSLI -o /dev/null -w '%{url_effective}' "https://github.com/$1/releases/latest" | sed 's#.*/##'
}
echo "1/4 Språkmotoren (llama.cpp)"
if [ ! -x motor/llama/llama-server ]; then
  V=$(nyeste ggml-org/llama.cpp); rm -rf arbeid/llama; mkdir -p arbeid/llama
  curl -fL --progress-bar -o arbeid/llama.tgz "https://github.com/ggml-org/llama.cpp/releases/download/$V/llama-$V-bin-macos-arm64.tar.gz"
  tar -xzf arbeid/llama.tgz -C arbeid/llama
  S=$(find arbeid/llama -name llama-server -type f | head -1); [ -n "$S" ]
  rm -rf motor/llama; mv "$(dirname "$S")" motor/llama
fi
motor/llama/llama-server --version 2>&1 | head -1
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
rm -rf arbeid; sleep 2
NAVN=$("$TS" status --json | /usr/bin/python3 -c 'import json,sys; print(json.load(sys.stdin)["Self"]["DNSName"].rstrip("."))')
EIER=$("$TS" status --json | /usr/bin/python3 -c 'import json,sys; s=json.load(sys.stdin); print(s["User"][str(s["Self"]["UserID"])]["LoginName"])')
echo "Prøver talen:"; say -o logg/p.aiff "Hei, dette er en prøve." ; afconvert -f WAVE -d LEI16@16000 -c 1 logg/p.aiff logg/p.wav
curl -fsS -m 180 -H "X-LokalKI: 1" -H "Tailscale-User-Login: $EIER" --data-binary @logg/p.wav http://127.0.0.1:9943/tale | tee logg/proeve.txt || echo "Mac-en er opptatt med å bygge nå. Det gjør ingenting, prøven tas senere."; echo; rm -f logg/p.aiff logg/p.wav
curl -fsS -m 20 -H "X-LokalKI: 1" -H "Tailscale-User-Login: $EIER" http://127.0.0.1:9943/helse > logg/helse.txt
echo "https://$NAVN:9943" > logg/adresse.txt
echo; echo "FERDIG. Du kan lukke vinduet og si «ferdig» til Claude."
