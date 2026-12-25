#!/usr/bin/env bash
# Hjelper for byggejobben (.github/workflows/trening-claude.yml). Snakker med Edge-funksjonen trening-agent (Løft og 75 Hard).
# Bruk: trening.sh <handling> ['<json med flere felt>']
#   trening.sh ventende
#   trening.sh bilde '{"id":"<uuid>"}'   (flere bilder: legg til "nr":1, 2 …)
#   trening.sh svar '{"app":"loft","user_id":"<uuid>","tekst":"…","ids":["<uuid>"]}'
#   trening.sh behandlet '{"user_id":"<uuid>","ids":["<uuid>"]}'
#   trening.sh ctx '{"linje":"30.11.2026: …"}'
#   trening.sh data_hent '{"app":"loft","user_id":"<uuid>"}'   /  trening.sh data_lagre '{"app":"loft","user_id":"<uuid>","melding_id":"<id>","oppdatert":"<fra data_hent>","data":{…}}'
#   (data_lagre avvises med 409 hvis kontoen er endret siden data_hent – hent på nytt. Symptomer: aldri data_hent/data_lagre.)
#   trening.sh husk '{"user_id":"<uuid>","husk":{"legg_til":[{"tekst":"…","erstatter":[]}],"glem":[]}}'   (huskelista, se oppgave.md; med app)
#   trening.sh ikon '{"app":"e1"}'   (tegningen hun valgte til en ny app, se trening/ny-app/regler.md)
#   trening.sh steg '{"app":"e1","steg":"lages"}'   (bare fra workflowen, se steg.sh)   /  trening.sh navn_i_play '{"app":"e1","navn":"…"}'
#   trening.sh beskrivelse '{"app":"loft","tekst":"…"}'
set -euo pipefail
H="${1:?handling mangler}"; EKSTRA="${2:-{\}}"
: "${TRENING_AGENT_NOKKEL:?TRENING_AGENT_NOKKEL mangler}"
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
curl -sS -X POST "https://oqdjxiokzjepznvhbvkn.supabase.co/functions/v1/trening-agent" \
  -H "content-type: application/json" -H "x-vaner-nokkel: $TRENING_AGENT_NOKKEL" --data-binary "$BODY" | bare_startlista
echo
