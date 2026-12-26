#!/usr/bin/env python3
"""Opplastingssperren: holder oss under Apples dagstak for TestFlight (Tor 22.12.2026).

Apple stopper HELE kontoen i et døgn ved ca. 150 opplastinger siste 24 timer (7.12, 12.12 og 22.12.2026). Reglene:
  * Vanlige dager: hver push laster opp med en gang.
  * Samling (bryteren under, eller av seg selv over 80 siste døgn): høyst én opplasting per utgave per time, nyeste kode vinner.
  * Over 110: bare det Tor har bestilt eller som haster: [bestilt] eller [haster] i commit-meldingen, eller startet for hånd.
  * Sier Apple stopp: ingen andre prøver. Køen prøver ÉN utgave igjen hver time, og sender resten når den går gjennom.
Koden kompileres alltid. Feiler sperren selv, lastes det opp som før.

I en chat:
  python3 .github/scripts/opplasting.py status              tallene: brukt siste døgn, samling, Apple, kø
  python3 .github/scripts/opplasting.py samling på [timer]  slår på samling (av seg selv etter 24 timer)
  python3 .github/scripts/opplasting.py samling av
  python3 .github/scripts/opplasting.py --selvtest          oppdiktede kjøringer, uten nett

I workflowene: «port» (før opplastingen), «svar <logg> <kode>» (etter den) og «ko» (opplasting-ko.yml).

Hvor tallene står: hver kjøring legger igjen en liten kvittering (artefakt) hos GitHub: apple-opplastet--<utgave>,
apple-stoppet-- (Apple sa nei), apple-ko-- (venter på Apple) eller apple-samles-- (venter på samlingen).
Alt regnes ut fra dem. Bryteren er fila .github/samling.json på main (når den går ut). Ingen database og ingen egne nøkler.
"""
import base64, datetime as dt, json, os, re, subprocess, sys, tempfile, time, urllib.error, urllib.request
sys.path.insert(0, __import__("os").path.dirname(__import__("os").path.abspath(__file__)))
import tegnsett  # noqa: E402,F401 – UTF-8 også på Windows-PC-en (26.12.2026)

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import workflow_stier

REPO = "torsparhell/kal-pdabl66y"
SAMLE_OVER, BARE_BESTILT_OVER, APPLES_TAK = 80, 110, 150
TIME = dt.timedelta(hours=1)
DOGN = dt.timedelta(hours=24)
MAKS_FEIL = 2          # så mange bygg på rad uten opplasting (røde, eller grønne uten kvittering) før køen lar utgaven ligge
KO_WF = "opplasting-ko.yml"
BRYTER = ".github/samling.json"
MERKE = re.compile(r"\[(haster|bestilt)\]", re.I)
VENTER = ("stoppet", "ko", "samles")
# Opplastinger før kvitteringene fantes, per time (UTC), talt i byggenes logger. Virker bare det første døgnet
# (kan slettes etter 23.12.2026).
FOR_KVITTERING = {
    "2026-12-21T09": 6, "2026-12-21T10": 1, "2026-12-21T11": 7, "2026-12-21T12": 2, "2026-12-21T13": 22,
    "2026-12-21T14": 12, "2026-12-21T15": 13, "2026-12-21T16": 1, "2026-12-21T17": 3, "2026-12-21T18": 2,
    "2026-12-21T19": 2, "2026-12-21T21": 10, "2026-12-21T22": 10, "2026-12-21T23": 17, "2026-12-22T02": 5,
    "2026-12-22T03": 9, "2026-12-22T04": 3, "2026-12-22T05": 2, "2026-12-22T06": 23,
}
UTC = dt.timezone.utc


def naa():
    return dt.datetime.now(UTC)


def tid(s):
    return dt.datetime.fromisoformat(s.replace("Z", "+00:00"))


def kl(t):
    try:
        from zoneinfo import ZoneInfo
        t = t.astimezone(ZoneInfo("Europe/Oslo"))
    except Exception:  # noqa: BLE001
        t = t.astimezone()
    return t.strftime("%d.%m kl. %H:%M")


def api(sti, metode="GET", data=None):
    h = {"Accept": "application/vnd.github+json", "User-Agent": "opplasting"}
    i_jobb = bool(os.environ.get("GITHUB_ACTIONS") and os.environ.get("GH_TOKEN"))
    if i_jobb:
        h["Authorization"] = "Bearer " + os.environ["GH_TOKEN"]
    elif metode == "GET":
        # Fra en chat: LESING går innlogget når maskinen har en nøkkel, ellers stopper GitHub «status» med 403 etter 60 oppslag
        # i timen (26.12.2026, funn gj-oppsett-opplasting-status-403). Alt som endrer noe, går fortsatt bare fra jobbene.
        import byggevakt
        if byggevakt.token():
            h["Authorization"] = "Bearer " + byggevakt.token()

    def hent(hoder):
        req = urllib.request.Request(f"https://api.github.com/repos/{REPO}{sti}", method=metode, headers=hoder,
                                     data=json.dumps(data).encode() if data is not None else None)
        with urllib.request.urlopen(req, timeout=20) as r:
            return r.read()
    try:
        svar = hent(h)
    except urllib.error.HTTPError as e:
        if i_jobb or "Authorization" not in h or e.code not in (401, 403):
            raise
        svar = hent({k: v for k, v in h.items() if k != "Authorization"})   # utløpt nøkkel: repoet er offentlig
    return json.loads(svar) if svar else None


# --- Tilstanden: kvitteringer og bryter --------------------------------------------------------------

class Tilstand:
    """hendelser: [(tid, type, utgave)] der type er opplastet, stoppet, ko eller samles. samling_til: tid eller None."""

    def __init__(self, hendelser, samling_til=None, na=None):
        self.na = na or naa()
        self.h = sorted(hendelser, key=lambda x: x[0])
        self.samling_til = samling_til if samling_til and samling_til > self.na else None

    def brukt(self):
        return sum(1 for t, k, _ in self.h if k == "opplastet" and self.na - t < DOGN)

    def sist_opp(self, app):
        return max((t for t, k, a in self.h if k == "opplastet" and a == app), default=None)

    def apple_stopp(self):
        """Når Apple sist sa stopp, hvis ingen opplasting har gått gjennom etterpå."""
        s = max((t for t, k, _ in self.h if k == "stoppet"), default=None)
        if s and not any(k == "opplastet" and t > s for t, k, _ in self.h):
            return s
        return None

    def venter(self, app):
        """[(tid, type)] for utgaven siden den sist ble lastet opp. Tom liste = ingenting venter."""
        sist = self.sist_opp(app)
        return [(t, k) for t, k, a in self.h if a == app and k in VENTER and (sist is None or t > sist)]

    def ko(self):
        """Utgavene som venter, den som har ventet lengst først."""
        apper = {a for _, k, a in self.h if k in VENTER}
        return sorted((a for a in apper if self.venter(a)), key=lambda a: self.venter(a)[0][0])

    def samler(self, ekstra=0):
        return bool(self.samling_til) or self.brukt() + ekstra > SAMLE_OVER


def vurder(s, app, bestilt, ekstra=0):
    """Kan utgaven lastes opp nå? Gir ("", "") eller (kvittering, forklaring). Samme regel i porten og i køen."""
    stopp = s.apple_stopp()
    if stopp:
        if s.na - stopp < TIME:
            return "ko", (f"Venter på Apple: dagstaket er nådd (sist {kl(stopp)}). Koden er kompilert og i orden. "
                          "Køen prøver én utgave igjen hver time og sender nyeste kode når Apple åpner.")
        return "", ""            # en time siden sist: denne er prøven
    brukt = s.brukt() + ekstra
    # Det Apple stoppet, var alt sluppet fram. Det sendes når Apple åpner, uansett tallet.
    if brukt > BARE_BESTILT_OVER and not bestilt and not any(k in ("stoppet", "ko") for _, k in s.venter(app)):
        return "samles", (f"Venter: {brukt} opplastinger siste døgn (Apple stopper ved ca. {APPLES_TAK}). Over {BARE_BESTILT_OVER} "
                          "slipper bare det som er bestilt eller haster, gjennom. Køen sender nyeste kode når tallet synker.")
    sist = s.sist_opp(app)
    if s.samler(ekstra) and not bestilt and sist and s.na - sist < TIME:
        return "samles", (f"Samles: høyst én opplasting per utgave per time nå ({brukt} siste døgn). "
                          f"Køen sender nyeste kode etter {kl(sist + TIME)}.")
    return "", ""


def merket_i_commits(app, runs, sist_opp, na, hent_api=None):
    """Står [bestilt]/[haster] i en av de andre commitene som ikke er lastet opp? Kjøringene viser bare den siste commiten
    i hver push (funn 25.12.2026). Bare commits som rører appens egne stier teller. Feiler aldri: da svarer den nei."""
    try:
        hent_api = hent_api or api
        runs = sorted(runs, key=lambda r: r["created_at"])
        if not runs:
            return False
        hode = runs[-1]["head_sha"]
        # Fra det som sist ble lastet opp; uten en slik kjøring, høyst et døgn tilbake
        for_opp = [r for r in runs if sist_opp and tid(r["created_at"]) < sist_opp and r.get("conclusion") == "success"]
        if for_opp:
            commits = hent_api(f"/compare/{for_opp[-1]['head_sha']}...{hode}").get("commits") or []
        else:
            fra = (sist_opp or na - DOGN).strftime("%Y-%m-%dT%H:%M:%SZ")
            commits = hent_api(f"/commits?sha={hode}&since={fra}&per_page=100")
        merkede = [c["sha"] for c in commits if MERKE.search(c["commit"]["message"])]
        if not merkede:
            return False
        with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "workflows", f"{app}.yml"), encoding="utf-8") as f:
            stier = workflow_stier.stier_i_tekst(f.read())
        return any(workflow_stier.treffer([x["filename"] for x in hent_api(f"/commits/{sha}").get("files") or []], stier)
                   for sha in merkede[-20:])
    except Exception as e:  # noqa: BLE001
        print(f"Fikk ikke lest commitene ({type(e).__name__}) – ser bare på kjøringene.")
        return False


def er_bestilt(runs, sist_opp, na):
    """Har Tor bestilt noe av det som ligger i utgaven og ikke er lastet opp? Ser på alle kjøringene siden sist, så
    merket overlever at Mac-vakta, køen eller en ny push starter bygget på nytt."""
    fra = max(sist_opp or na - DOGN, na - 3 * DOGN)
    for r in runs:
        if tid(r["created_at"]) < fra:
            continue
        hvem = (r.get("triggering_actor") or {}).get("login")
        if r.get("event") == "workflow_dispatch" and hvem != "github-actions[bot]":
            return True
        if MERKE.search((r.get("head_commit") or {}).get("message") or ""):
            return True
    return False


def hent():
    na, hendelser = naa(), []
    for side in range(1, 11):
        biter = api(f"/actions/artifacts?per_page=100&page={side}")["artifacts"]
        for a in biter:
            m = re.match(r"apple-(opplastet|stoppet|ko|samles)--(.+)$", a["name"])
            gren = (a.get("workflow_run") or {}).get("head_branch")
            if m and gren == "main":
                hendelser.append((tid(a["created_at"]), m.group(1), m.group(2)))
            elif m and m.group(1) == "opplastet":   # fra en annen gren: teller hos Apple, men køen sender bare main
                hendelser.append((tid(a["created_at"]), "opplastet", f"{m.group(2)} ({gren})"))
        if len(biter) < 100 or na - tid(biter[-1]["created_at"]) > 3 * DOGN:
            break
    for t, n in FOR_KVITTERING.items():
        hendelser += [(tid(t + ":30:00Z"), "opplastet", "(før kvitteringene)")] * n
    return Tilstand(hendelser, bryter(), na)


def bryter():
    """Når samlingen går ut, eller None. Leser fila på main nå, ikke den i kopien bygget hentet."""
    try:
        return utlop(base64.b64decode(api(f"/contents/{BRYTER}?ref=main")["content"]).decode())
    except urllib.error.HTTPError as e:
        if e.code == 404:
            return None
        raise


def utlop(tekst):
    til = json.loads(tekst).get("til")
    return tid(til) if til else None


def kjoringer(app, gren="main"):
    return api(f"/actions/workflows/{app}.yml/runs?branch={gren}&per_page=40")["workflow_runs"]


# --- I workflowene --------------------------------------------------------------------------------------

def utgave():
    return os.environ["GITHUB_WORKFLOW_REF"].split("@")[0].rsplit("/", 1)[1][:-4]


def ut(**verdier):
    with open(os.environ.get("GITHUB_OUTPUT", "/dev/null"), "a") as f:
        for k, v in verdier.items():
            f.write(f"{k}={v}\n")


def meld(tekst, niva="notice"):
    print(f"::{niva} title=Opplasting::{tekst}")
    with open(os.environ.get("GITHUB_STEP_SUMMARY", "/dev/null"), "a", encoding="utf-8") as f:
        f.write(f"### {tekst}\n")


def kvittering(navn, app, tekst):
    """Fila i artefakten. Navnet på artefakten er det som telles."""
    with open(os.path.join(os.environ.get("RUNNER_TEMP", "/tmp"), "opplasting.txt"), "w", encoding="utf-8") as f:
        f.write(f"{app} bygg {os.environ.get('GITHUB_RUN_NUMBER', '?')}: {tekst}\n")
    ut(merke=f"apple-{navn}--{app}")


def vekk_koen():
    """Starter køen hvis den ikke går. Lykkes det ikke, tar den faste kjøringen av opplasting-ko.yml det."""
    try:
        runs = api(f"/actions/workflows/{KO_WF}/runs?per_page=5")["workflow_runs"]
        if not any(r["status"] != "completed" for r in runs):
            api(f"/actions/workflows/{KO_WF}/dispatches", "POST", {"ref": "main"})
            print("Startet opplastingskøen.")
    except Exception as e:  # noqa: BLE001
        print(f"Fikk ikke startet køen nå ({e}) – den faste kjøringen tar det.")


def port():
    try:
        app = utgave()
        s = hent()
        runs = kjoringer(app, os.environ.get("GITHUB_REF_NAME") or "main")
        if os.environ.get("GITHUB_RUN_ID"):      # denne kjøringen kan mangle i lista
            runs.append(api(f"/actions/runs/{os.environ['GITHUB_RUN_ID']}"))
        bestilt = er_bestilt(runs, s.sist_opp(app), s.na) or merket_i_commits(app, runs, s.sist_opp(app), s.na)
        navn, tekst = vurder(s, app, bestilt)
        print(linje(s) + (" · denne er bestilt/haster" if bestilt else ""))
    except Exception as e:  # noqa: BLE001
        print(f"::warning title=Opplasting::Opplastingssperren virket ikke ({type(e).__name__}: {e}) – laster opp som vanlig.")
        return 0
    if navn:
        meld(tekst)
        kvittering(navn, app, tekst)
        ut(vent=navn)
        vekk_koen()
    return 0


APPLE_STOPP = re.compile(r"upload limit (for your account )?(has been )?reached|daily upload limit", re.I)


def svar(logg, kode):
    """Etter xcodebuild: 0 = lastet opp. Er feilen Apples dagstak, blir kjøringen grønn og utgaven lagt i kø. Ellers samme feil videre."""
    try:
        app = utgave()
        if kode == 0:
            print("Lastet opp.")
            meld(f"Byggnummer {os.environ.get('GITHUB_RUN_NUMBER', '?')} er sendt til TestFlight. "
                 "Det tar vanligvis 5–20 minutter før det dukker opp i TestFlight-appen.")
            kvittering("opplastet", app, "sendt til TestFlight")
            return 0
        with open(logg, encoding="utf-8", errors="replace") as f:
            if not APPLE_STOPP.search(f.read()):
                return kode
        tekst = ("Venter på Apple: Apple sa stopp (dagstaket for opplastinger). Koden er kompilert og i orden. "
                 "Utgaven ligger i kø, og køen prøver igjen om en time. Ikke start den på nytt.")
        meld(tekst, "warning")
        kvittering("stoppet", app, tekst)
        vekk_koen()
        return 0
    except Exception as e:  # noqa: BLE001
        print(f"::warning title=Opplasting::Kvitteringen feilet ({type(e).__name__}: {e})")
        return kode


# --- Køen --------------------------------------------------------------------------------------------------

def neste(s, runs, merket=None):
    """Hva køen skal starte nå. runs: {utgave: kjøringene}. Gir (starter, igjen, oppgitt).
    igjen: utgaver som fortsatt skal følges. oppgitt: MAKS_FEIL bygg på rad uten opplasting etter at de ble lagt i kø."""
    igjen, oppgitt, aktive, bestilt = [], [], [], {}
    for app in s.ko():
        sist = s.venter(app)[-1][0]
        rr = runs.get(app, [])
        if any(r["status"] != "completed" for r in rr):
            aktive.append(app)
            igjen.append(app)
        elif sum(1 for r in rr if r.get("conclusion") not in ("cancelled", "skipped") and not r.get("uten_maskin")
                 and tid(r["created_at"]) > sist) >= MAKS_FEIL:
            oppgitt.append(app)
        else:
            igjen.append(app)
            bestilt[app] = er_bestilt(rr, s.sist_opp(app), s.na) or bool(merket and merket(app, rr, s.sist_opp(app)))
    klare = sorted(bestilt, key=lambda a: not bestilt[a])     # bestilt først, ellers den som har ventet lengst
    if s.apple_stopp():
        # Prøv én. Går et bygg av en ventende utgave alt, er det prøven.
        starter = [a for a in klare if not vurder(s, a, bestilt[a])[0]][:1] if not aktive else []
        return starter, igjen, oppgitt
    starter = []
    for a in klare:
        if not vurder(s, a, bestilt[a], ekstra=len(aktive) + len(starter))[0]:
            starter.append(a)
    return starter, igjen, oppgitt


def ko():
    """Går så lenge noe venter (høyst 5,5 timer, så avløser den seg selv). Sover mellom hver runde på en gratis GitHub-maskin."""
    slutt, feil = time.time() + 5.5 * 3600, 0
    while True:
        try:
            s = hent()
            runs = {a: kjoringer(a) for a in s.ko()}
            import importlib
            bygg_igjen = importlib.import_module("bygg-igjen")
            for a, rr in runs.items():      # bygg GitHub ga opp uten maskin, er ikke feil i koden
                for r in [x for x in rr if x.get("conclusion") == "failure"][:MAKS_FEIL + 2]:
                    r["uten_maskin"] = bygg_igjen.sjekk_run(r)
            starter, igjen, oppgitt = neste(s, runs, lambda a, rr, sist: merket_i_commits(a, rr, sist, s.na))
            print(f"{kl(s.na)}: {linje(s)}", flush=True)
            for a in oppgitt:
                print(f"::warning title=Opplasting::{a}: {MAKS_FEIL} bygg på rad uten opplasting – køen lar den ligge. Se bygg-status.py {a}.")
            for a in starter:
                api(f"/actions/workflows/{a}.yml/dispatches", "POST", {"ref": "main"})
                print(f"  startet {a}", flush=True)
            feil = 0
            if not igjen:
                print("Ingenting venter – køen er ferdig.")
                return 0
        except Exception as e:  # noqa: BLE001
            feil += 1
            print(f"::warning title=Opplasting::Køen fikk ikke svar ({type(e).__name__}: {e})", flush=True)
            if feil >= 6:
                return 0         # den faste kjøringen prøver igjen
        if time.time() > slutt:
            api(f"/actions/workflows/{KO_WF}/dispatches", "POST", {"ref": "main"})
            return 0
        time.sleep(600)


# --- I en chat --------------------------------------------------------------------------------------------

def linje(s):
    stopp = s.apple_stopp()
    samling = (f"på til {kl(s.samling_til)}" if s.samling_til else
               f"på av seg selv (over {SAMLE_OVER})" if s.samler() else "av")
    return (f"Opplastinger siste døgn: {s.brukt()} av ca. {APPLES_TAK} · samling: {samling} · "
            f"Apple: {'STOPP siden ' + kl(stopp) if stopp else 'åpent'} · venter: {', '.join(s.ko()) or 'ingen'}")


def status_linje():
    """For for_push.py og bygg-status.py. Feiler aldri."""
    try:
        return linje(hent())
    except Exception as e:  # noqa: BLE001
        return f"Opplastinger siste døgn: fikk ikke lest tallet ({type(e).__name__})"


def samling(argv):
    """Endrer bare bryterfila, rett på siste main og uten å røre arbeidskopien din."""
    if not argv or argv[0] not in ("på", "paa", "av"):
        sys.exit("Bruk: opplasting.py samling på [timer] | samling av")
    pa = argv[0] != "av"
    til = naa().replace(second=0, microsecond=0) + dt.timedelta(hours=min(24.0, float(argv[1]) if len(argv) > 1 else 24.0))
    innhold = json.dumps({"til": til.isoformat().replace("+00:00", "Z") if pa else None}) + "\n"
    svar_ = f"Samling er PÅ til {kl(til)} (slår seg av selv)." if pa else "Samling er AV."
    for _ in range(4):        # noen andre kan pushe imens
        with tempfile.TemporaryDirectory() as mappe:
            def git(*a, inn=None):
                p = subprocess.run(["git", *a], capture_output=True, text=True, input=inn,
                                   env={**os.environ, "GIT_INDEX_FILE": os.path.join(mappe, "indeks")})
                if p.returncode:
                    raise RuntimeError((p.stderr or p.stdout).strip()[-300:])
                return p.stdout.strip()
            try:
                git("fetch", "-q", "origin", "main")
                topp = git("rev-parse", "FETCH_HEAD")
                git("read-tree", topp)
                git("update-index", "--add", "--cacheinfo", f"100644,{git('hash-object', '-w', '--stdin', inn=innhold)},{BRYTER}")
                tre = git("write-tree")
                if tre == git("rev-parse", topp + "^{tree}"):
                    print(svar_)
                    return 0
                ny = git("commit-tree", tre, "-p", topp, "-m", f"Bygg: samling av opplastinger {'på' if pa else 'av'} [skip ci]")
                git("push", "-q", "origin", f"{ny}:refs/heads/main")
                print(svar_)
                return 0
            except RuntimeError as e:
                feil = e
        time.sleep(3)
    sys.exit(f"Bryteren ble IKKE endret: {feil}")


# --- Selvtest ----------------------------------------------------------------------------------------------

def selvtest():
    na = dt.datetime(2026, 12, 22, 12, 0, tzinfo=UTC)
    m = lambda minutter: na - dt.timedelta(minutes=minutter)
    feil = []

    def sjekk(navn, fikk, ventet):
        print(f"{'✓' if fikk == ventet else '✗'} {navn}" + ("" if fikk == ventet else f": fikk {fikk}, ventet {ventet}"))
        if fikk != ventet:
            feil.append(navn)

    def st(n=0, *h, samling=None):
        return Tilstand([(m(300 + i), "opplastet", f"app{i % 17}") for i in range(n)] + list(h), samling, na)

    def run(minutter, event="push", hvem="torsparhell", status="completed", konkl="success", tekst="Brev"):
        return {"created_at": m(minutter).isoformat().replace("+00:00", "Z"), "event": event, "status": status, "conclusion": konkl,
                "triggering_actor": {"login": hvem}, "head_commit": {"message": tekst}}
    v = lambda s, app="brev-ios", b=False: vurder(s, app, b)[0]
    opp = lambda minutter, app="brev-ios": (m(minutter), "opplastet", app)
    pa = na + dt.timedelta(hours=5)

    print("— Vanlig dag")
    sjekk("to push på rad laster opp med en gang", v(st(20, opp(3))), "")
    sjekk("nøyaktig 80 er fortsatt vanlig dag", v(st(79, opp(3))), "")
    print("— Samling")
    sjekk("bryteren på, lastet opp for 20 min siden: samles", v(st(5, opp(20), samling=pa)), "samles")
    sjekk("bryteren på, over en time siden: laster opp", v(st(5, opp(61), samling=pa)), "")
    sjekk("bryteren på, en annen utgave ble nettopp lastet opp", v(st(5, opp(5, "brev-mac"), samling=pa)), "")
    sjekk("bestilt slipper gjennom samlingen", v(st(5, opp(20), samling=pa), b=True), "")
    sjekk("glemt bryter er av etter utløp", v(st(5, opp(20), samling=m(1))), "")
    sjekk("over 80: samling av seg selv", v(st(80, opp(20))), "samles")
    print("— Over 110")
    sjekk("ikke bestilt: venter", v(st(111)), "samles")
    sjekk("bestilt: laster opp", v(st(111), b=True), "")
    sjekk("nøyaktig 110: laster opp", v(st(110)), "")
    sjekk("opplastinger eldre enn et døgn telles ikke", Tilstand([(m(1441), "opplastet", "x"), (m(1439), "opplastet", "x")], None, na).brukt(), 1)
    print("— Apple sier stopp")
    stopp = (m(10), "stoppet", "brev-ios")
    sjekk("andre utgaver prøver ikke", v(st(150, stopp), "jobb-ios"), "ko")
    sjekk("heller ikke bestilte", v(st(150, stopp), "jobb-ios", True), "ko")
    sjekk("etter en time er neste bygg prøven", v(st(150, (m(61), "stoppet", "brev-ios")), "jobb-ios"), "")
    sjekk("gikk en gjennom, er det åpent igjen", st(150, stopp, opp(5, "brev-mac")).apple_stopp(), None)
    sjekk("det som ventet på Apple, sendes selv om tallet er over 110",
          v(st(130, stopp, (m(9), "ko", "jobb-ios"), opp(5)), "jobb-ios"), "")
    print("— Bestilt")
    sjekk("[haster] i en tidligere push, ny push oppå", er_bestilt([run(5), run(30, tekst="Brev: x [haster]")], m(60), na), True)
    sjekk("merket gjelder ikke etter at det er lastet opp", er_bestilt([run(5), run(90, tekst="x [bestilt]")], m(60), na), False)
    sjekk("startet for hånd, så flyttet av Mac-vakta",
          er_bestilt([run(5, "workflow_dispatch", "github-actions[bot]"), run(15, "workflow_dispatch", konkl="cancelled")], m(60), na), True)
    sjekk("startet av køen er ikke en bestilling", er_bestilt([run(5, "workflow_dispatch", "github-actions[bot]")], m(60), na), False)
    print("— Merke i en tidligere commit i samme push")
    def falsk(meldinger, filer):
        def f(sti):
            c = [{"sha": str(i), "commit": {"message": t}} for i, t in enumerate(meldinger)]
            if sti.startswith("/commits/"):
                return {"files": [{"filename": x} for x in filer]}
            return {"commits": c} if sti.startswith("/compare/") else c
        return f
    rr = [{**run(90, tekst="Brev: forrige"), "head_sha": "a"}, {**run(5, tekst="Brev: siste"), "head_sha": "c"}]
    midt = ["Brev: x [bestilt]", "Brev: siste"]
    sjekk("merket står i en annen commit enn den siste", merket_i_commits("brev-ios", rr, m(60), na, falsk(midt, ["brev-ios/Brev/A.swift"])), True)
    sjekk("merket hører til en annen app", merket_i_commits("brev-ios", rr, m(60), na, falsk(midt, ["loft-ios/Loft/A.swift"])), False)
    sjekk("uten tidligere opplasting", merket_i_commits("brev-ios", rr[1:], None, na, falsk(midt, ["brev-ios/Brev/A.swift"])), True)
    sjekk("ingen merker", merket_i_commits("brev-ios", rr, m(60), na, falsk(["a"], [])), False)
    print("— Køen")
    tre = [(m(70), "stoppet", "brev-ios"), (m(68), "ko", "brev-mac"), (m(66), "ko", "jobb-ios")]
    sjekk("etter en time: prøver én, den som ventet lengst", neste(st(150, *tre), {})[0], ["brev-ios"])
    sjekk("en bestilt utgave prøves først",
          neste(st(150, *tre), {"jobb-ios": [run(66, tekst="Jobb [bestilt]")]})[0], ["jobb-ios"])
    sjekk("prøven bygger alt: starter ikke flere", neste(st(150, *tre), {"brev-ios": [run(5, status="in_progress", konkl=None)]})[0], [])
    sjekk("under en time siden stopp: venter", neste(st(150, stopp, (m(9), "ko", "jobb-ios")), {})[:2], ([], ["brev-ios", "jobb-ios"]))
    sjekk("prøven gikk gjennom: resten sendes", neste(st(130, *tre, opp(2)), {})[0], ["brev-mac", "jobb-ios"])
    sjekk("ett rødt bygg: prøver igjen", neste(st(5, *tre, opp(2)), {"jobb-ios": [run(20, konkl="failure")]})[0], ["brev-mac", "jobb-ios"])
    sjekk("to røde bygg: lar den ligge", neste(st(5, *tre, opp(2)), {"jobb-ios": [run(20, konkl="failure"), run(40, konkl="failure")]}),
          (["brev-mac"], ["brev-mac"], ["jobb-ios"]))
    sjekk("to grønne bygg uten opplasting: starter ikke i det uendelige",
          neste(st(5, *tre, opp(2)), {"jobb-ios": [run(20), run(40)]})[2], ["jobb-ios"])
    sjekk("bygg uten maskin teller ikke som feil",
          neste(st(5, *tre, opp(2)), {"jobb-ios": [{**run(20, konkl="failure"), "uten_maskin": True}] * 3})[0], ["brev-mac", "jobb-ios"])
    sjekk("avbrutte bygg teller ikke som feil", neste(st(5, *tre, opp(2)), {"jobb-ios": [run(20, konkl="cancelled")] * 3})[0], ["brev-mac", "jobb-ios"])
    sjekk("samlet utgave venter til timen er gått", neste(st(5, opp(30), (m(20), "samles", "brev-ios"), samling=pa), {})[:2], ([], ["brev-ios"]))
    sjekk("og sendes etterpå", neste(st(5, opp(62), (m(20), "samles", "brev-ios"), samling=pa), {})[0], ["brev-ios"])
    sjekk("bryteren slått av: sendes med en gang", neste(st(5, opp(30), (m(20), "samles", "brev-ios")), {})[0], ["brev-ios"])
    mange = [(m(50 - i), "samles", f"u{i}") for i in range(5)]
    sjekk("køen stopper selv ved 110", len(neste(st(108, *mange), {})[0]), 3)
    sjekk("ingenting venter: køen er ferdig", neste(st(5, (m(9), "samles", "brev-ios"), opp(2)), {}), ([], [], []))
    print("— Bryteren og Apples melding")
    sjekk("bryterfila på", utlop('{"til": "2026-12-23T08:40:00Z"}'), dt.datetime(2026, 12, 23, 8, 40, tzinfo=UTC))
    sjekk("bryterfila av", utlop('{"til": null}'), None)
    sjekk("kjenner igjen Apples stopp", bool(APPLE_STOPP.search("error: exportArchive Upload limit reached. The upload limit for your account "
          "has been reached. Please wait 1 day and try again.")), True)
    sjekk("annen feil er fortsatt en feil", bool(APPLE_STOPP.search("error: exportArchive Error Downloading App Information")), False)
    print("— Workflowene")
    mappe = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "workflows")
    for f in sorted(os.listdir(mappe)) if os.path.isdir(mappe) else []:
        with open(os.path.join(mappe, f), encoding="utf-8") as fil:
            y = fil.read()
        if "xcodebuild -exportArchive" in y:
            sjekk(f"{f} har sperren, svaret og kvitteringen", [x in y for x in (
                "opplasting.py port", "steps.sperre.outputs.vent == ''", "opplasting.py svar",
                "steps.opplasting.outputs.merke || steps.sperre.outputs.merke")], [True] * 4)
    print("— Oppslag hos GitHub fra en chat")
    import byggevakt, io
    ekte, ekte_token, miljo = urllib.request.urlopen, byggevakt._token, {k: os.environ.pop(k, None) for k in ("GITHUB_ACTIONS", "GH_TOKEN")}
    sett = []

    def later_som(avvis):
        def aapne(req, timeout=0):
            sett.append((req.get_method(), req.get_header("Authorization")))
            if req.get_header("Authorization") and avvis:
                raise urllib.error.HTTPError(req.full_url, 401, "Bad credentials", {}, io.BytesIO(b""))
            return io.BytesIO(b'{"ok": 1}')
        return aapne
    try:
        byggevakt._token, urllib.request.urlopen = "oppdiktet", later_som(False)
        sjekk("status fra en chat leser innlogget", (api("/x"), sett[-1]), ({"ok": 1}, ("GET", "Bearer oppdiktet")))
        urllib.request.urlopen = later_som(True)
        sjekk("utløpt nøkkel: leser uten", (api("/x"), sett[-1]), ({"ok": 1}, ("GET", None)))
        urllib.request.urlopen = later_som(False)
        api("/x", "POST", {})
        sjekk("fra en chat startes ingenting med nøkkelen", sett[-1], ("POST", None))
        byggevakt._token = ""
        api("/x")
        sjekk("uten nøkkel på maskinen: som før", sett[-1], ("GET", None))
        os.environ.update(GITHUB_ACTIONS="true", GH_TOKEN="jobbens")
        api("/x", "POST", {})
        sjekk("i jobbene: jobbens egen nøkkel, som før", sett[-1], ("POST", "Bearer jobbens"))
    finally:
        urllib.request.urlopen, byggevakt._token = ekte, ekte_token
        for k, v in miljo.items():
            os.environ.pop(k, None)
            if v is not None:
                os.environ[k] = v
    print("\nSelvtest: " + ("ALT OK" if not feil else f"{len(feil)} FEIL"))
    return 1 if feil else 0


def main():
    a = sys.argv[1:]
    if a[:1] == ["port"]:
        return port()
    if a[:1] == ["svar"]:
        return svar(a[1], int(a[2]))
    if a[:1] == ["ko"]:
        return ko()
    if a[:1] == ["samling"]:
        return samling(a[1:])
    if a[:1] == ["status"]:
        print(linje(hent()))
        return 0
    if a[:1] == ["--selvtest"]:
        return selvtest()
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main())
