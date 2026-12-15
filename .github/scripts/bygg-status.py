#!/usr/bin/env python3
"""Status for siste bygg – ÉN gang, uten å vente (oppsettgjennomgangen 12.12.2026).

Brukes i send_later-påminnelsen etter en push (se BYGG.md punkt 4 og «Dørklokke»):

    python3 .github/scripts/bygg-status.py brev-ios brev-mac

For hver app: om bygget er ferdig, hvor det bygges («Byggemaskin: …», hentet fra GitHub – aldri gjettet),
feilene hvis det feilet, og hva du gjør nå. Skriptet venter aldri og går aldri i løkke. Er bygget ikke
ferdig, sier det hvor mange minutter den ene nye påminnelsen skal settes til.
Repoet er offentlig, så det trengs ingen nøkkel.
"""
import json, sys, urllib.request
from datetime import datetime, timezone

REPO = "torsparhell/kal-pdabl66y"


def api(sti):
    with urllib.request.urlopen(f"https://api.github.com/repos/{REPO}{sti}", timeout=15) as r:
        return json.load(r)


def tid(s):
    return datetime.strptime(s, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc)


def maskin(jobber):
    bygg = [j for j in jobber if j["name"] not in ("velg-maskin", "mac-vakt")]
    valg = [j for j in jobber if j["name"] == "velg-maskin"]
    for j in bygg:
        navn = j.get("runner_name") or ""
        etiketter = j.get("labels") or []
        if navn.startswith("torspc") or "Windows" in etiketter and "self-hosted" in etiketter:
            return f"Windows-PC-en ({navn})" if navn else "Windows-PC-en (står i kø der, ikke startet)"
        if navn.startswith("torsmbp") or "self-hosted" in etiketter and navn:
            return f"MacBooken ({navn})"
        if navn:
            return f"GitHub ({', '.join(etiketter) or navn})"
        if "self-hosted" in etiketter:
            return "MacBooken (står i kø der, ikke startet)"
        if etiketter:
            return f"GitHub ({', '.join(etiketter)}, ikke startet)"
    if valg and valg[0]["status"] != "completed":
        return "ikke valgt ennå (maskinvalget venter på MacBooken) – si til Tor at du ikke vet ennå"
    return "ikke valgt ennå – si til Tor at du ikke vet ennå"


def en(app):
    wf = app if app.endswith(".yml") else app + ".yml"
    try:
        r = api(f"/actions/workflows/{wf}/runs?per_page=1")["workflow_runs"][0]
    except Exception as e:
        print(f"{app}: fant ikke bygget ({type(e).__name__}: {e})")
        return
    try:
        jobber = api(f"/actions/runs/{r['id']}/jobs")["jobs"]
    except Exception:
        jobber = []
    gatt = round((datetime.now(timezone.utc) - tid(r["run_started_at"])).total_seconds() / 60)
    melding = (r.get("head_commit") or {}).get("message", "").splitlines()[0][:90]
    print(f"── {app}  (run {r['id']}, {r['head_sha'][:7]}: {melding})")
    print(f"Byggemaskin: {maskin(jobber)}")
    if r["status"] != "completed":
        try:
            s = api(f"/actions/workflows/{wf}/runs?status=success&per_page=1")["workflow_runs"][0]
            malt = round((tid(s["updated_at"]) - tid(s["run_started_at"])).total_seconds() / 60)
        except Exception:
            malt = 8
        igjen = max(8, malt - gatt + 1)  # minst 8 min (Tor 15.12.2026: for mange sjekker)
        print(f"IKKE FERDIG (gått {gatt} min, pleier å ta {malt} min).")
        print(f"→ Sett ÉN ny send_later om {igjen} min med samme kommando (andre gang: om 15 min; tredje gang: si én kort linje til Tor og stopp). Ikke vent, ikke kjør dette igjen nå.")
        return
    if r["conclusion"] == "success":
        print(f"FERDIG OG GRØNT etter {round((tid(r['updated_at']) - tid(r['run_started_at'])).total_seconds() / 60)} min.")
        print(f"→ Slå av dørklokkene for commiter som er med i {r['head_sha'][:7]} (BYGG.md «Dørklokke»), og si kort til Tor: versjon i TestFlight + linja «Byggemaskin: …» over. Ingen flere påminnelser.")
        return
    if r["conclusion"] == "cancelled":
        print("AVBRUTT – et nyere push av samme app tok over (ikke en feil).")
        print("→ Chatten som pushet sist er nå sjekker. Gjør ingenting og si ingenting – din dørklokke ringer hvis det feiler i dine filer.")
        return
    print(f"FEILET ({r['conclusion']}).")
    for j in jobber:
        if j.get("conclusion") != "failure":
            continue
        steg = [s["name"] for s in j.get("steps", []) if s.get("conclusion") == "failure"]
        print(f"  Jobb {j['name']} – steg: {', '.join(steg) or 'ukjent'}")
        try:
            for a in api(f"/check-runs/{j['id']}/annotations")[:12]:
                print(f"    {a.get('path')}:{a.get('start_line')}  {a.get('message', '')[:220]}")
        except Exception as e:
            print(f"    (fikk ikke hentet feilutdraget: {e})")
    print(f"→ Feil i filer DU har endret: rett, push, ÉN ny send_later. Feil i andres filer: ring dørklokka til chatten som eier fila (BYGG.md «Dørklokke», bygget er {r['head_sha'][:7]}).")
    print("  Tredje mislykkede forsøk på samme feil: stopp og si fra til Tor.")


if __name__ == "__main__":
    apper = [a for a in sys.argv[1:] if not a.startswith("--")]
    if not apper:
        print(__doc__)
        sys.exit(2)
    for a in apper:
        en(a)
        print()
