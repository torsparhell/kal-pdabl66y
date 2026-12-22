#!/usr/bin/env bash
# Hjelper for byggejobben (.github/workflows/vaner-claude.yml). Snakker med Edge-funksjonen vaner-agent.
# Bruk: vaner.sh <handling> ['<json med flere felt>']
#   vaner.sh ventende
#   vaner.sh bilde '{"id":"<uuid>"}'   (flere bilder: legg til "nr":1, 2 …)
#   vaner.sh svar '{"user_id":"<uuid>","tekst":"…","ids":["<uuid>"]}'
#   vaner.sh behandlet '{"user_id":"<uuid>","ids":["<uuid>"]}'
#   vaner.sh ctx '{"linje":"30.11.2026: …"}'
#   vaner.sh godkjenning '{"kort":"…","tittel":"…","hva":"…"}'
#   vaner.sh data_hent '{"user_id":"<uuid>"}'   /  vaner.sh data_lagre '{"user_id":"<uuid>","melding_id":"<id>","oppdatert":"<fra data_hent>","data":{…}}'
#   (data_lagre avvises med 409 hvis kontoen er endret siden data_hent – hent på nytt.)
#   vaner.sh husk '{"user_id":"<uuid>","husk":{"legg_til":[{"tekst":"…","erstatter":[]}],"glem":[]}}'   (huskelista, se oppgave.md)
#   vaner.sh beskrivelse '{"tekst":"…"}'
set -euo pipefail
H="${1:?handling mangler}"; EKSTRA="${2:-{\}}"
: "${VANER_AGENT_NOKKEL:?VANER_AGENT_NOKKEL mangler}"
BODY=$(jq -c --arg h "$H" '. + {handling: $h}' <<<"$EKSTRA")
# Beskrivelsen av appen (det live-Claude sier at appen har) sendes først når oppdateringen er ute (22.12.2026): før ble den
# skrevet før bygget, så live-Claude kunne si at noe fantes selv om leveringen stoppet. Publiseringen sender fila.
if [ "$H" = "beskrivelse" ] && [ -n "${UT:-}" ] && [ -d "${UT:-}" ]; then
  # Agenten avviser under 50 og over 6000 tegn. Si fra nå – når fila sendes, er det ingen som kan forkorte den.
  L=$(jq -r '.tekst // "" | length' <<<"$BODY")
  if [ "$L" -lt 50 ] || [ "$L" -gt 6000 ]; then echo "{\"feil\":\"Beskrivelsen må være 50–6000 tegn (er $L). Forkort og send på nytt.\"}"; exit 1; fi
  printf '%s' "$BODY" > "$UT/beskrivelse.json"; echo '{"ok":true,"venter":"sendes når oppdateringen er ute"}'; exit 0
fi
# Bare ønskene som ventet da kjøringen startet. Det hun skriver mens det bygges, får sin egen kjøring (22.12.2026).
bare_startlista() {
  local f="${RUNNER_TEMP:-/finnes-ikke}/ventende-ider.json"
  if [ "$H" = "ventende" ] && [ -s "$f" ]; then
    jq -c --slurpfile ider "$f" 'if .meldinger then .meldinger |= map(select(.id as $i | $ider[0] | index($i))) else . end'
  else cat; fi
}
curl -sS -X POST "https://oqdjxiokzjepznvhbvkn.supabase.co/functions/v1/vaner-agent" \
  -H "content-type: application/json" -H "x-vaner-nokkel: $VANER_AGENT_NOKKEL" --data-binary "$BODY" | bare_startlista
echo
