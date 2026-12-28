#!/usr/bin/env python3
"""Vakt over byggejobbene: flytter en kjøring når anslaget ikke holdt (12.12.2026, begge veier fra 22.12.2026).

  * Fra Macen til GitHub: Macen sovnet (ingen Mac-runner på nett), bygget står stille, eller køen på Macen ble mye lengre enn anslått.
  * Fra GitHub til Macen: jobben har stått i GitHubs kø lenger enn anslått, og Macen rekker det før. (22.12.2026 sto ti prøvebygg i over
    en time hos GitHub mens Macen var ledig.)
Flytting = kjøringen startes på nytt (workflow_dispatch); «concurrency» avbryter denne. Et prøvebygg tar bare med appene som
ikke er grønne ennå. Høyst én flytting: vakta går bare når velg-maskin.py sier flytt=ja, og det sier den aldri om et flyttet
bygg eller om [ikke-mac]. Bygg køen har startet (fra 28.12.2026 velges de som en vanlig push), flyttes bare fra Macen til
GitHub når Macen blir borte, aldri fra GitHub til Macen (er_flyttet regner alle automatisk startede bygg som flyttet). Er opplastingen til TestFlight i gang, flyttes ingenting.

Miljø: ACTIONS_TOKEN (github.token, actions: write), RUNNER_TOKEN (runnerstatus), REPO, RUN_ID, WORKFLOW, REF,
ANSLAG_MAC og ANSLAG_GITHUB (minutter til siste jobb bør ha startet), APPER og ANDROID (JSON, bare prøvebygg).
Skriptet feiler aldri: går noe galt, skrives en advarsel.   Selvtest: python3 .github/scripts/mac-vakt.py --selvtest
"""
import json, os, sys, time, urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import maskinmodell as M

MAC_BORTE = 3     # min uten Mac-runner på nett før vi flytter
MAC_FOR_SENT = 8  # min over anslaget i kø på Macen før GitHub vurderes
MAKS_BYGG = 30    # min – unaturlig lenge for én jobb på Macen
GH_FOR_SENT = 2   # min over anslaget i kø hos GitHub før Macen vurderes
SJEKK = 45        # sek
MAKS_TID = 70     # min


def vurder(jobber, anslag, mac_paa, borte, gikk, flyttet=False):
    """Skal kjøringen flyttes nå? Gir ("github", grunn), ("mac?"|"github?", grunn) når det må regnes på, "ferdig" eller None.
    jobber: [{"sted", "status", "alder" (min siden den startet, eller siden den ble satt i kø), "laster_opp"}].
    anslag: {"mac", "github"}. borte: min uten Mac på nett. gikk: min siden vakta startet.
    flyttet: kjøringen er alt flyttet (til Macen). Da er bare «Macen forsvant» grunn nok til å flytte den igjen."""
    if jobber and all(j["status"] == "completed" for j in jobber):
        return "ferdig"
    if any(j["laster_opp"] for j in jobber):
        return None
    aapne = [j for j in jobber if j["status"] != "completed"]
    mac = [j for j in aapne if j["sted"] == "mac"]
    gaar = [j for j in mac if j["status"] == "in_progress"]
    if mac and borte >= MAC_BORTE:
        return "github", "Macen forsvant (sovnet?)"
    if flyttet:
        return None
    if any(j["alder"] >= MAKS_BYGG for j in gaar):
        return "github", f"en jobb på Macen har gått i over {MAKS_BYGG} min"
    if mac and not gaar and mac_paa and gikk >= anslag["mac"] + MAC_FOR_SENT:
        return "github?", f"har stått {gikk:.0f} min i kø på Macen (anslått {anslag['mac']:.0f})"
    gh = [j for j in aapne if j["sted"] == "github" and j["status"] != "in_progress"]
    if gh and mac_paa and max(j["alder"] for j in gh) >= anslag["github"] + GH_FOR_SENT:
        return "mac?", f"har stått {max(j['alder'] for j in gh):.0f} min i kø hos GitHub (anslått {anslag['github']:.0f})"
    return None


_kø = {"tid": 0.0, "t": None}


def macen():
    """Er Macen på nett? Svarer ikke GitHub på runner-lista, leses det ut av jobblista (høyst hvert tredje minutt):
    på = den bygger noe nå, eller ingen venter på den. Da merkes en Mac som sover, ved at køen står og ingen bygger."""
    try:
        return bool(M.macer())
    except Exception:  # noqa: BLE001
        try:
            if time.time() - _kø["tid"] > 170:
                _kø.update(tid=time.time(), t=M.tilstand())
            t = _kø["t"]
            return bool(t["mac_gaar"]) or not t["mac_ko"]
        except Exception:  # noqa: BLE001
            return True


def egne_jobber():
    ut = []
    for j in M.hent(f"/actions/runs/{os.environ['RUN_ID']}/jobs?per_page=100")["jobs"]:
        if not M.sted(j):
            continue
        steg = [s for s in j.get("steps") or [] if s["name"].startswith("Last opp til TestFlight")]
        ut.append({"navn": j["name"], "sted": M.sted(j), "status": j["status"], "konklusjon": j.get("conclusion"),
                   "alder": M.minutter(M.tid(j["started_at"] if j["status"] == "in_progress" else j["created_at"])),
                   # Fra opplastingen har startet, er det meste gjort: da flyttes aldri noe
                   "laster_opp": any(s["status"] != "queued" and s.get("conclusion") != "skipped" for s in steg)})
    return ut


def foran():
    """Hvor mange andre kjøringer som har stått lenger enn vår. De får Macen først, så ikke alle flytter samtidig."""
    try:
        return sum(1 for r in M.aktive() if r["id"] < int(os.environ["RUN_ID"]))
    except Exception:  # noqa: BLE001
        return 0


def igjen_av(jobber):
    prove = bool(os.environ.get("APPER"))
    return ([j["navn"].replace("kompiler ", "") if prove else os.environ["WORKFLOW"][:-4] for j in jobber if j["status"] != "completed"],
            "prove" if prove else "full")


def gjenstaar_hos_github(ko, ventet):
    """Hvor lenge til i GitHubs kø. Er vi over tiden de andre ventet, vet ingen – regn med minst fem minutter til."""
    return max(5.0, ko - ventet)


def mac_raskere(jobber):
    """Blir det som gjenstår ferdig på Macen klart før GitHub engang begynner på det?"""
    t = M.tilstand()
    try:
        macer = M.macer()
    except Exception:  # noqa: BLE001
        macer = M.macer_fra_jobber(t)
    if not macer:
        return False
    apper, slag = igjen_av(jobber)
    tab = M.tabell()
    ledig = M.ledig_fra(t["mac_gaar"], t["mac_ko"], len(macer))
    ferdig = ledig[0] + sum(M.varighet(a, slag, tab, t["ferske"])[0] for a in apper) / len(macer) + 1
    ventet = max(j["alder"] for j in jobber if j["sted"] == "github" and j["status"] not in ("completed", "in_progress"))
    rest = gjenstaar_hos_github(M.github_ko(t["ventet"], t["i_ko"]), ventet)
    print(f"  på Macen ferdig om ca. {ferdig:.0f} min, hos GitHub minst {rest:.0f} min til i kø", flush=True)
    return ferdig < rest


def github_raskere(jobber):
    """Er GitHub klart raskere enn å bli stående i kø på Macen?"""
    igjen, slag = igjen_av(jobber)
    t = M.tilstand()
    bare_gh = max(x[1] for x in M.plan(igjen, slag, t, []).values())
    # Våre egne jobber står alt i køen på Macen, så summen av køen er tiden til de er ferdige der
    return bare_gh + 3 < M.ledig_fra(t["mac_gaar"], t["mac_ko"], max(1, len(M.macer())))[-1]


def flytt_inndata(til, apper, android, alle):
    """Det den nye kjøringen av prøvebygget skal ta: alt som ikke er grønt ennå – Apple-appene (med maskin), Android-appene og
    Edge-testene. alle: jobbene i denne kjøringen. Android og Edge går på Linux og avbrytes med resten når kjøringen flyttes
    (26.12.2026, funn gj-oppsett-provebygg-flytt-mister-android: Android ble ikke med, og prøvebygget ble likevel grønt)."""
    gronne = {j["name"].replace("kompiler ", "") for j in alle if j.get("conclusion") == "success"}
    merke = ["self-hosted", "macOS", "ARM64"] if til == "mac" else "xcode-27"
    edge = any(j["name"].endswith("edge-tester") and j.get("conclusion") not in ("success", "skipped") for j in alle)
    return {"edge": "true" if edge else "false",
            "apper": json.dumps([{**a, "runs_on": merke} for a in apper if a["app"] not in gronne]),
            "android": json.dumps([a for a in android if a["app"] not in gronne])}


def flytt(til, jobber):
    data = {"ref": os.environ.get("REF") or "main"}
    if os.environ.get("APPER"):
        data["inputs"] = flytt_inndata(til, json.loads(os.environ["APPER"]), json.loads(os.environ.get("ANDROID") or "[]"),
                                       M.hent(f"/actions/runs/{os.environ['RUN_ID']}/jobs?per_page=100")["jobs"])
    urllib.request.urlopen(urllib.request.Request(
        f"{M.API}/actions/workflows/{os.environ['WORKFLOW']}/dispatches", data=json.dumps(data).encode(), method="POST",
        headers={"Accept": "application/vnd.github+json", "User-Agent": "mac-vakt", "Authorization": "Bearer " + os.environ["ACTIONS_TOKEN"]}), timeout=20)


def er_flyttet():
    """Startet av vakta selv (et flyttet bygg)? Feiler lesingen, gjelder de vanlige reglene."""
    try:
        r = M.hent(f"/actions/runs/{os.environ['RUN_ID']}")
        return r.get("event") == "workflow_dispatch" and (r.get("triggering_actor") or {}).get("login") == "github-actions[bot]"
    except Exception:  # noqa: BLE001
        return False


def main():
    flyttet = er_flyttet()
    start, borte_siden = time.time(), None
    anslag = {"mac": float(os.environ.get("ANSLAG_MAC") or 0), "github": float(os.environ.get("ANSLAG_GITHUB") or 0)}
    while (time.time() - start) / 60 < MAKS_TID:
        try:
            jobber = egne_jobber()
            paa = macen()
        except Exception as e:  # noqa: BLE001
            print(f"(fikk ikke svar: {type(e).__name__}: {e})", flush=True)
            time.sleep(SJEKK * 2)
            continue
        print(f"{(time.time() - start) / 60:.0f} min: " + ", ".join(f"{j['navn']} {j['sted']} {j['status']} {j['alder']:.0f}" for j in jobber
              if j["status"] != "completed") + f" · Macen {'på' if paa else 'borte'}", flush=True)
        borte_siden = None if paa else (borte_siden or time.time())
        svar = vurder(jobber, anslag, paa, (time.time() - borte_siden) / 60 if borte_siden else 0, (time.time() - start) / 60, flyttet)
        if svar == "ferdig":
            print("Byggejobbene er ferdige – vakta gir seg.")
            return
        if svar:
            til, grunn = svar
            if til == "github?":
                til = "github" if github_raskere(jobber) else None
            elif til == "mac?":
                time.sleep(15 * min(6, foran()))
                jobber = egne_jobber()          # kan ha startet imens
                igjen = vurder(jobber, anslag, macen(), 0, 0)
                til = "mac" if isinstance(igjen, tuple) and igjen[0] == "mac?" and mac_raskere(jobber) else None
                if not til:
                    time.sleep(90)
            if til:
                flytt(til, jobber)
                print(f"::warning title=Flyttet::Kjøringen {grunn} – startet på nytt {'på Macen' if til == 'mac' else 'hos GitHub'} (denne avbrytes).")
                return
        time.sleep(SJEKK)
    print("Vakta ga seg etter maks tid.")


def selvtest():
    feil = []

    def sjekk(navn, fikk, ventet):
        fikk = fikk[0] if isinstance(fikk, tuple) else fikk
        print(f"{'✓' if fikk == ventet else '✗'} {navn}" + ("" if fikk == ventet else f": fikk {fikk}, ventet {ventet}"))
        if fikk != ventet:
            feil.append(navn)
    j = lambda sted, status, alder=0, opp=False: {"sted": sted, "status": status, "alder": alder, "laster_opp": opp}
    a = {"mac": 2, "github": 3}
    v = lambda jobber, paa=True, borte=0, gikk=0: vurder(jobber, a, paa, borte, gikk)
    sjekk("i GitHubs kø 6 min (anslått 3): regn på Macen", v([j("github", "queued", 6)]), "mac?")
    sjekk("i GitHubs kø 4 min: vent litt til", v([j("github", "queued", 4)]), None)
    sjekk("i GitHubs kø lenge, Macen av: vent", v([j("github", "queued", 40)], paa=False), None)
    sjekk("bygger hos GitHub: ikke flytt", v([j("github", "in_progress", 20)]), None)
    sjekk("køen er 80 min, vi har ventet 3: 77 igjen", gjenstaar_hos_github(80, 3), 77)
    sjekk("over tiden de andre ventet: minst fem til", gjenstaar_hos_github(1, 6), 5)
    sjekk("Macen sovnet mens jobben sto i kø", v([j("mac", "queued", 4)], paa=False, borte=3), "github")
    sjekk("Macen sovnet midt i bygget", v([j("mac", "in_progress", 9)], paa=False, borte=4), "github")
    sjekk("Macen sovnet midt i opplastingen: rør den ikke", v([j("mac", "in_progress", 9, True)], paa=False, borte=9), None)
    sjekk("opplasting i gang: aldri flytt, uansett tid", v([j("mac", "in_progress", 31, True)]), None)
    sjekk("bygget har stått i 30 min", v([j("mac", "in_progress", 30)]), "github")
    sjekk("køen på Macen er mye lengre enn anslått: regn på nytt", v([j("mac", "queued", 11)], gikk=11), "github?")
    sjekk("flere apper etter hverandre på Macen er ikke kø", v([j("mac", "in_progress", 1), j("mac", "queued", 11)], gikk=11), None)
    f = lambda jobber, paa=True, borte=0: vurder(jobber, a, paa, borte, 99, True)
    sjekk("flyttet bygg, Macen sovner: til GitHub", f([j("mac", "queued", 76)], paa=False, borte=3), "github")
    sjekk("flyttet bygg, lang kø på Macen: la det stå", f([j("mac", "queued", 40)]), None)
    sjekk("flyttet bygg som går lenge: la det gå", f([j("mac", "in_progress", 40)]), None)
    sjekk("alt ferdig", v([j("mac", "completed"), j("github", "completed")]), "ferdig")
    k = lambda navn, konklusjon: {"name": navn, "conclusion": konklusjon}
    alle = [k("plan", "success"), k("kompiler brev-ios", "success"), k("kompiler brev-mac", None), k("kompiler handle-android", "cancelled"),
            k("kompiler jobb-android", "success"), k("kompiler edge-tester", None)]
    inn = flytt_inndata("mac", [{"app": "brev-ios"}, {"app": "brev-mac"}], [{"app": "handle-android", "gradle": "8.9"}, {"app": "jobb-android", "gradle": "8.9"}], alle)
    sjekk("flytting: Android som ikke er grønn, blir med", json.loads(inn["android"]), [{"app": "handle-android", "gradle": "8.9"}])
    sjekk("flytting: bare Apple-appene som gjenstår, med maskin", json.loads(inn["apper"]), [{"app": "brev-mac", "runs_on": ["self-hosted", "macOS", "ARM64"]}])
    sjekk("flytting: Edge-testene som ikke var ferdige, blir med", inn["edge"], "true")
    sjekk("flytting uten Android: tom liste", flytt_inndata("github", [{"app": "brev-mac"}], [], alle[:3])["android"], "[]")
    yml = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "workflows", "provebygg.yml"), encoding="utf-8").read()
    sjekk("provebygg.yml tar imot Android ved flytting", ["      android:\n" in yml, "android: ${{ inputs.android || steps.p.outputs.android || '[]' }}" in yml,
                                                         "ANDROID: ${{ needs.plan.outputs.android }}" in yml], [True] * 3)
    print("\nSelvtest: " + ("ALT OK" if not feil else f"{len(feil)} FEIL"))
    return 1 if feil else 0


if __name__ == "__main__":
    if "--selvtest" in sys.argv:
        sys.exit(selvtest())
    try:
        main()
    except Exception as e:  # noqa: BLE001
        print(f"::warning::mac-vakt: {type(e).__name__}: {e}")
