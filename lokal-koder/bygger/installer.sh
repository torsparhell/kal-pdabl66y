#!/bin/bash
# Legger den faste byggetjenesten på MacBooken (Tor 30.12.2026: «bygg så PC-en og MacBooken kan bygge»). Kjøres av lokal-koder-bygger.yml.
# Ta den bort: launchctl bootout gui/$(id -u)/no.sparhell.lokalki.bygger; rm ~/Library/LaunchAgents/no.sparhell.lokalki.bygger.plist; rm -rf ~/Library/Application\ Support/LokalKI-bygger
set -euo pipefail
cd "$(dirname "$0")/.."; R="$HOME/Library/Application Support/LokalKI-bygger"; N=no.sparhell.lokalki.bygger; P="$HOME/Library/LaunchAgents/$N.plist"; mkdir -p "$R/bin" "$HOME/Library/LaunchAgents"
cp -f "$(node -p process.execPath)" "$R/bin/node.ny" && mv -f "$R/bin/node.ny" "$R/bin/node"
[ "$("$R/oc/node_modules/.bin/opencode" --version 2>/dev/null)" = "1.19.6" ] || npm i --prefix "$R/oc" opencode-ai@1.19.6 --no-fund --no-audit >/dev/null
rm -rf "$R/kode.ny"; mkdir "$R/kode.ny"; cp -R . "$R/kode.ny/"; rm -rf "$R/kode"; mv "$R/kode.ny" "$R/kode"
cat > "$R/start.sh" <<'S'
#!/bin/bash
R="$HOME/Library/Application Support/LokalKI-bygger"; B=""; X=""
for a in /Applications/Xcode*.app; do case "$a" in *[Bb]eta*|*Candidate*) continue;; esac; v=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$a/Contents/Info.plist" 2>/dev/null) || continue; if [ -z "$B" ] || [ "$(printf '%s\n%s\n' "$v" "$B" | sort -V | tail -1)" = "$v" ]; then X="$a"; B="$v"; fi; done
export DEVELOPER_DIR="$X/Contents/Developer" OPENCODE="$R/oc/node_modules/.bin/opencode" PATH="$R/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin" LANG=en_US.UTF-8
[ "$(stat -f %z "$R/logg.txt" 2>/dev/null || echo 0)" -lt 2000000 ] || mv "$R/logg.txt" "$R/logg-forrige.txt"
exec "$R/bin/node" "$R/kode/bygger/bygger.mjs" >> "$R/logg.txt" 2>&1
S
chmod +x "$R/start.sh"
PATH="$R/bin:/usr/bin:/bin" "$R/bin/node" "$R/kode/bygger/bygger.mjs" --prov-sperre
cat > "$P" <<X
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>Label</key><string>$N</string><key>ProgramArguments</key><array><string>/bin/bash</string><string>$R/start.sh</string></array><key>RunAtLoad</key><true/><key>KeepAlive</key><true/><key>ThrottleInterval</key><integer>30</integer><key>ProcessType</key><string>Interactive</string></dict></plist>
X
launchctl bootout "gui/$(id -u)/$N" 2>/dev/null || true; sleep 2; launchctl bootstrap "gui/$(id -u)" "$P"; sleep 25
launchctl print "gui/$(id -u)/$N" | grep -E "^\s+(state|pid|last exit code)"; tail -4 "$R/logg.txt" | sed -E 's#https://[^ ]+#(adresse)#g'
