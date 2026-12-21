#!/usr/bin/env python3
"""Prøvebygg før push til main (Tor 18.12.2026). Kjør i repoet etter at endringen er committet:

    python3 .github/scripts/prove.py

1. Pusher HEAD til grenen prove/<commit> (workflowen provebygg.yml kompilerer iPhone- og Mac-appene endringen
   berører, uten signering og TestFlight, og sletter grenen etterpå).
2. Venter på svaret – dette ER lov her: prøvebygget tar 1–3 minutter og er hele poenget (raske feil). Høyst 12 min.
3. Skriver ut hver app: ✓ kompilerer, eller ✗ med kompilatorfeilene (fil:linje). Avslutter med 0 (grønt / ingen
   Apple-apper berørt), 1 (feil – rett og kjør igjen) eller 2 (ikke ferdig innen tiden – push til main som før).
Grønt: push til main som vanlig (git push origin HEAD:main). Repoet er offentlig, så lesing trenger ingen nøkkel.
"""
import json, subprocess, sys, time, urllib.request

REPO = "torsparhell/kal-pdabl66y"
MAKS = 12 * 60


def api(sti):
    with urllib.request.urlopen(f"https://api.github.com/repos/{REPO}{sti}", timeout=20) as r:
        return json.load(r)


def main():
    sha = subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip()
    gren = "prove/" + sha[:10]
    p = subprocess.run(["git", "-c", "push.negotiate=true", "push", "-q", "-f", "origin", f"HEAD:refs/heads/{gren}"],
                       capture_output=True, text=True)
    if p.returncode != 0:
        print("Fikk ikke pushet prøvegrenen:", (p.stderr or p.stdout).strip()[-400:])
        print("→ Prøv én gang til om 2 minutter; går det ikke, push til main som før.")
        sys.exit(2)
    print(f"Prøvebygg startet: {gren} ({sha[:7]}). Venter på svaret …", flush=True)
    start = time.time()
    run = None
    while time.time() - start < MAKS:
        time.sleep(20)
        try:
            runs = api(f"/actions/workflows/provebygg.yml/runs?head_sha={sha}&per_page=5")["workflow_runs"]
        except Exception as e:
            print("(GitHub svarte ikke:", e, ")", flush=True)
            continue
        if not runs:
            continue
        run = runs[0]
        if run["status"] == "completed":
            break
    if not run or run["status"] != "completed":
        print(f"IKKE FERDIG etter {MAKS // 60} min (Macen kan være opptatt). → Push til main som før; det vanlige bygget kompilerer også.")
        sys.exit(2)
    jobber = api(f"/actions/runs/{run['id']}/jobs?per_page=50")["jobs"]
    # Berører endringen ingen Apple-app, hopper GitHub over kompileringen og viser jobben med malnavnet
    # («kompiler ${{ matrix.app.app }}», conclusion skipped). Det er ikke en feil (22.12.2026: prove.py meldte rødt og «ikke push»).
    komp = [j for j in jobber if j["name"].startswith("kompiler") and j.get("conclusion") != "skipped"]
    minutter = round((time.time() - start) / 60, 1)
    if not komp:
        plan = next((j for j in jobber if j["name"] == "plan"), None)
        # Avbrutt eller feilet før plan-jobben fantes er ikke grønt (gjennomgang 21.12.2026)
        if not plan or run.get("conclusion") in ("cancelled", "failure", "timed_out", "startup_failure"):
            print(f"Prøvebygget ble {run.get('conclusion') or 'ikke ferdig'} før det kom til kompileringen – se run", run["id"],
                  "→ kjør prove.py igjen, eller push til main som før.")
            sys.exit(2)
        if plan.get("conclusion") != "success":
            print("Planleggingen av prøvebygget feilet – se run", run["id"], "→ push til main som før.")
            sys.exit(2)
        print("✓ Grønt: ingen iPhone- eller Mac-app berøres av endringen, så det var ingenting å kompilere. → Push til main.")
        sys.exit(0)
    feil = False
    for j in komp:
        navn = j["name"].replace("kompiler ", "")
        maskin = j.get("runner_name") or "?"
        if j.get("conclusion") == "success":
            print(f"✓ {navn} kompilerer ({maskin})")
            continue
        feil = True
        steg = [s["name"] for s in j.get("steps", []) if s.get("conclusion") == "failure"]
        print(f"✗ {navn} – {', '.join(steg) or j.get('conclusion')} ({maskin})")
        try:
            for a in api(f"/check-runs/{j['id']}/annotations")[:25]:
                if "Node.js" in (a.get("message") or "") or a.get("annotation_level") != "failure":
                    continue
                print(f"    {a.get('path')}:{a.get('start_line')}  {a.get('message', '')[:300]}")
        except Exception as e:
            print("    (fikk ikke hentet feilene:", e, ")")
    print(f"Prøvebygget tok {minutter} min.")
    if feil:
        print("→ Rett feilene, commit, og kjør prove.py igjen. Ikke push til main før det er grønt.")
        sys.exit(1)
    print("→ Grønt: push til main (git pull --rebase origin main && git push origin HEAD:main).")
    sys.exit(0)


if __name__ == "__main__":
    main()
