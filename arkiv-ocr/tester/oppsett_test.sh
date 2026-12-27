#!/bin/bash
# Kjører oppsett-google.sh mot en falsk gcloud: første gang, en gang til, med slettet lås, og med ting som skal stoppe.
set -euo pipefail
her=$(cd "$(dirname "$0")" && pwd); T=$(mktemp -d /tmp/arkiv-direkte-oppsett.XXXXXX); trap 'rm -rf "$T"' EXIT
cat > "$T/gcloud" <<'FALSK'
#!/usr/bin/env python3
import json, os, sys
F = os.environ["TILSTAND"]; s = json.load(open(F)); a = sys.argv[1:]; k = " ".join(a); s["kall"].append(k)
def ut(x="", kode=0): json.dump(s, open(F, "w")); print(x, end="\n" if x else ""); sys.exit(kode)
def har(*o): return a[:len(o)] == list(o)
def flagg(n): return next((x.split("=", 1)[1] for x in a if x.startswith(n + "=")), "")
if har("config"): ut(s["hvem"])
if har("projects", "list"): ut("\n".join(s["prosjekter"]))
if har("organizations"): ut("organizations/42")
if har("projects", "create"): s["prosjekter"].append(a[2]); ut()
if har("projects", "describe"): ut("123456789")
if har("projects", "get-iam-policy"): ut(s.get("roller", ""))
if har("services", "enable"): ut()
if har("iam", "service-accounts", "describe"): ut(kode=0 if s.get("konto") else 1)
if har("iam", "service-accounts", "create"): s["konto"] = 1; ut()
if har("iam", "service-accounts", "keys"): ut(s.get("nokler", ""))
if har("iam", "service-accounts", "add-iam-policy-binding"):
    s["bind"] = s.get("bind", 0) + 1
    ut(kode=1 if s["bind"] == 1 else 0)      # nylaget konto er ikke synlig med en gang
x = "tilbyder" if "providers" in a else "pool"; h = a[3] if x == "tilbyder" else a[2]
if h == "describe": ut(s.get("laas", "") if "attributeCondition" in k else s.get(x, ""), 0 if s.get(x) else 1)
if h.startswith("create") and s.get(x): ut("finnes", 1)
if h.startswith("update") and s.get(x) != "ACTIVE": ut("finnes ikke", 1)
s[x] = "ACTIVE"
if flagg("--attribute-condition"): s["laas"] = flagg("--attribute-condition")
ut()
FALSK
chmod +x "$T/gcloud"; export TILSTAND="$T/s.json" PATH="$T:$PATH" VENT=0
ny() { echo "{\"hvem\":\"${1:-kasserer@test.invalid}\",\"prosjekter\":[${2:-}],\"kall\":[]${3:-}}" > "$TILSTAND"; }
gaa() { bash "$her/../oppsett-google.sh" > "$T/ut" 2>&1; }; vis() { echo "FEIL  oppsettet stoppet uventet"; cat "$T/ut"; exit 1; }
krev() { if ! eval "$2"; then echo "FEIL  oppsett: $1"; cat "$T/ut"; exit 1; fi; echo "ok    oppsett: $1"; }
ny; gaa || vis; krev "første gang" 'grep -Eq "^ARKIV projects/123456789/locations/global/workloadIdentityPools/arkiv-github/providers/github arkiv-leser@arkivleser-[0-9a-f]{8}\.iam\.gserviceaccount\.com$" "$T/ut"'
grep '^ARKIV' "$T/ut" > "$T/linje"
gaa || vis; krev "en gang til: samme svar, bare ett prosjekt" 'grep -qxF "$(cat "$T/linje")" "$T/ut" && [ "$(grep -o "projects create" "$TILSTAND" | wc -l)" = 1 ]'
krev "ingen prosjektroller, ingen nøkler, ingen betaling" '! grep -Eq "projects add-iam|keys create|billing" "$TILSTAND"'
krev "låst til repo, eier, main, workflow, plan/manuelt og egen maskin" 'for x in "repository_id == .1439429489." "repository_owner_id == .350173756." "ref == .refs/heads/main." "workflows/arkiv-ocr.yml@refs/heads/main" "schedule" "self-hosted"; do grep -q "$x" "$TILSTAND" || exit 1; done'
ny kasserer@test.invalid '"p-1"' ',"konto":1,"pool":"DELETED","tilbyder":"DELETED"'; gaa || vis; krev "slettet lås hentes tilbake" 'grep -q "^ARKIV" "$T/ut" && grep -q "undelete github" "$TILSTAND"'
for x in 'noen@gmail.com||' 'k@test.invalid|"a","b"|' 'k@test.invalid|"a"|,"nokler":"n"' 'k@test.invalid|"a"|,"roller":"roles/editor"'; do
  IFS='|' read -r h p r <<<"$x"; ny "$h" "$p" "$r"; if gaa; then echo "FEIL  oppsett: skulle stoppet ($x)"; exit 1; fi; krev "stopper: $x" 'grep -q STOPPET "$T/ut" && ! grep -q "^ARKIV" "$T/ut"'; done
