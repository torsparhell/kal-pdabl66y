#!/usr/bin/env bash
# E-postkopi på Linux med systemd (Raspberry Pi OS, Debian 12+, Ubuntu 24.04+; x64 og arm64). Tor 22.12.2026.
#   sudo bash installer.sh          installer eller oppdater
#   sudo bash installer.sh sok      det samme, og slå på søketjenesten
#   sudo bash installer.sh fjern    avinstaller (kopien blir liggende)
# Dette er bare det tynne laget for Linux. Programmet er det samme som på Windows. Les epostkopi/README.md.
set -euo pipefail
PAKKE_URL="${EPOSTKOPI_PAKKE:-https://github.com/torsparhell/kal-pdabl66y/releases/download/epostkopi/epostkopi-1.6.0.zip}"
PAKKE_SHA="${EPOSTKOPI_SHA:-57d1337935f57eb9a8f96ce464366fa82c14be002e46a0caddde636dec1b5933}"
ROT="${EPOSTKOPI_MAPPE:-/var/lib/epostkopi}"      # oppsett.json, data, nokler, logg – samme mapper som på Windows
APP=/opt/epostkopi
BRUKER=epostkopi
[ "$(id -u)" = 0 ] || { echo "Kjør med sudo."; exit 1; }
[[ "$ROT" =~ ^/[A-Za-z0-9/_.-]+$ ]] || { echo "Mappa kan bare ha bokstaver, tall og - _ . i navnet."; exit 1; }

if [ "${1:-}" = fjern ]; then
  if [ -e /etc/systemd/system/epostkopi-sok.service ]; then epostkopi koble-fra >/dev/null 2>&1 || true; fi
  systemctl disable --now epostkopi.timer epostkopi-sok.service 2>/dev/null || true
  systemctl stop epostkopi.service 2>/dev/null || true
  rm -rf /etc/systemd/system/epostkopi.service /etc/systemd/system/epostkopi.timer /etc/systemd/system/epostkopi-sok.service "$APP" /usr/local/bin/epostkopi
  rm -rf "${ROT:?}/nokler" "$ROT/logg" "$ROT/oppsett.json"
  systemctl daemon-reload
  echo "Fjernet. Kopien ligger fortsatt i $ROT/data."
  exit 0
fi

python3 -c 'import sys, sqlite3; assert sys.version_info >= (3, 11); sqlite3.connect(":memory:").execute("create virtual table x using fts5(a)")' \
  || { echo "Trenger Python 3.11 eller nyere med SQLite FTS5."; exit 1; }
# PDF-er som er kryptert uten passord. Går det ikke, leses alt annet som før
python3 -c 'import cryptography' 2>/dev/null || apt-get install -y -q python3-cryptography >/dev/null 2>&1 || echo "Merk: uten python3-cryptography kan ikke krypterte PDF-er søkes i."
id "$BRUKER" >/dev/null 2>&1 || useradd --system --home-dir "$ROT" --shell /usr/sbin/nologin "$BRUKER"
systemctl stop epostkopi.service epostkopi-sok.service 2>/dev/null || true

T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
if [ -f "$PAKKE_URL" ]; then cp "$PAKKE_URL" "$T/p.zip"; else curl -fsSL "$PAKKE_URL" -o "$T/p.zip"; fi
echo "$PAKKE_SHA  $T/p.zip" | sha256sum -c - >/dev/null || { echo "Pakken er ikke den som er kontrollert. Stoppet."; exit 1; }
rm -rf "$APP"; mkdir -p "$APP"
python3 -I -m zipfile -e "$T/p.zip" "$APP"
chmod -R u=rwX,go=rX "$APP"
install -d -m 700 "$ROT"
[ -n "${EPOSTKOPI_OPPSETT:-}" ] && [ ! -f "$ROT/oppsett.json" ] && cp "$EPOSTKOPI_OPPSETT" "$ROT/oppsett.json"   # egen oppsettfil
chown -R "$BRUKER:$BRUKER" "$ROT"
chmod -R go= "$ROT"

cat > /usr/local/bin/epostkopi <<S
#!/bin/sh
# Kjører programmet som brukeren $BRUKER:  sudo epostkopi status
# Bare root kan dele i Tailscale. De to kommandoene skriver ingen filer
case "\${1:-}" in koble-brev|koble-fra) cd / && exec env PYTHONPATH=$APP PYTHONDONTWRITEBYTECODE=1 python3 -m epostkopi --oppsett "$ROT/oppsett.json" "\$@";; esac
cd "$ROT" && exec runuser -u $BRUKER -- env PYTHONPATH=$APP PYTHONDONTWRITEBYTECODE=1 python3 -m epostkopi --oppsett "$ROT/oppsett.json" "\$@"
S
chmod 755 /usr/local/bin/epostkopi

FELLES="User=$BRUKER
Environment=PYTHONPATH=$APP PYTHONDONTWRITEBYTECODE=1
WorkingDirectory=$ROT
UMask=0077
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes
PrivateDevices=yes
ReadWritePaths=$ROT
RestrictAddressFamilies=AF_INET AF_INET6 AF_UNIX
MemoryMax=1500M"
cat > /etc/systemd/system/epostkopi.service <<S
[Unit]
Description=Henter ny e-post til den lokale kopien (bare lesing)
Wants=network-online.target
After=network-online.target
[Service]
Type=oneshot
ExecStart=/usr/bin/env python3 -m epostkopi --oppsett $ROT/oppsett.json hent
Nice=15
IOSchedulingClass=idle
$FELLES
S
cat > /etc/systemd/system/epostkopi.timer <<S
[Unit]
Description=E-postkopien, hver morgen
[Timer]
OnCalendar=*-*-* 05:20
Persistent=true
[Install]
WantedBy=timers.target
S
cat > /etc/systemd/system/epostkopi-sok.service <<S
[Unit]
Description=Søketjenesten til e-postkopien (lytter bare på maskinen selv)
After=network.target
[Service]
ExecStart=/usr/bin/env python3 -m epostkopi --oppsett $ROT/oppsett.json tjeneste
Restart=on-failure
RestartSec=10
$FELLES
[Install]
WantedBy=multi-user.target
S
systemctl daemon-reload
KONTOER=$(epostkopi lag-oppsett)
systemctl enable -q --now epostkopi.timer
if [ "${1:-}" = sok ]; then
  epostkopi slaa-paa-indeks
  epostkopi tjeneste-nokkel >/dev/null
  systemctl enable -q epostkopi-sok.service
  systemctl restart epostkopi-sok.service
  echo "Søket er slått på. Vis koden til Brev (over Tailscale) når den første hentingen er i gang:  sudo epostkopi koble-brev"
fi
echo "Installert. Logg inn på hver konto, og start så den første hentingen:"
for k in $KONTOER; do epostkopi er-logget-inn "$k" || echo "  sudo epostkopi --port 8766 logg-inn $k"; done
echo "  sudo systemctl start --no-block epostkopi.service"
echo "Google-innloggingen trenger en nettleser: koble til med  ssh -L 8766:127.0.0.1:8766 <maskinen>  og åpne adressen som vises, på din egen maskin."
