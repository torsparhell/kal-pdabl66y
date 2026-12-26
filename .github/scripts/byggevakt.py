#!/usr/bin/env python3
"""Byggevakt for Claude Code (Tor 25.12.2026). Regler: BYGGEVAKT.md. Chat bruker send_later og bygg-status.py som før.

  python3 .github/scripts/byggevakt.py folg [<sha>]   Code: følg byggene til de er ute. Kjøres I BAKGRUNNEN rett etter push.
                                                      Stopper ved første feil (kode 1), når alt er ferdig (0) eller etter 4 t (2).
  python3 .github/scripts/byggevakt.py meld [<run>]   bare byggevakt.yml: melder ferdige bygg til tabellen bygg_vakt
  python3 .github/scripts/byggevakt.py --selvtest     uten nett

folg trenger gh logget inn (eller GH_TOKEN). Virker likt på Mac, Windows og Linux.
"""
import concurrent.futures, datetime as dt, importlib, json, os, re, subprocess, sys, time, urllib.error, urllib.request

HER = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HER)
REPO = "torsparhell/kal-pdabl66y"
MERKE = re.compile(r"^Bygg-vakt: code\s*$", re.M | re.I)     # linja Code setter i commit-meldingen
ANDRE = ("brev-windows", "gjoreliste-windows", "budsjett-windows", "almanakk-windows", "chrome", "edge-utlegg")
# Elisabeths og venners apper har egne vakter, og prøvebygg er ikke utgaver
IKKE = re.compile(r"^(vaner|loft-android|hard75|e\d+-|mat-android|marit|symptomer|hjem-android-prove|skjermbilder-)")
APPLE_TAK = re.compile(r"upload limit reached", re.I)
# GitHub gir «cancelled» også når en jobb går over timeout-minutes. Da har ingen nyere push tatt over: bygget hang, og versjonen
# kom aldri ut (26.12.2026, funn gj-oppsett-tidsgrense-leses-som-avbrutt). Merknaden på jobben er det eneste som skiller dem.
TIDSGRENSE = re.compile(r"exceeded the maximum execution time", re.I)
MAKS_FORSOK = 3   # som bygg-igjen.py
_token = None


def token():
    global _token
    if _token is None:
        _token = os.environ.get("GH_TOKEN") or os.environ.get("GITHUB_TOKEN") or ""
        if not _token:
            try:
                _token = subprocess.run(["gh", "auth", "token"], capture_output=True, text=True, timeout=20).stdout.strip()
            except (OSError, subprocess.TimeoutExpired):
                _token = ""
    return _token


def api(sti):
    h = {"Accept": "application/vnd.github+json", "User-Agent": "byggevakt"}
    if token():
        h["Authorization"] = "Bearer " + token()
    with urllib.request.urlopen(urllib.request.Request(f"https://api.github.com/repos/{REPO}{sti}", headers=h), timeout=30) as r:
        return json.loads(r.read())


def app_navn(run):
    return (run.get("path") or "").split("@")[0].rsplit("/", 1)[-1].removesuffix(".yml")


def vaart(app):
    return bool(app) and not IKKE.match(app) and (app in ANDRE or app.endswith(("-ios", "-mac", "-android")))


def eget(run):
    """Bare vårt eget main – aldri en kopi av repoet med en gren som heter main."""
    return run.get("head_branch") == "main" and (run.get("head_repository") or {}).get("full_name") == REPO


def status_av(konklusjon, uten_maskin, utdrag, over_tid=False):
    if konklusjon in ("success", "skipped", "neutral"):
        return "gront"
    if uten_maskin:
        return "uten_maskin"
    if konklusjon == "cancelled":
        return "rodt" if over_tid else "avbrutt"
    return "apple" if APPLE_TAK.search(utdrag or "") else "rodt"


def nytt_siden_gront(run):
    """[(sha, første linje, er fra Code)] for det som er nytt siden appen sist var grønn. Feilen kan ligge i en eldre commit enn den siste."""
    hode = run.get("head_commit") or {}
    siste = [(run["head_sha"], hode.get("message") or "")]
    try:
        for r in api(f"/actions/workflows/{run['workflow_id']}/runs?branch=main&status=success&per_page=20")["workflow_runs"]:
            if r["id"] < run["id"] and eget(r):
                c = api(f"/compare/{r['head_sha']}...{run['head_sha']}")["commits"]
                siste = [(x["sha"], x["commit"]["message"]) for x in c] or siste
                break
    except Exception as e:  # noqa: BLE001
        print(f"::warning::Fikk ikke sammenlignet med forrige grønne bygg ({type(e).__name__})")
    return [(s, (m.splitlines() or [""])[0][:100], bool(MERKE.search(m))) for s, m in siste]


def jobber(run_id):
    return api(f"/actions/runs/{run_id}/jobs?per_page=100")["jobs"]


def merknader(jobb_id):
    return api(f"/check-runs/{jobb_id}/annotations")


def over_tid(jobb, merknader):
    """Navnene på jobbene som ble stoppet av tidsgrensen (timeout-minutes). Tom liste = ingen. Kan merknadene ikke leses, er svaret
    «ingen», som før."""
    ut = []
    for j in jobb:
        if j.get("conclusion") not in ("cancelled", "timed_out"):
            continue
        try:
            if j.get("conclusion") == "timed_out" or any(TIDSGRENSE.search(a.get("message") or "") for a in merknader(j["id"])):
                ut.append(j["name"])
        except Exception:  # noqa: BLE001
            pass
    return ut


def feilutdrag(run_id, jobb):
    """Stegene som feilet og feillinjene. Loggen er offentlig fra før; dette er bare et utdrag av den."""
    linjer = [f"Jobb {n} – STOPPET AV TIDSGRENSEN (bygget hang; ingen nyere push tok over)" for n in over_tid(jobb, merknader)]
    for j in jobb:
        if j.get("conclusion") not in ("failure", "timed_out"):
            continue
        steg = [s["name"] for s in j.get("steps") or [] if s.get("conclusion") == "failure"]
        linjer.append(f"Jobb {j['name']} – steg: {', '.join(steg) or 'ukjent'}")
        try:
            for a in merknader(j["id"]):
                if a.get("annotation_level") == "failure":
                    linjer.append(f"  {a.get('path')}:{a.get('start_line')}  {(a.get('message') or '')[:300]}")
        except Exception:  # noqa: BLE001
            pass
    tekst = "\n".join(linjer)[:3500]
    try:
        logg = subprocess.run(["gh", "run", "view", str(run_id), "-R", REPO, "--log-failed"], capture_output=True, text=True,
                              encoding="utf-8", errors="replace", timeout=90, env=dict(os.environ, GH_TOKEN=token())).stdout
        tekst += "\n" + importlib.import_module("start-bygg").feilutdrag(logg)[:2400]
    except Exception:  # noqa: BLE001
        pass
    return tekst.strip()


def rad(run):
    r = {"run_id": run["id"], "app": app_navn(run), "sha": run["head_sha"], "forsok": run.get("run_attempt") or 1, "ferdig": run["updated_at"],
         "melding": ((run.get("head_commit") or {}).get("message") or "").split("\n")[0][:200], "utdrag": None, "fra_code": False}
    if run["conclusion"] in ("success", "skipped", "neutral"):
        return dict(r, status="gront")
    jobb = jobber(run["id"])
    uten = importlib.import_module("bygg-igjen").uten_maskin(jobb, merknader)
    hang = bool(not uten and run["conclusion"] == "cancelled" and over_tid(jobb, merknader))
    utdrag = "" if uten or (run["conclusion"] == "cancelled" and not hang) else feilutdrag(run["id"], jobb)
    return dict(r, status=status_av(run["conclusion"], uten, utdrag, hang), utdrag=utdrag or None, fra_code=any(c for _, _, c in nytt_siden_gront(run)))


def meld(run_id=None):
    if run_id:
        runs = [api(f"/actions/runs/{run_id}")]
    else:
        runs, grense = [], (dt.datetime.now(dt.timezone.utc) - dt.timedelta(hours=8)).strftime("%Y-%m-%dT%H:%M:%SZ")
        for side in range(1, 7):
            biter = api(f"/actions/runs?branch=main&status=completed&per_page=100&page={side}")["workflow_runs"]
            runs += [r for r in biter if r["updated_at"] >= grense]
            if len(biter) < 100 or biter[-1]["created_at"] < grense:
                break
    rader = []
    for r in runs:
        if r["status"] == "completed" and eget(r) and vaart(app_navn(r)):
            try:
                rader.append(rad(r))
            except Exception as e:  # noqa: BLE001 – ett bygg vi ikke får lest, skal ikke stoppe de andre
                print(f"::warning::Fikk ikke lest bygg {r['id']} ({type(e).__name__}: {e})")
    if not rader:
        print("Ingen bygg å melde")
        return 0

    def hent(req):
        with urllib.request.urlopen(req, timeout=60) as svar:
            return json.loads(svar.read())
    bevis = hent(urllib.request.Request(os.environ["ACTIONS_ID_TOKEN_REQUEST_URL"] + "&audience=bygg-logg",
                                        headers={"Authorization": "Bearer " + os.environ["ACTIONS_ID_TOKEN_REQUEST_TOKEN"]}))["value"]
    for forsok in range(3):   # lagringen tåler å få samme bygg to ganger
        try:
            svar = hent(urllib.request.Request("https://oqdjxiokzjepznvhbvkn.supabase.co/functions/v1/bygg-logg",
                                               data=json.dumps(rader, ensure_ascii=False).encode(), method="POST",
                                               headers={"Authorization": f"Bearer {bevis}", "Content-Type": "application/json", "User-Agent": "byggevakt"}))
            break
        except urllib.error.HTTPError as e:
            if e.code < 500 or forsok == 2:
                raise
        except urllib.error.URLError:
            if forsok == 2:
                raise
        time.sleep(5 * (forsok + 1))
    print(f"{svar['lest']} bygg lest, {svar['nye']} nye eller endret. Røde: " + (", ".join(r["app"] for r in rader if r["status"] == "rodt") or "ingen"))
    return 0


def velg(runs, sha, borte=()):
    """Byggene som skal følges: ett per workflow. Avbrutt av en nyere push, eller uten maskin (id i borte) → følg det nyere bygget
    når det finnes: det har commiten med, og bygg-igjen.yml starter bare det nyeste."""
    mine = {}
    for r in sorted(runs, key=lambda x: x["id"]):
        if not eget(r) or not vaart(app_navn(r)):
            continue
        app = app_navn(r)
        if r["head_sha"] == sha:
            mine[app] = r
        elif app in mine and r["id"] > mine[app]["id"] and mine[app]["status"] == "completed" and (mine[app]["conclusion"] == "cancelled" or mine[app]["id"] in borte):
            mine[app] = r
    return mine


def alder(run, felt="created_at"):
    return (dt.datetime.now(dt.timezone.utc) - dt.datetime.fromisoformat(run[felt].replace("Z", "+00:00"))).total_seconds()


def ferdig(run, uten_maskin, hang=False):
    """venter | gront | rodt | avbrutt. Uten maskin startes av bygg-igjen.yml, så da ventes det videre til forsøkene er brukt.
    hang: avbrutt av tidsgrensen, ikke av en nyere push – det er rødt."""
    if run["status"] != "completed":
        return "venter"
    if run["conclusion"] in ("success", "skipped", "neutral"):
        return "gront"
    if uten_maskin:   # bygg-igjen.yml går hver halve time; har den ikke startet bygget på 90 minutter, kommer den ikke
        return "venter" if (run.get("run_attempt") or 1) < MAKS_FORSOK and alder(run, "updated_at") < 90 * 60 else "rodt"
    return "avbrutt" if run["conclusion"] == "cancelled" and not hang else "rodt"


def folg(sha):
    sha = subprocess.run(["git", "rev-parse", sha or "HEAD"], capture_output=True, text=True, check=True).stdout.strip()
    if not token():
        print("gh er ikke logget inn (gh auth login). Uten det stopper GitHub oppslagene etter kort tid.")
        return 2
    status = importlib.import_module("bygg-status")
    status.api = api   # med innlogging: 5000 oppslag i timen, ikke 60
    igjen = importlib.import_module("bygg-igjen")
    start, sist, sett, hengt = time.monotonic(), "", {}, {}
    while True:
        try:
            runs = api(f"/actions/runs?head_sha={sha}&per_page=100")["workflow_runs"]
            valgt = velg(runs, sha)

            def uten_maskin(r):
                return r["status"] == "completed" and r["conclusion"] in ("failure", "cancelled") and igjen.uten_maskin(jobber(r["id"]), merknader)
            borte = {r["id"] for r in valgt.values() if uten_maskin(r)}
            if borte or any(r["conclusion"] == "cancelled" for r in valgt.values()):
                for app, r in list(valgt.items()):   # de siste kjøringene av akkurat denne appen
                    if r["id"] in borte or r["conclusion"] == "cancelled":
                        runs += api(f"/actions/workflows/{r['workflow_id']}/runs?branch=main&per_page=30")["workflow_runs"]
                valgt = velg(list({r["id"]: r for r in runs}.values()), sha, borte)
            def hang(r):   # bare avbrutte bygg ingen nyere har tatt over for; svaret endrer seg ikke, så det hentes én gang
                if r["status"] != "completed" or r["conclusion"] != "cancelled":
                    return False
                if r["id"] not in hengt:
                    hengt[r["id"]] = bool(over_tid(jobber(r["id"]), merknader))
                return hengt[r["id"]]
            ut = {app: ferdig(r, r["id"] in borte or uten_maskin(r), hang(r)) for app, r in valgt.items()}
            sett, sist = {a: (valgt[a], s) for a, s in ut.items()}, ""
        except Exception as e:  # noqa: BLE001 – nettet kan falle ut mens Macen sover
            ut, sist = {}, f"{type(e).__name__}: {e}"
        rode = [a for a, s in ut.items() if s == "rodt"]
        gatt = time.monotonic() - start
        # 90 sekunder: GitHub bruker litt tid på å starte alle byggene etter en push
        if rode or (ut and "venter" not in ut.values() and min(alder(r) for r, _ in sett.values()) > 90):
            break
        if not ut and not sist and gatt > 600:
            print(f"Ingen bygg startet for {sha[:8]} på 10 minutter. Rører commiten en app, og er den på main uten [skip ci]?")
            return 2
        if gatt > 4 * 3600:
            break
        time.sleep(60 if gatt > 60 else 20)
    venter = [a for a, (_, s) in sett.items() if s == "venter"]
    print("NOE FEILET" if rode else "IKKE FERDIG ETTER 4 TIMER" if venter or not sett else "ALLE FERDIGE", f"– commit {sha[:8]}")
    if sist:
        print("Siste oppslag feilet:", sist)

    def om(r, s):
        if s != "gront":
            return f"kjøring {r['id']}"
        try:
            navn = [a["name"] for a in api(f"/actions/runs/{r['id']}/artifacts?per_page=100")["artifacts"]]
            hvor = f" · Byggemaskin: {status.maskin(jobber(r['id']))}"
        except Exception:  # noqa: BLE001
            return "grønt, men opplastingen er ikke sjekket"
        if any(n.startswith("apple-samles--") for n in navn):
            return "bygget, VENTER på samlingen før opplasting til Apple" + hvor
        if any(n.startswith(("apple-ko--", "apple-stoppet--")) for n in navn):
            return "bygget, VENTER på Apples dagstak" + hvor
        return "ute" + hvor
    with concurrent.futures.ThreadPoolExecutor(5) as ex:
        tekster = dict(zip(sett, ex.map(lambda x: om(*x), sett.values())))
    for app, (r, s) in sorted(sett.items()):
        ekstra = tekster[app]
        print(f"  {app}: { {'gront': 'grønt', 'rodt': 'RØDT', 'venter': 'ikke ferdig', 'avbrutt': 'avbrutt'}[s] } ({ekstra})")
    for app in rode:
        r = sett[app][0]
        print(f"\n== {app}: https://github.com/{REPO}/actions/runs/{r['id']}")
        print("Nytt siden sist grønt:")
        for s, m, code in nytt_siden_gront(r)[-15:]:
            print(f"  {s[:8]} {'[Code]' if code else '[annen]'} {m}")
        print(feilutdrag(r["id"], jobber(r["id"])) or "Ingen feillinjer i loggen – trolig ikke en kodefeil.")
        print(f"→ Reserver før du retter: select bygg_ta({r['id']}, '<chat> på <maskin>');  ok = false: en annen har den, ikke rett.")
    if rode:
        print("→ Rett, prøvebygg, push med linja «Bygg-vakt: code» og start folg på nytt. Tredje mislykkede forsøk på samme feil: stopp og si fra til Tor.")
    return 1 if rode else 2 if venter or not sett else 0


def dekning():
    """Byggeworkflows som mangler i lista i byggevakt.yml."""
    mappe = os.path.join(HER, "..", "workflows")
    liste = open(os.path.join(mappe, "byggevakt.yml"), encoding="utf-8").read()
    mangler = []
    for f in sorted(os.listdir(mappe)):
        if f.endswith(".yml") and vaart(f[:-4]):
            navn = re.search(r"^name:\s*(.+?)\s*$", open(os.path.join(mappe, f), encoding="utf-8").read(), re.M).group(1).strip("\"'")
            if f"      - {navn}\n" not in liste:
                mangler.append(f"{f} ({navn})")
    return mangler


def selvtest():
    feil = []

    def sjekk(navn, fikk, ventet):
        print(f"{'✓' if fikk == ventet else '✗'} {navn}" + ("" if fikk == ventet else f": fikk {fikk}, ventet {ventet}"))
        feil.extend([navn] if fikk != ventet else [])
    sjekk("alle byggene står i byggevakt.yml", dekning(), [])
    sjekk("våre apper", [a for a in ("handle-ios", "ro-mac", "jobb-android", "chrome", "vaner-android", "loft-android", "provebygg", "e1-android", "") if vaart(a)],
          ["handle-ios", "ro-mac", "jobb-android", "chrome"])
    sjekk("merket", [bool(MERKE.search(m)) for m in ("Handle 1.0\n\nBygg-vakt: code\nCo-Authored-By: x", "Bygg-vakt: code", "Handle 1.0", "skriv Bygg-vakt: code her")],
          [True, True, False, False])
    sjekk("status", [status_av(*x) for x in (("success", False, ""), ("failure", True, ""), ("cancelled", False, ""), ("failure", False, "error: Upload limit reached"),
                                            ("failure", False, "error: x"), ("timed_out", False, ""))], ["gront", "uten_maskin", "avbrutt", "apple", "rodt", "rodt"])
    mk = lambda i: [{"message": "The job running on runner X has exceeded the maximum execution time of 40 minutes."}] if i == 7 else [{"message": "The operation was canceled."}]
    jb = lambda i, k: {"id": i, "name": f"bygg{i}", "conclusion": k}
    sjekk("tidsgrensen: kjennes igjen på merknaden", [over_tid([jb(7, "cancelled"), jb(8, "cancelled"), jb(9, "success")], mk), over_tid([jb(8, "cancelled")], mk)], [["bygg7"], []])
    sjekk("tidsgrensen: avbrutt av tidsgrensen er rødt, avbrutt av en nyere push er ikke", [status_av("cancelled", False, "", True), status_av("cancelled", False, "", False)], ["rodt", "avbrutt"])
    sjekk("tidsgrensen: uten maskin går fortsatt foran", status_av("cancelled", True, "", True), "uten_maskin")
    r = lambda i, sha="a", s="completed", k="success", app="handle-ios", gren="main", eier=REPO, n=1, gammel=0: {
        "id": i, "head_sha": sha, "status": s, "conclusion": k, "path": f".github/workflows/{app}.yml", "head_branch": gren, "run_attempt": n, "head_repository": {"full_name": eier},
        "updated_at": (dt.datetime.now(dt.timezone.utc) - dt.timedelta(minutes=gammel)).isoformat()}
    ider = lambda *x: sorted(v["id"] for v in velg(list(x), "a").values())
    sjekk("prøvebygg og andre grener følges ikke", ider(r(1), r(2, app="provebygg"), r(3, gren="prove/x"), r(4, app="ro-ios", eier="noen/kopi")), [1])
    sjekk("avbrutt → følg det nyere bygget", ider(r(1, k="cancelled"), r(2, sha="b", s="queued", k=None)), [2])
    sjekk("avbrutt to ganger", ider(r(1, k="cancelled"), r(2, sha="b", k="cancelled"), r(3, sha="c")), [3])
    sjekk("uten maskin → følg det nyere", sorted(v["id"] for v in velg([r(1, k="failure"), r(2, sha="b")], "a", {1}).values()), [2])
    sjekk("uten maskin og ingen starter det", ferdig(r(1, k="failure", gammel=100), True), "rodt")
    sjekk("rødt følges ikke over i neste", ider(r(1, k="failure"), r(2, sha="b")), [1])
    sjekk("ferdig", [ferdig(*x) for x in ((r(1, s="queued", k=None), False), (r(1), False), (r(1, k="failure"), False), (r(1, k="cancelled"), False),
                                         (r(1, k="failure"), True), (r(1, k="failure", n=3), True))], ["venter", "gront", "rodt", "avbrutt", "venter", "rodt"])
    sjekk("ferdig: bygget hang til tidsgrensen", [ferdig(r(1, k="cancelled"), False, True), ferdig(r(1, k="cancelled"), False, False)], ["rodt", "avbrutt"])
    return 1 if feil else 0


if __name__ == "__main__":
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", line_buffering=True)   # Windows skriver ellers æøå feil
    a = sys.argv[1:]
    if a[:1] == ["--selvtest"]:
        sys.exit(selvtest())
    if a[:1] == ["folg"]:
        sys.exit(folg(a[1] if len(a) > 1 else None))
    if a[:1] == ["meld"]:
        sys.exit(meld(a[1] if len(a) > 1 else None))
    sys.exit(__doc__)
