#!/usr/bin/env python3
"""Vakt mot bygg som blir stående i kø på MacBooken for alltid (gjennomgang 12.12.2026).

velg-maskin.py velger Macen bare når en Mac-runner er på og ledig. Men sovner Macen rett etter valget
(lokket lukkes), kan GitHub ennå vise den som «online» en stund, og byggejobben står da i kø til Macen
våkner – eller i opptil et døgn. Denne jobben kjører bare når Macen er valgt, og følger med:

- Starter bygget på Macen, følger vakta med til det er ferdig (Tor 13.12.2026: lokket ble lukket midt i et bygg,
  og bygget sto stille i «Bygg arkiv»). Er Macen borte i MAC_BORTE min mens bygget går, eller har bygget gått
  i MAKS_BYGG min (vanlig er 4–15), startes workflowen på nytt på GitHub på samme måte som under.
- Står det fortsatt i kø etter KO_UTEN_MAC min og ingen Mac-runner er på, eller etter MAKS_KO min uansett:
  vakta starter workflowen på nytt (workflow_dispatch). `concurrency` avbryter da dette bygget, og
  velg-maskin.py ser at det nye er startet av vakta og velger GitHub.

Miljø: GH_TOKEN (github.token, actions: write), RUNNER_TOKEN (runnerstatus), REPO, RUN_ID, WORKFLOW, REF.
Skriptet feiler aldri: går noe galt, skrives en advarsel.
"""
import calendar, json, os, sys, time, urllib.request

KO_UTEN_MAC = 3   # min
MAKS_KO = 12      # min
MAC_BORTE = 4     # min uten Mac-runner på mens bygget går
MAKS_BYGG = 30    # min – unaturlig lenge for et bygg på Macen
SJEKK = 30        # sek
API = "https:" + "//api.github.com/repos/" + os.environ.get("REPO", "")


def kall(sti, token, metode="GET", data=None):
    h = {"Accept": "application/vnd.github+json", "User-Agent": "mac-vakt", "Authorization": "Bearer " + token}
    body = json.dumps(data).encode() if data is not None else None
    with urllib.request.urlopen(urllib.request.Request(API + sti, data=body, method=metode, headers=h), timeout=20) as r:
        svar = r.read()
        return json.loads(svar) if svar else None


def mac_paa():
    tok = os.environ.get("RUNNER_TOKEN", "")
    if not tok:
        return True  # vet ikke – da venter vi til MAKS_KO
    try:
        return any(r["name"].startswith("torsmbp") and r["status"] == "online"
                   for r in kall("/actions/runners?per_page=100", tok)["runners"])
    except Exception:
        return True


def main():
    gh, run_id = os.environ["GH_TOKEN"], os.environ["RUN_ID"]
    start = time.time()
    borte_siden = None
    while time.time() - start < (MAKS_KO + MAKS_BYGG + 5) * 60:
        jobber = [j for j in kall(f"/actions/runs/{run_id}/jobs", gh)["jobs"]
                  if j.get("name") not in ("velg-maskin", "mac-vakt")]
        ko = [j for j in jobber if j["status"] in ("queued", "waiting", "pending")]
        if jobber and all(j["status"] == "completed" for j in jobber):
            print("Bygget er ferdig – vakta gir seg.")
            return
        if jobber and not ko:
            # Bygget går på Macen: følg med til det er ferdig (Tor 13.12.2026)
            gaar = [j for j in jobber if j["status"] == "in_progress"]
            startet = min((j.get("started_at") or "" for j in gaar), default="")
            min_bygg = 0.0
            if startet:
                t0 = calendar.timegm(time.strptime(startet, "%Y-%m-%dT%H:%M:%SZ"))
                min_bygg = (time.time() - t0) / 60
            paa = mac_paa()
            borte_siden = None if paa else (borte_siden or time.time())
            borte = (time.time() - borte_siden) / 60 if borte_siden else 0
            print(f"Bygget har gått {min_bygg:.1f} min på Macen (Mac-runner på: {'ja' if paa else f'nei, i {borte:.1f} min'}).")
            if borte >= MAC_BORTE or min_bygg >= MAKS_BYGG:
                kall(f"/actions/workflows/{os.environ['WORKFLOW']}/dispatches", gh, "POST",
                     {"ref": os.environ.get("REF") or "main"})
                grunn = "Macen forsvant (sovnet?)" if borte >= MAC_BORTE else f"bygget hadde gått {min_bygg:.0f} min"
                print(f"::warning::{grunn} – startet på nytt på GitHub (dette bygget avbrytes).")
                return
            time.sleep(SJEKK)
            continue
        if ko:
            # Målt fra vakta startet (samtidig som byggejobben ble satt i kø), ikke fra jobbens created_at,
            # som kan ta med tiden velg-maskin ventet.
            min_i_ko = (time.time() - start) / 60
            paa = mac_paa()
            print(f"Bygget har stått {min_i_ko:.1f} min i kø på Macen (Mac-runner på: {'ja' if paa else 'nei'}).")
            if (min_i_ko >= KO_UTEN_MAC and not paa) or min_i_ko >= MAKS_KO:
                kall(f"/actions/workflows/{os.environ['WORKFLOW']}/dispatches", gh, "POST",
                     {"ref": os.environ.get("REF") or "main"})
                print("::warning::Bygget sto i kø på Macen – startet på nytt på GitHub (dette bygget avbrytes).")
                return
        time.sleep(SJEKK)
    print("Vakta ga seg etter maks tid.")


try:
    main()
except Exception as e:
    print(f"::warning::mac-vakt: {e}")
sys.exit(0)
