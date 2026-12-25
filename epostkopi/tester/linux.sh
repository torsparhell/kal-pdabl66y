#!/usr/bin/env bash
# Prøver linux/installer.sh med systemd, og at en datamappe fra en annen maskin virker. sudo bash linux.sh <mappe med data/ og oppsett.json>
set -euo pipefail
HER=$(cd "$(dirname "$0")/.." && pwd); FLYTT=$1; ROT=/var/lib/epostkopi
krev() { if eval "$1"; then echo "  bestått: $2"; else echo "FEILET: $2"; exit 1; fi; }
T=$(mktemp -d)
python3 "$HER/bygg_pakke.py" "$T/p.zip"
export EPOSTKOPI_PAKKE=$T/p.zip EPOSTKOPI_SHA=$(sha256sum "$T/p.zip" | cut -d' ' -f1) EPOSTKOPI_OPPSETT=$FLYTT/oppsett.json
(cd "$HER" && PYTHONPATH=. exec python3 -u -m tester.proveserver 10143 10144) > "$T/server.txt" 2>&1 &
sleep 2

echo "== $(uname -m): datamappa kommer fra den gamle maskinen"
install -d -m 700 $ROT; cp -r "$FLYTT/data" $ROT/data
FOR=$(find $ROT/data -name '*.eml' | wc -l)
bash "$HER/linux/installer.sh" sok
krev '! epostkopi er-logget-inn gmail' "innloggingen følger ikke med, den gjøres på nytt"
install -m 644 "$FLYTT/logg-inn.py" /tmp/logg-inn.py
(cd / && runuser -u epostkopi -- env PYTHONPATH=/opt/epostkopi python3 /tmp/logg-inn.py $ROT)
systemctl start epostkopi.service || { journalctl -u epostkopi.service --no-pager; exit 1; }
cat $ROT/logg/logg.txt
krev '[ "$FOR" = 27 ] && [ "$(find $ROT/data -name "*.eml" | wc -l)" = 27 ]' "alt var med, ingenting er dobbelt"
krev 'grep -q "gmail: ok.*nye 0," $ROT/logg/logg.txt && grep -q "sparhell: ok.*nye 0," $ROT/logg/logg.txt' "ingenting måtte hentes på nytt"
krev '[ "$(stat -c "%a %U" $ROT)" = "700 epostkopi" ]' "bare tjenesten har tilgang til mappa"
krev 'systemctl is-active -q epostkopi.timer epostkopi-sok.service' "den daglige jobben og søket går"
krev '[ "$(ss -Hltn "sport = :8765" | tr -s " " | cut -d" " -f4)" = 127.0.0.1:8765 ]' "søket lytter bare på maskinen selv"
SVAR=$(curl -s -H "Authorization: Bearer $(epostkopi tjeneste-nokkel)" "http://127.0.0.1:8765/sok?q=vinn")
krev '[[ "$SVAR" == *prove-99@example.com* ]]' "søket svarer med indeksen fra den gamle maskinen"
systemctl show epostkopi-sok.service -p MemoryCurrent
systemctl show epostkopi.service -p MemoryPeak || true
bash "$HER/linux/installer.sh" sok >/dev/null
krev 'epostkopi er-logget-inn gmail' "kan kjøres om igjen uten ny innlogging"
bash "$HER/linux/installer.sh" fjern
krev '[ ! -e /opt/epostkopi ] && [ ! -e $ROT/nokler ] && [ "$(find $ROT/data -name "*.eml" | wc -l)" = 27 ]' "avinstallert, kopien ligger igjen"
echo "== Pakken som er lagt ut, med kontrollsummen i skriptet"
env -u EPOSTKOPI_PAKKE -u EPOSTKOPI_SHA -u EPOSTKOPI_OPPSETT bash "$HER/linux/installer.sh" >/dev/null
MAL=$(python3 -I -c 'import json; print(*[k["navn"] for k in json.load(open("/opt/epostkopi/epostkopi/mal.json"))["kontoer"]])')
krev '[ -n "$MAL" ] && [ "$(epostkopi lag-oppsett | xargs)" = "$MAL" ] && ! systemctl is-active -q epostkopi-sok.service' "installert med vanlig oppsett, søket er av"
bash "$HER/linux/installer.sh" fjern >/dev/null
kill %1 2>/dev/null || true
