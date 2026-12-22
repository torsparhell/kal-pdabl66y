#!/usr/bin/env bash
# Hjelper for byggejobben (.github/workflows/trening-claude.yml). Snakker med Edge-funksjonen trening-agent (Løft og 75 Hard).
# Bruk: trening.sh <handling> ['<json med flere felt>']
#   trening.sh ventende
#   trening.sh bilde '{"id":"<uuid>"}'
#   trening.sh svar '{"app":"loft","user_id":"<uuid>","tekst":"…","ids":["<uuid>"]}'
#   trening.sh behandlet '{"user_id":"<uuid>","ids":["<uuid>"]}'
#   trening.sh ctx '{"linje":"30.11.2026: …"}'
#   trening.sh data_hent '{"app":"loft","user_id":"<uuid>"}'   /  trening.sh data_lagre '{"app":"loft","user_id":"<uuid>","melding_id":"<id>","oppdatert":"<fra data_hent>","data":{…}}'
#   (data_lagre avvises med 409 hvis kontoen er endret siden data_hent – hent på nytt. Symptomer: aldri data_hent/data_lagre.)
#   trening.sh beskrivelse '{"app":"loft","tekst":"…"}'
set -euo pipefail
H="${1:?handling mangler}"; EKSTRA="${2:-{\}}"
: "${TRENING_AGENT_NOKKEL:?TRENING_AGENT_NOKKEL mangler}"
BODY=$(jq -c --arg h "$H" '. + {handling: $h}' <<<"$EKSTRA")
# Beskrivelsen av appen (det live-Claude sier at appen har) sendes først når oppdateringen er ute (22.12.2026): før ble den
# skrevet før bygget, så live-Claude kunne si at noe fantes selv om leveringen stoppet. Publiseringen sender fila.
if [ "$H" = "beskrivelse" ] && [ -n "${UT:-}" ] && [ -d "${UT:-}" ]; then
  printf '%s' "$BODY" > "$UT/beskrivelse.json"; echo '{"ok":true,"venter":"sendes når oppdateringen er ute"}'; exit 0
fi
curl -sS -X POST "https://oqdjxiokzjepznvhbvkn.supabase.co/functions/v1/trening-agent" \
  -H "content-type: application/json" -H "x-vaner-nokkel: $TRENING_AGENT_NOKKEL" --data-binary "$BODY"
echo
