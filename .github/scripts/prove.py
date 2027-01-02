#!/usr/bin/env python3
"""Prøvebygg før push til main (Tor 18.12.2026). Kjør i repoet etter at endringen er committet:

    python3 .github/scripts/prove.py

1. Pusher HEAD til grenen prove/<commit> (workflowen provebygg.yml kompilerer iPhone- og Mac-appene endringen
   berører, uten signering og TestFlight, og sletter grenen etterpå).
2. Venter på svaret – dette ER lov her: prøvebygget tar 1–3 minutter og er hele poenget (raske feil). Høyst 25 min
   (22.12.2026: 12 min holdt ikke når mange prøvebygg sto i kø på Macen). Annen grense: --vent <minutter>.
   Ble ventingen avbrutt (verktøyet ditt stopper etter 10 min): python3 .github/scripts/prove.py --svar  leser svaret for
   samme commit uten å starte et nytt prøvebygg.
3. Skriver ut hver app: ✓ kompilerer, eller ✗ med kompilatorfeilene (fil:linje). Avslutter med 0 (grønt / ingen
   Apple-apper berørt), 1 (RØDT: en app kompilerer ikke – rett og kjør igjen) eller 2 (IKKE RØDT, men ikke noe svar: sto i kø,
   ble avbrutt av kø/tidsgrense, eller ikke ferdig innen tiden – kjør --svar om noen minutter, eller push til main som før).
   Avbrutt og tidsavbrutt er aldri «rødt»: bare et steg som faktisk feilet, teller som feil.
Grønt: push til main som vanlig (git push origin HEAD:main). Repoet er offentlig, så lesing trenger ingen nøkkel.
"""
import json, os, re, subprocess, sys, time, urllib.error, urllib.request
sys.path.insert(0, __import__("os").path.dirname(__import__("os").path.abspath(__file__)))
import tegnsett  # noqa: E402,F401 – UTF-8 også på Windows-PC-en (26.12.2026)

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import byggevakt
REPO = "torsparhell/kal-pdabl66y"
MAKS = 25 * 60
IKKE_SVAR = ("cancelled", "timed_out", "skipped", "stale", "startup_failure", None)   # ikke grønt, men heller ikke en kompileringsfeil


_husket = {}


def api(sti):
    """Uendrede svar hentes med ETag, så ventingen ikke bruker opp Tors API-grense (22.12.2026)."""
    def hent(med_nokkel):
        req = urllib.request.Request(f"https://api.github.com/repos/{REPO}{sti}")
        # Innlogget når maskinen har en nøkkel (GH_TOKEN eller «gh auth token»), så mange oppslag ikke går tomme (25.12.2026)
        if med_nokkel:
            req.add_unredirected_header("Authorization", "Bearer " + byggevakt.token())
        if sti in _husket:
            req.add_header("If-None-Match", _husket[sti][0])
        try:
            with urllib.request.urlopen(req, timeout=20) as r:
                svar = json.load(r)
                if r.headers.get("ETag"):
                    _husket[sti] = (r.headers["ETag"], svar)
                return svar
        except urllib.error.HTTPError as e:
            if e.code == 304 and sti in _husket:
                return _husket[sti][1]
            raise
    if byggevakt.token() and not _avvist:
        try:
            return hent(True)
        except urllib.error.HTTPError as e:
            if e.code not in (401, 403):
                raise
            # Utløpt innlogging (26.12.2026, funn gj-oppsett-prove-ugyldig-nokkel): før ble hvert oppslag avvist i 25 minutter, og
            # send.py pushet uprøvd kode. Repoet er offentlig, så resten leses uten nøkkel, slik bygg-status.py gjør.
            _avvist.append(sti)
            print("(GitHub avviste nøkkelen på maskinen – leser uten. Logg inn på nytt med: gh auth login)", flush=True)
    return hent(False)


_avvist = []


def fra_forrige(nye, forrige):
    """Flyttet prøvebygg (mac-vakt.py): (jobbene som alt var grønne i den forrige kjøringen, navnene som verken ble grønne der eller
    er med i den nye). De siste har ingen prøvd – de skal aldri bli borte uten et ord (26.12.2026, funn
    gj-oppsett-provebygg-flytt-mister-android: Android ble ikke med på flyttingen, og svaret ble likevel grønt)."""
    har = {j["name"] for j in nye}
    gamle = [j for j in forrige if j["name"].startswith("kompiler ") and j["name"] not in har]
    return ([j for j in gamle if j.get("conclusion") == "success"],
            sorted({j["name"].replace("kompiler ", "") for j in gamle if j.get("conclusion") not in ("success", "skipped")}))


def uten_skip_ci(sha):
    """[skip ci] i øverste commit stopper også prøvebygget (22.12.2026: ventet i ti minutter på en kjøring som aldri kom).
    Da prøves en kopi av commiten uten merket. Samme innhold, foreldre og tider gir samme kopi hver gang, så --svar finner den."""
    def g(*a, **k):
        return subprocess.run(["git", *a], capture_output=True, text=True, check=True, **k).stdout
    melding = g("log", "-1", "--format=%B", sha)
    ny = re.sub(r"\[(skip ci|ci skip|no ci|skip actions|actions skip)\]", "", melding, flags=re.I)
    if ny == melding:
        return sha
    an, ae, ad, cn, ce, cd = g("log", "-1", "--format=%an%n%ae%n%aI%n%cn%n%ce%n%cI", sha).splitlines()
    foreldre = [x for f in g("log", "-1", "--format=%P", sha).split() for x in ("-p", f)]
    return g("commit-tree", sha + "^{tree}", *foreldre, input=ny, env={**os.environ, "GIT_AUTHOR_NAME": an, "GIT_AUTHOR_EMAIL": ae,
             "GIT_AUTHOR_DATE": ad, "GIT_COMMITTER_NAME": cn, "GIT_COMMITTER_EMAIL": ce, "GIT_COMMITTER_DATE": cd}).strip()


MOTE = """⏸ TOR SITTER I MØTE NÅ – ingenting er kompilert, og ingenting skal pushes ennå (Tor 2.1.2027).
→ Spør Tor: «Du sitter i møte. Skal jeg bygge på MacBooken nå (kan bråke), vente til møtet er slutt, eller bygge hos GitHub denne ene gangen?»
→ Kjør så send.py på nytt med svaret hans: --mote macbook | --mote vent | --mote github"""


def i_mote(jobber):
    """Stoppet prøvebygget fordi Tor sitter i møte og ingen har spurt ham? (steget «Møte: spør Tor» i plan-jobben, provebygg.yml)"""
    return any(s["name"].startswith("Møte: spør Tor") and s.get("conclusion") == "success"
               for j in jobber if j["name"] == "plan" for s in j.get("steps") or [])


def selvtest():
    """Uten nett: python3 .github/scripts/prove.py --selvtest"""
    import io
    feil = []

    def sjekk(navn, fikk, ventet):
        print(f"{'✓' if fikk == ventet else '✗'} {navn}" + ("" if fikk == ventet else f": fikk {fikk}, ventet {ventet}"))
        feil.extend([navn] if fikk != ventet else [])
    j = lambda navn, k: {"name": navn, "conclusion": k}
    forrige = [j("plan", "success"), j("kompiler brev-ios", "success"), j("kompiler brev-mac", "cancelled"), j("kompiler handle-android", "cancelled"),
               j("kompiler ${{ matrix.app.app }}", "skipped"), j("kompiler edge-tester", "success")]
    gronne, borte = fra_forrige([j("kompiler brev-mac", "success")], forrige)
    sjekk("flyttet: de grønne fra forrige kjøring blir med", [x["name"] for x in gronne], ["kompiler brev-ios", "kompiler edge-tester"])
    sjekk("flyttet: Android som ble avbrutt og ikke er med videre, meldes", borte, ["handle-android"])
    sjekk("flyttet: alt som gjensto er med i den nye kjøringen", fra_forrige([j("kompiler brev-mac", "success"), j("kompiler handle-android", "success")], forrige)[1], [])
    ekte, ekte_token, sett = urllib.request.urlopen, byggevakt._token, []

    def aapne(req, timeout=0):
        sett.append(req.get_header("Authorization"))
        if req.get_header("Authorization"):
            raise urllib.error.HTTPError(req.full_url, 401, "Bad credentials", {}, io.BytesIO(b""))
        svar = io.BytesIO(b'{"workflow_runs": []}')
        svar.headers = {}
        return svar
    try:
        byggevakt._token, urllib.request.urlopen = "oppdiktet", aapne
        try:
            forste = api("/a")
        except urllib.error.HTTPError as e:
            forste = f"HTTP {e.code}"
        sjekk("utløpt nøkkel: svaret hentes uten nøkkel", forste, {"workflow_runs": []})
        api("/b")
        sjekk("utløpt nøkkel: prøves bare én gang", sett, ["Bearer oppdiktet", None, None])
    finally:
        urllib.request.urlopen, byggevakt._token = ekte, ekte_token
        _avvist.clear()
    P = lambda k: [{"name": "plan", "steps": [{"name": "Velg Mac eller GitHub", "conclusion": "success"}, {"name": "Møte: spør Tor", "conclusion": k}]}]
    sjekk("Tor i møte og ikke spurt: prøvebygget stopper og chatten spør", i_mote(P("success")), True)
    sjekk("ikke møte (steget hoppet over): går som før", i_mote(P("skipped")), False)
    print("\nSelvtest: " + ("ALT OK" if not feil else f"{len(feil)} FEIL"))
    return 1 if feil else 0


def main():
    global MAKS
    argv = sys.argv[1:]
    if "--selvtest" in argv:   # før noe pushes
        sys.exit(selvtest())
    if "--vent" in argv:
        MAKS = int(float(argv[argv.index("--vent") + 1]) * 60)
    bare_svar = "--svar" in argv
    sha = uten_skip_ci(subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip())
    gren = "prove/" + sha[:10]
    p = subprocess.CompletedProcess([], 0) if bare_svar else subprocess.run(["git", "-c", "push.negotiate=true", "push", "-q", "-f", "origin", f"{sha}:refs/heads/{gren}"],
                       capture_output=True, text=True)
    if p.returncode != 0:
        print("Fikk ikke pushet prøvegrenen:", (p.stderr or p.stdout).strip()[-400:])
        print("→ Prøv én gang til om 2 minutter; går det ikke, push til main som før.")
        sys.exit(2)
    print(f"Prøvebygg {'leses' if bare_svar else 'startet'}: {gren} ({sha[:7]}). Venter på svaret (høyst {MAKS // 60} min).", flush=True)
    start = time.time()
    run = None
    sist_sagt = 0
    while time.time() - start < MAKS:
        time.sleep(3 if bare_svar and run is None else 20)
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
        if time.time() - sist_sagt > 170:   # si fra hvert tredje minutt om det står i kø eller kompilerer
            sist_sagt = time.time()
            print(f"  {round((time.time() - start) / 60)} min: " + ("står i kø (venter på en ledig maskin)" if run["status"] in
                  ("queued", "waiting", "pending", "requested") else "kjører"), flush=True)
    if not run or run["status"] != "completed":
        ko = bool(run) and run["status"] in ("queued", "waiting", "pending", "requested")
        hvor = "STÅR FORTSATT I KØ" if ko else "IKKE FERDIG" if run else "IKKE STARTET (GitHub har ikke laget kjøringen)"
        print(f"{hvor} etter {round((time.time() - start) / 60)} min – ikke rødt, bare ikke noe svar ennå (mange prøvebygg samtidig, eller Macen er opptatt).\n"
              "→ Les svaret om noen minutter uten å starte på nytt: python3 .github/scripts/prove.py --svar\n"
              "  Eller push til main som før; det vanlige bygget kompilerer også.")
        sys.exit(2)
    jobber = api(f"/actions/runs/{run['id']}/jobs?per_page=100")["jobs"]
    if i_mote(jobber):
        print(MOTE)
        sys.exit(3)
    # Berører endringen ingen Apple-app, hopper GitHub over kompileringen og viser jobben med malnavnet
    # («kompiler ${{ matrix.app.app }}», conclusion skipped). Det er ikke en feil (22.12.2026: prove.py meldte rødt og «ikke push»).
    komp = [j for j in jobber if j["name"].startswith("kompiler") and j.get("conclusion") != "skipped"]
    borte = []
    minutter = round((time.time() - start) / 60, 1)
    if komp and run.get("event") == "workflow_dispatch":
        # Flyttet til en annen maskin (mac-vakt.py): appene som alt var grønne, står i den forrige kjøringen
        for r in runs[1:]:
            gronne, borte = fra_forrige(komp, api(f"/actions/runs/{r['id']}/jobs?per_page=100")["jobs"])
            komp += gronne
            break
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
    uten_svar = list(borte)
    for navn in borte:
        print(f"– {navn}: ble avbrutt da prøvebygget ble flyttet til en annen maskin, og er ikke prøvd – ikke en feil i koden")
    for j in komp:
        navn = j["name"].replace("kompiler ", "")
        maskin = j.get("runner_name") or "?"
        if j.get("conclusion") == "success":
            print(f"✓ {navn} kompilerer ({maskin})")
            continue
        steg = [s["name"] for s in j.get("steps", []) if s.get("conclusion") == "failure"]
        if j.get("conclusion") in IKKE_SVAR and not steg:
            # Avbrutt av kø, av et nyere prøvebygg eller av tidsgrensa – ingenting feilet i koden
            hva = {"cancelled": "avbrutt (kø, eller et nyere prøvebygg tok over)", "timed_out": "stoppet av tidsgrensa (ventet for lenge)"}
            print(f"– {navn}: {hva.get(j.get('conclusion'), 'ikke kjørt')} – ikke en feil i koden ({maskin})")
            uten_svar.append(navn)
            continue
        feil = True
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
        print("→ RØDT. Rett feilene, commit, og kjør prove.py igjen. Ikke push til main før det er grønt.")
        sys.exit(1)
    if uten_svar:
        print(f"→ IKKE RØDT, men {len(uten_svar)} app(er) fikk ikke svar: {', '.join(uten_svar)}. Kjør prove.py én gang til når køen er kortere,\n"
              "  eller push til main som før; det vanlige bygget kompilerer også.")
        sys.exit(2)
    print("→ Grønt: push til main (git pull --rebase origin main && git push origin HEAD:main).")
    sys.exit(0)


if __name__ == "__main__":
    main()
