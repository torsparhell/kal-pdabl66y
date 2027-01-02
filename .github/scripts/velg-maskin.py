#!/usr/bin/env python3
"""Velger byggemaskin for Apple-bygg: MacBooken (runnerne torsmbp*) eller GitHub (xcode-27). Tor 2.12.2026, ny beregning 22.12.2026.

Regelen: hver app bygges der den blir FERDIG først. Regnestykket (tid per app, køen på Macen, GitHubs faktiske kø) står i
maskinmodell.py. Et prøvebygg med flere apper kan deles mellom Macen og GitHub.
Alltid Macen, aldri flyttet: [bare-mac] i commit-meldingen, når Tor har bedt om det (30.12.2026).
Alltid GitHub: [ikke-mac] i commit-meldingen, Tor sitter i møte etter kalenderen (i_mote, Tor 28.12.2026), og Macen av eller
uten nett. Bygg opplastingskøen eller en planlagt jobb starter, velges som alle andre når kalenderen er lest; kan den ikke
leses, går de på GitHub som før (ingen har sjekket om Tor sitter i møte).
Holder ikke anslaget, flytter mac-vakt.py kjøringen – høyst én gang. Et flyttet bygg kjennes igjen her og går dit det skal.
Feiler lesingen av køen: Macen når den er ledig, ellers GitHub. Bygget stopper aldri av den grunn.
BRYTEREN BARE_MACBOOK i maskinmodell.py (Tor 2.1.2027, prøveuke) går foran alt over: alltid Macen, flytt=nei, også med
[ikke-mac]. Er Macen av, venter bygget i kø. Møter: se bare_macbook() – prøvebygget stopper så send.py spør Tor, og bare
hans valg ([mote-github]) gir GitHub. Sett bryteren til False for å få valget over tilbake.

Miljø: RUNNER_TOKEN (Administration: read), ACTIONS_TOKEN (github.token), REPO, WORKFLOW, RUN_ID, og for prøvebygg APPER (JSON).
Skriver til $GITHUB_OUTPUT: runs_on og mac (vanlige bygg), apper med runs_on per app (prøvebygg), flytt (ja = mac-vakt kan
flytte den), anslag_mac og anslag_github (minutter til siste jobb bør ha startet).

  python3 .github/scripts/velg-maskin.py --selvtest
"""
import json, os, sys, urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import maskinmodell as M

MERKER = {"mac": ["self-hosted", "macOS", "ARM64"], "github": "xcode-27"}
NAVN = {"mac": "MacBooken (torsmbp)", "github": "GitHub (xcode-27)"}
BOT = "github-actions[bot]"
FLYTTET = "flyttet av Mac-vakta, fordi det gikk for sent der den sto"
BARE_MAC_GRUNN = "bare MacBooken (bryteren BARE_MACBOOK i maskinmodell.py, prøveuke fra 2.1.2027): er den av, venter bygget til den er tilbake"
# Møter i prøveuka (Tor 2.1.2027: «skal den ikke automatisk bygge på GitHub men spørre først»). send.py --mote setter merkene.
MOTE_GITHUB, MOTE_MAC = "[mote-github]", "[mote-mac]"
SPOR = "Tor sitter i møte, og ingen har spurt ham hvor det skal bygges (send.py sier hva chatten spør om)"
STILLE = "https://oqdjxiokzjepznvhbvkn.supabase.co/functions/v1/mac-stille"


def i_mote():
    """Sitter Tor i møte nå? True eller False fra kalenderen, None når den ikke kan leses.
    Edge-funksjonen mac-stille svarer bare ja eller nei. Ingen nøkkel: jobben viser GitHubs OIDC-bevis (id-token: write i
    felles-apple.yml). Prøvebygg og andre jobber uten beviset får None og velger som før."""
    url, nokkel = os.environ.get("ACTIONS_ID_TOKEN_REQUEST_URL"), os.environ.get("ACTIONS_ID_TOKEN_REQUEST_TOKEN")
    if not url or not nokkel:
        return None
    try:
        les = lambda req: json.loads(urllib.request.urlopen(req, timeout=10).read())
        bevis = les(urllib.request.Request(url + "&audience=mac-stille", headers={"Authorization": "Bearer " + nokkel}))["value"]
        svar = les(urllib.request.Request(STILLE, data=b"{}", method="POST", headers={
            "Authorization": "Bearer " + bevis, "Content-Type": "application/json", "User-Agent": "velg-maskin"}))
        return svar["stille"] if isinstance(svar.get("stille"), bool) else None
    except Exception as e:  # noqa: BLE001
        print(f"Fikk ikke lest kalenderen ({type(e).__name__}: {e})")
        return None


def bare_macbook(prove, melding, mote=i_mote):
    """Maskinen når bryteren BARE_MACBOOK står på: (sted, grunn). sted er "mac", "github" eller "spor".
    GitHub bare når Tor sitter i møte OG har valgt det for denne ene pushen ([mote-github], satt av send.py --mote github).
    Et prøvebygg mens han sitter i møte uten at noen har spurt ham: "spor" – ingenting kompileres, send.py stopper og ber
    chatten spørre. Et vanlig bygg (noen pushet uten send.py) følger bryteren: MacBooken, eller kø der. [ikke-mac] virker ikke."""
    if not prove and MOTE_GITHUB not in melding:
        return "mac", BARE_MAC_GRUNN
    if mote() is not True:      # ikke møte, eller kalenderen kan ikke leses
        return "mac", BARE_MAC_GRUNN
    if MOTE_GITHUB in melding:
        return "github", "Tor sitter i møte og har valgt GitHub for denne ene pushen ([mote-github])"
    if MOTE_MAC in melding:
        return "mac", "Tor sitter i møte og har valgt MacBooken ([mote-mac])"
    return "spor", SPOR


def startet_av_bot(r):
    """Startet en automatisk jobb denne kjøringen? En vanlig push bygg-igjen.yml har startet om igjen, teller ikke:
    der velges maskinen på nytt, og den er ingen flytting."""
    if (r.get("triggering_actor") or {}).get("login") != BOT:
        return False
    return not (r.get("run_attempt", 1) > 1 and r.get("event") != "workflow_dispatch")


def bot_rett_for(run, tidligere):
    """Var forrige kjøring i workflowen også startet av en automatisk jobb, og er den uferdig eller avbrutt nå nettopp?
    Da er denne enten en flytting av den eller startet oppå den: den går på GitHub og flyttes aldri igjen."""
    for r in sorted(tidligere, key=lambda r: -r["id"]):
        if r["id"] >= run["id"]:
            continue
        nylig = r["status"] != "completed" or (r.get("conclusion") == "cancelled" and
                                               M.minutter(M.tid(r["updated_at"]), M.tid(run["created_at"])) < 3)
        return nylig and startet_av_bot(r)
    return False


def flyttet_til(run, tidligere, jobber_i):
    """Er denne kjøringen en flytting mac-vakt nettopp startet? Gir "mac", "github" eller None.
    Forrige kjøring i workflowen er da uferdig eller avbrutt nå nettopp, og var ikke selv startet av en bot."""
    for r in sorted(tidligere, key=lambda r: -r["id"]):
        if r["id"] >= run["id"]:
            continue
        nylig = r["status"] != "completed" or (r.get("conclusion") == "cancelled" and
                                               M.minutter(M.tid(r["updated_at"]), M.tid(run["created_at"])) < 3)
        if not nylig or startet_av_bot(r):
            return None
        steder = [M.sted(j) for j in jobber_i(r) if M.sted(j)]
        return {"mac": "github", "github": "mac"}[steder[0]] if steder else None
    return None


def tvunget(run, mote=i_mote):
    """(sted, grunn) når valget er gitt på forhånd, ellers None."""
    if "[ikke-mac]" in ((run.get("head_commit") or {}).get("message") or ""):
        return "github", "[ikke-mac] i commit-meldingen, Macen skal være stille"
    if "[bare-mac]" in ((run.get("head_commit") or {}).get("message") or ""):
        return "mac", "[bare-mac] i commit-meldingen, Tor vil ha bygget på MacBooken"
    stille = mote()
    if stille:
        return "github", "Tor sitter i møte (kalenderen), Macen skal være stille"
    if run.get("event") == "workflow_dispatch" and (run.get("triggering_actor") or {}).get("login") == BOT:
        if run.get("run_attempt", 1) > 1:      # startet om igjen: ingen flytting, maskinen velges på nytt (Tor 28.12.2026)
            return ("github", "startet på nytt, og kalenderen kunne ikke leses") if stille is None else None
        tidligere = M.hent(f"/actions/workflows/{M.apple(run)}/runs?per_page=6")["workflow_runs"]
        til = flyttet_til(run, tidligere, lambda r: M.hent(f"/actions/runs/{r['id']}/jobs?per_page=100")["jobs"])
        if til:
            return til, FLYTTET
        if bot_rett_for(run, tidligere):
            return "github", "startet av en automatisk jobb rett etter en annen (flyttes ikke flere ganger)"
        if stille is None:
            return "github", "startet av opplastingskøen eller en planlagt jobb, og kalenderen kunne ikke leses"
        # Kalenderen er lest og Tor sitter ikke i møte (Tor 28.12.2026): velges som en vanlig push
    return None


def velg(apper, slag):
    """{app: (sted, ferdig om, start om)}, grunn, kan flyttes."""
    alt = lambda s: {a: (s, 0.0, 0.0) for a in apper}
    if M.BARE_MACBOOK:      # prøveuka fra 2.1.2027: aldri vakt. Er Macen av, venter bygget i kø til den er tilbake
        try:
            melding = (M.hent("/actions/runs/" + os.environ["RUN_ID"]).get("head_commit") or {}).get("message") or ""
        except Exception:  # noqa: BLE001
            melding = ""
        sted, grunn = bare_macbook(slag == "prove", melding)
        return alt(sted), grunn, False
    run = None
    try:
        run = M.hent("/actions/runs/" + os.environ["RUN_ID"])
        t = tvunget(run)
        if t:
            # Flyttet til Macen: vakta går igjen, men sender den bare til GitHub hvis Macen blir borte (25.12.2026)
            return alt(t[0]), t[1], t == ("mac", FLYTTET)
    except Exception as e:  # noqa: BLE001
        print(f"Fikk ikke lest kjøringen ({type(e).__name__}: {e})")
    if run is None:      # vet ikke om [ikke-mac] står der: Tor kan sitte i møte
        return alt("github"), "fikk ikke lest commit-meldingen", False
    try:
        macer = M.macer()
    except Exception:  # noqa: BLE001
        macer = None         # grensen er brukt opp eller nøkkelen mangler: se i jobblista under
    if macer == []:
        return alt("github"), "Macen er av eller uten nett", True
    try:
        t = M.tilstand(run)
        sett = "" if macer else " (Macen lest ut av jobblista)"
        macer = macer or M.macer_fra_jobber(t)
        if not macer:
            return alt("github"), "vet ikke om Macen er på, og den har ikke bygget nylig", True
    except Exception as e:  # noqa: BLE001
        if macer is None:
            return alt("github"), f"fikk verken lest Macen eller køen ({type(e).__name__})", True
        ledig = any(not r["busy"] for r in macer)
        return alt("mac" if ledig else "github"), f"fikk ikke lest køen ({type(e).__name__}), Macen er {'ledig' if ledig else 'opptatt'}", True
    f = M.plan(apper, slag, t, macer)
    gh = M.github_ko(t["ventet"], t["i_ko"])
    return f, (f"ferdig om ca. {max(x[1] for x in f.values()):.0f} min. Macen: {len(t['mac_gaar'])} går, {len(t['mac_ko'])} i kø. "
               f"GitHub: {len(t['gh_gaar'])} går, {len(t['gh_ko'])} i kø, ventetid ca. {gh:.0f} min{sett}"), True


def main():
    prove = json.loads(os.environ["APPER"]) if os.environ.get("APPER") else None
    apper = [a["app"] for a in prove] if prove else [os.environ["WORKFLOW"][:-4]]
    try:
        f, grunn, flytt = velg(apper, "prove" if prove else "full")
    except Exception as e:  # noqa: BLE001
        f, grunn, flytt = {a: ("mac" if M.BARE_MACBOOK else "github", 0, 0) for a in apper}, f"maskinvalget feilet ({type(e).__name__}: {e})", False
    spor = any(x[0] == "spor" for x in f.values())      # møte og ingen har spurt Tor: prøvebygget kompilerer ingenting
    if spor:
        f = {a: ("mac", 0, 0) for a in apper}
    paa = {s: [a for a in apper if f[a][0] == s] for s in ("mac", "github")}
    hvor = " + ".join(NAVN[s] + (f" [{', '.join(paa[s])}]" if paa["mac"] and paa["github"] else "") for s in paa if paa[s])
    linje = f"Byggemaskin: ingen ennå – {grunn}" if spor else f"Byggemaskin: {hvor} – {grunn}"
    print(linje)
    print(f"Mac-runnere: {M.sett_runnere}")
    for navn in M.nede:
        try:
            from importlib import import_module
            print(f"::warning title=Mac-tjeneste::{navn} har stoppet, så Macen bygger bare én ting om gangen. Neste prøvebygg på Macen prøver å "
                  f"starte den. Står dette også etterpå, må Tor i Terminal på MacBooken: {import_module('mac-tjeneste').hjelp(navn)}")
        except Exception as e:  # noqa: BLE001
            print(f"({navn} har stoppet; fikk ikke skrevet hjelpen: {e})")
    ut = {"mac": "true" if paa["mac"] else "false", "flytt": "ja" if flytt else "nei", "mote": "spor" if spor else "",
          "anslag_mac": round(max([f[a][2] for a in paa["mac"]], default=0), 1),
          "anslag_github": round(max([f[a][2] for a in paa["github"]], default=0), 1)}
    if prove:
        # Lengste jobb først også i matrisen, så den ikke blir stående igjen alene til slutt
        ut["apper"] = json.dumps([{**a, "runs_on": MERKER[f[a["app"]][0]]} for a in sorted(prove, key=lambda a: -f[a["app"]][1] + f[a["app"]][2])])
    else:
        ut["runs_on"] = json.dumps(MERKER[f[apper[0]][0]])
    with open(os.environ.get("GITHUB_OUTPUT", "/dev/null"), "a") as fil:
        fil.writelines(f"{k}={v}\n" for k, v in ut.items())
    with open(os.environ.get("GITHUB_STEP_SUMMARY", "/dev/null"), "a") as fil:
        fil.write(linje + "\n")


def selvtest():
    feil = []

    def sjekk(navn, fikk, ventet):
        print(f"{'✓' if fikk == ventet else '✗'} {navn}" + ("" if fikk == ventet else f": fikk {fikk}, ventet {ventet}"))
        if fikk != ventet:
            feil.append(navn)
    hvor = lambda f: {a: x[0] for a, x in f.items()}
    tom = [0.0] * 5
    bryter, M.BARE_MACBOOK = M.BARE_MACBOOK, True
    os.environ.pop("RUN_ID", None)      # med bryteren på spørres ingen: verken GitHub eller kalenderen
    f, grunn, kan_flyttes = velg(["a-ios", "b-mac"], "prove")
    sjekk("bryteren BARE_MACBOOK: alt på Macen", hvor(f), {"a-ios": "mac", "b-mac": "mac"})
    sjekk("bryteren BARE_MACBOOK: vakta hoppes over (flytt=nei)", kan_flyttes, False)
    galt = lambda: 1 / 0
    sjekk("bryteren, vanlig bygg uten merke: kalenderen spørres ikke", bare_macbook(False, "x", galt)[0], "mac")
    sjekk("bryteren, vanlig bygg i møte, pushet uten send.py: MacBooken (eller kø der)", bare_macbook(False, "x [ikke-mac]", galt)[0], "mac")
    sjekk("bryteren, prøvebygg i møte, ingen har spurt Tor: stopp og spør", bare_macbook(True, "x", lambda: True)[0], "spor")
    sjekk("bryteren, prøvebygg i møte med [ikke-mac]: stopp og spør (merket virker ikke)", bare_macbook(True, "x [ikke-mac]", lambda: True)[0], "spor")
    sjekk("bryteren, prøvebygg utenfor møte: MacBooken", bare_macbook(True, "x", lambda: False)[0], "mac")
    sjekk("bryteren, prøvebygg, kalenderen kan ikke leses: MacBooken", bare_macbook(True, "x", lambda: None)[0], "mac")
    sjekk("bryteren, møte, Tor valgte GitHub: GitHub for denne pushen", [bare_macbook(p, "Versjon [mote-github]", lambda: True)[0] for p in (True, False)], ["github"] * 2)
    sjekk("bryteren, [mote-github] uten møte: MacBooken", [bare_macbook(p, "x [mote-github]", lambda: False)[0] for p in (True, False)], ["mac"] * 2)
    sjekk("bryteren, møte, Tor valgte MacBooken", bare_macbook(True, "x [mote-mac]", lambda: True)[0], "mac")
    M.BARE_MACBOOK = False      # resten av selvtesten prøver det vanlige valget, som bryteren kan snus tilbake til
    sjekk("Macen ledig: Macen", hvor(M.fordel([("a", 0.5, 2)], [0], tom, 0.5)), {"a": "mac"})
    sjekk("Macen av: GitHub", hvor(M.fordel([("a", 0.5, 2)], [], tom, 60)), {"a": "github"})
    sjekk("Macen opptatt i 2 min, GitHubs kø 40 min (22.12): Macen", hvor(M.fordel([("a", 0.5, 2)], [2], tom, 40)), {"a": "mac"})
    sjekk("Macen opptatt i 20 min, GitHub ledig: GitHub", hvor(M.fordel([("a", 0.5, 2)], [20], tom, 0.5)), {"a": "github"})
    mange = M.fordel([(f"u{i}", 1.5, 6) for i in range(10)], [0], tom, 0.5)
    sjekk("ti apper, begge ledige: deles", {x[0] for x in mange.values()}, {"mac", "github"})
    sjekk("ti apper, GitHubs kø 60 min: alt på Macen", {x[0] for x in M.fordel([(f"u{i}", 1.5, 6) for i in range(10)], [0], tom, 60).values()}, {"mac"})
    sjekk("appene i én kjøring går etter hverandre på Macen", max(x[1] for x in M.fordel([("a", 2, 9), ("b", 2, 9)], [1], tom, 60).values()), 5)
    sjekk("kontoens tak: fem går hos GitHub, den sjette venter", M.ledig_fra([3, 4, 5, 6, 7], [], 5)[0], 3)
    sjekk("køen foran oss legges til", M.ledig_fra([1], [2, 2], 1), [5])
    sjekk("GitHub-kø: det siste jobbene ventet", M.github_ko([1, 30, 40], [2]), 30)
    sjekk("nesten ingen starter: den eldste i kø bestemmer", M.github_ko([1], [5, 55]), 55)
    sjekk("ferske målinger går foran tabellen", M.varighet("a", "prove", {"prove": {"a": [1, 4]}}, {("prove", "a", "mac"): [2, 2, 2]}), (2, 4))
    N = lambda *s: [{"name": f"m{i}", "status": x} for i, x in enumerate(s)]
    sjekk("én tjeneste borte mens den andre går: meldes", M.nede_mens_andre_gaar(N("offline", "online")), ["m0"])
    sjekk("begge borte: Macen sover, ingen melding", M.nede_mens_andre_gaar(N("offline", "offline")), [])
    T = lambda alder, vent=0: {"mac_sett": {"torsmbp-2": alder}, "ventet": [vent] * 3, "i_ko": []}
    sjekk("403, Macen bygde for 5 min siden: ledig Mac", M.macer_fra_jobber(T(5)), [{"name": "torsmbp-2", "busy": False}])
    sjekk("403, Macen bygger nå: opptatt Mac", M.macer_fra_jobber(T(0)), [{"name": "torsmbp-2", "busy": True}])
    sjekk("403, to timer siden, GitHub uten kø: ikke Macen", M.macer_fra_jobber(T(120)), [])
    sjekk("403, to timer siden, GitHubs kø 50 min: prøv Macen", len(M.macer_fra_jobber(T(120, 50))), 1)
    J = lambda s: [{"labels": MERKER[s] if s == "mac" else [MERKER[s]]}]
    R = lambda i, hvem="torsparhell", status="queued", k=None: {"id": i, "status": status, "conclusion": k, "triggering_actor": {"login": hvem},
                                                               "created_at": "2026-12-22T10:00:00Z", "updated_at": "2026-12-22T09:59:30Z"}
    meg = R(9, BOT)
    sjekk("sto i kø hos GitHub, flyttet: Macen", flyttet_til(meg, [meg, R(8)], lambda r: J("github")), "mac")
    sjekk("sto på Macen, flyttet: GitHub", flyttet_til(meg, [meg, R(8, status="completed", k="cancelled")], lambda r: J("mac")), "github")
    sjekk("forrige er ferdig: køen startet den, ikke en flytting", flyttet_til(meg, [meg, R(8, status="completed", k="success")], lambda r: J("mac")), None)
    sjekk("forrige var selv flyttet: aldri to ganger", flyttet_til(meg, [meg, R(8, BOT)], lambda r: J("mac")), None)
    ekte, M.hent = M.hent, lambda *a, **k: meg if a[0].startswith("/actions/runs/1") else {"workflow_runs": [meg, R(8)], "jobs": J("github")}
    os.environ.update(RUN_ID="1")
    meg = {**R(9, BOT), "event": "workflow_dispatch", "path": ".github/workflows/brev-ios.yml"}
    sjekk("flyttet til Macen: vakta går igjen", velg(["brev-ios"], "full")[2], True)
    ko = {**R(9, BOT), "event": "workflow_dispatch", "path": ".github/workflows/brev-ios.yml"}
    ferdig = R(8, status="completed", k="success")
    M.hent = lambda *a, **k: {"workflow_runs": [ko, ferdig], "jobs": J("mac")}
    sjekk("køen startet bygget, Tor er ikke i møte: velges som en vanlig push", tvunget(ko, lambda: False), None)
    sjekk("køen startet bygget, kalenderen kan ikke leses: GitHub", tvunget(ko, lambda: None)[0], "github")
    sjekk("køen startet bygget, Tor er i møte: GitHub", tvunget(ko, lambda: True)[0], "github")
    M.hent = lambda *a, **k: {"workflow_runs": [ko, R(8, BOT)], "jobs": J("mac")}
    sjekk("forrige var også startet automatisk og går ennå: GitHub, aldri i ring", tvunget(ko, lambda: False)[0], "github")
    M.hent = lambda *a, **k: (_ for _ in ()).throw(AssertionError("skal ikke spørre"))
    om = {**ko, "run_attempt": 2}
    sjekk("automatisk start om igjen: maskinen velges på nytt, MacBooken er mulig", tvunget(om, lambda: False), None)
    sjekk("start om igjen, kalenderen kan ikke leses: GitHub", tvunget(om, lambda: None)[0], "github")
    sjekk("start om igjen, Tor er i møte: GitHub", tvunget(om, lambda: True)[0], "github")
    sjekk("push startet om igjen av bot: fritt valg", tvunget({**om, "event": "push", "head_commit": {"message": "x"}}, lambda: False), None)
    sjekk("push startet om igjen regnes ikke som flytting", startet_av_bot({**om, "event": "push"}), False)
    sjekk("vanlig push, Tor er i møte: GitHub", tvunget({"head_commit": {"message": "x"}, "event": "push"}, lambda: True)[0], "github")
    sjekk("vanlig push, ikke møte: fritt valg", tvunget({"head_commit": {"message": "x"}, "event": "push"}, lambda: False), None)
    sjekk("vanlig push, kalenderen kan ikke leses: fritt valg som før", tvunget({"head_commit": {"message": "x"}, "event": "push"}, lambda: None), None)
    sjekk("[bare-mac] låser til Macen", tvunget({"head_commit": {"message": "x [bare-mac]"}, "event": "push"}, lambda: 1 / 0)[0], "mac")
    sjekk("[ikke-mac] går foran alt", tvunget({"head_commit": {"message": "x [ikke-mac]"}, "event": "push"}, lambda: 1 / 0)[0], "github")
    os.environ.pop("ACTIONS_ID_TOKEN_REQUEST_URL", None)
    sjekk("uten GitHubs bevis (prøvebygg): kalenderen leses ikke", i_mote(), None)
    M.BARE_MACBOOK = bryter
    print("\nSelvtest: " + ("ALT OK" if not feil else f"{len(feil)} FEIL"))
    return 1 if feil else 0


if __name__ == "__main__":
    sys.exit(selvtest() if "--selvtest" in sys.argv else main())
