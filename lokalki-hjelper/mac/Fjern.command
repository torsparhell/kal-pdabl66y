#!/bin/bash
# Stopper hjelperen og tar bort automatisk start og Tailscale-døra. Mappen kan slettes etterpå.
launchctl bootout "gui/$UID/no.sparhell.lokalki-hjelper" 2>/dev/null
rm -f "$HOME/Library/LaunchAgents/no.sparhell.lokalki-hjelper.plist"
/Applications/Tailscale.app/Contents/MacOS/Tailscale serve --https=9943 off
echo "Hjelperen er stoppet. Dra mappen til papirkurven for å få tilbake plassen."
