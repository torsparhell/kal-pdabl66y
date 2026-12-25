#!/usr/bin/env bash
# Stoppet jobben på noe utenfor kjeden (23.12.2026)? Skriver hva=innlogging, hva=kvote, hva=nett eller hva= (feilen er vår). Bare vakta bruker det:
# slike stopp teller ikke som forsøk. Leser Claude Code sin egen resultatfil og viser aldri innholdet.
set -uo pipefail
F="${1:-${RUNNER_TEMP:?}/claude-execution-output.json}"; HVA=""
if [ -s "$F" ]; then
  # Det siste resultatet. «feil» er teksten når kjøringen endte med en feil, ellers tom.
  R=$(jq -c '[.. | objects | select(.type? == "result")] | last | select(.is_error == true) | {t: ((.result // "") | tostring), http: ((.api_error_status // "") | tostring), n: (.num_turns // 0), usd: (.total_cost_usd // 0)}' "$F" 2>/dev/null) || R=""
  if [ -n "$R" ]; then
    T=$(jq -r '"\(.http) \(.t)"' <<<"$R")
    if grep -qiE '^40[13] |API Error: ?40[13]|OAuth token|authenticat|invalid (api key|bearer)|please run /login' <<<"$T"; then HVA=innlogging
    elif grep -qiE '^429 |API Error: ?429|(usage|rate|session|weekly|[0-9]-hour) limit|hit your .{0,20}limit|limit reached' <<<"$T"; then HVA=kvote
    elif grep -qiE '^5[0-9][0-9] |API Error: ?5[0-9][0-9]|overloaded|Connection (error|reset|refused)|ECONN|ETIMEDOUT|EAI_AGAIN|fetch failed' <<<"$T"; then HVA=nett
    elif jq -e '.n <= 1 and .usd == 0' <<<"$R" >/dev/null; then HVA=kvote; fi   # slapp aldri til (som 6.12.2026)
  fi
fi
echo "hva=$HVA" | tee -a "${GITHUB_OUTPUT:-/dev/null}"
