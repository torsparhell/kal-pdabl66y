#!/bin/bash
# Engangsoppsett av byggetjeneste nr. 4 på MacBooken, med minnevakt (Tor 25.12.2026). Kjøres i Terminal.
# Fjerne alt igjen: launchctl unload ~/Library/LaunchAgents/no.sparhell.minnevakt.plist; cd ~/actions-runner-4 && ./svc.sh uninstall
set -euo pipefail
REPO=torsparhell/kal-pdabl66y
M="$HOME/actions-runner-4"
RAA="https://raw.githubusercontent.com/$REPO/main/.github/scripts"

if [ ! -f "$M/.runner" ]; then
  V=$("$HOME/actions-runner/bin/Runner.Listener" --version)
  echo "Nøkkel: github.com/$REPO/settings/actions/runners/new (teksten etter --token)"
  read -r -s -p "Lim inn nøkkelen og trykk Enter: " NOKKEL; echo
  mkdir -p "$M"; cd "$M"
  curl -fL "https://github.com/actions/runner/releases/download/v$V/actions-runner-osx-arm64-$V.tar.gz" | tar xz
  ./config.sh --unattended --url "https://github.com/$REPO" --token "$NOKKEL" --name torsmbp-4
  # Samme miljø som den første tjenesten
  for f in .env .path; do [ -f "$HOME/actions-runner/$f" ] && cp "$HOME/actions-runner/$f" "$M/$f"; done
  ./svc.sh install
fi

curl -fsSL "$RAA/mac-minnevakt.py" -o "$M/minnevakt.py"
P="$HOME/Library/LaunchAgents/no.sparhell.minnevakt.plist"
cat > "$P" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>no.sparhell.minnevakt</string>
  <key>ProgramArguments</key><array><string>/usr/bin/python3</string><string>$M/minnevakt.py</string></array>
  <key>StartInterval</key><integer>60</integer>
  <key>StandardOutPath</key><string>$M/minnevakt.log</string>
  <key>StandardErrorPath</key><string>$M/minnevakt.log</string>
</dict></plist>
PLIST
launchctl unload "$P" 2>/dev/null || true
launchctl load "$P"
echo "Ferdig. Vakta slår torsmbp-4 på og av etter ledig minne."
