#!/usr/bin/env python3
"""Regnestykket bak maskinvalget: hvor blir hver jobb ferdig først, på MacBooken eller hos GitHub? (Tor 22.12.2026)

Brukes av velg-maskin.py (valget), mac-vakt.py (én flytting hvis anslaget ikke holdt) og prøven mot historikken.
Øverst er ren regning. «tilstand» nederst leser køen fra GitHub. Tider i minutter.

Feilene som ble rettet 22.12.2026 (ti prøvebygg sto i over en time hos GitHub mens Macen var ledig):
  * GitHubs kø var et fast tall (2 min). Nå: hva de siste jobbene faktisk ventet, hvor lenge den eldste i kø har ventet,
    og kontoens tak på Mac-jobber samtidig.
  * Alle appene i et prøvebygg fikk samme tid, og tiden for én app ble brukt på hele kjøringen. Nå: tid per app og maskin,
    og appene i én kjøring går etter hverandre på samme Mac. Kjøringen kan deles mellom Macen og GitHub.
"""
import datetime as dt, json, os, statistics, time, urllib.error, urllib.request
from concurrent.futures import ThreadPoolExecutor

# BRYTEREN (Tor 2.1.2027, prøveuke til 9.1.2027, BYGG.md «Prøveuke: bare MacBooken»). True = alle Apple-bygg, prøvebygg og
# skjermbilder går på MacBooken og VENTER i kø der når den er av. Ingenting går til GitHubs Mac-maskiner, heller ikke med [ikke-mac]
# (i møter bare når Tor velger det: send.py --mote github), og vaktene (mac-vakt, skjermbildenes vakt) hoppes over. Tilbake til slik det var: sett False.
BARE_MACBOOK = True

GITHUB_TAK = 5          # så mange Mac-jobber kjører GitHub samtidig for kontoen (målt 15.–22.12.2026)
TIDER = os.path.join(os.path.dirname(os.path.abspath(__file__)), "byggetider.json")


def tabell():
    """{"prove": {app: [mac, github]}, "full": {...}} – målte medianer. Nye målinger legges oppå (se varighet)."""
    try:
        with open(TIDER, encoding="utf-8") as f:
            return json.load(f)
    except Exception:  # noqa: BLE001
        return {"prove": {}, "full": {}}


def varighet(app, slag, tab, ferske=None):
    """(mac, github) for én app. ferske: {(slag, app, "mac"|"github"): [min, …]} fra de siste kjøringene (minst tre teller)."""
    kjent = tab.get(slag, {})
    std = [statistics.median(v[i] for v in kjent.values()) if kjent else ((0.5, 2.0), (2.5, 8.0))[slag == "full"][i] for i in (0, 1)]
    ut = list(kjent.get(app, std))
    for i, m in enumerate(("mac", "github")):
        v = (ferske or {}).get((slag, app, m), [])
        if len(v) >= 3:
            ut[i] = statistics.median(v)
    return tuple(ut)


def github_ko(ventet, i_ko):
    """Ventetiden hos GitHub nå. ventet: hvor lenge de siste jobbene ventet før de startet (siste halvtime).
    i_ko: hvor lenge jobbene som ennå ikke er startet, har ventet. Starter nesten ingen, er den eldste i kø det beste målet."""
    if len(ventet) >= 3:
        return statistics.median(ventet)
    return max(ventet + i_ko, default=0.5)


def ledig_fra(gaar, venter, plasser):
    """Når hver plass blir ledig. gaar: minutter igjen for jobbene som kjører. venter: varigheten til dem som står foran i kø."""
    ledig = sorted(gaar)[-plasser:] if len(gaar) > plasser else list(gaar) + [0.0] * (plasser - len(gaar))
    for d in venter:
        ledig.sort()
        ledig[0] += d
    return sorted(ledig)


def fordel(jobber, mac_ledig, github_ledig, ko):
    """jobber: [(app, mac, github)]. mac_ledig/github_ledig: når hver plass er ledig (tom mac_ledig = Macen kan ikke brukes).
    Gir {app: (maskin, ferdig om, start om)}. Lengste jobb først, hver dit den blir ferdig først."""
    mac, gh, ut = sorted(mac_ledig), sorted(github_ledig), {}
    for app, m, g in sorted(jobber, key=lambda j: -j[1]):
        start_gh = max(gh[0], ko)
        if mac and mac[0] + m <= start_gh + g:
            ut[app] = ("mac", mac[0] + m, mac[0])
            mac[0] += m
            mac.sort()
        else:
            ut[app] = ("github", start_gh + g, start_gh)
            gh[0] = start_gh + g
            gh.sort()
    return ut


# --- Lese køen fra GitHub ---------------------------------------------------------------------------------

API = "https://api.github.com/repos/" + os.environ.get("REPO", "torsparhell/kal-pdabl66y")
_husket = {}
_stengt = {"til": 0.0}
nede = []          # byggetjenester som er borte mens en annen på samme Mac er på
sett_runnere = "ikke spurt"      # torsmbp var ute i elleve dager uten at noen så det (11.–22.12.2026), så hver runner nevnes i loggen


def hent(sti, runner=False):
    """GET. Uendrede svar hentes med ETag og teller ikke mot API-grensen. Jobbens egen nøkkel (github.token) først.
    RUNNER_TOKEN trengs bare til runner-lista. Den deler Tors grense på 5000 kall i timen med alle chattene og skriptene, og
    15.–22.12.2026 var den brukt opp 83 ganger. Da valgte maskinvalget GitHub i blinde; nå leses Macen ut av jobblista."""
    nokler = [os.environ.get("RUNNER_TOKEN", "")] if runner else [os.environ.get("ACTIONS_TOKEN", ""), os.environ.get("RUNNER_TOKEN", "")]
    nokler = [n for n in nokler if n]
    if runner and not nokler:
        raise RuntimeError("RUNNER_TOKEN mangler")
    feil = None
    for n in nokler or [""]:
        h = {"Accept": "application/vnd.github+json", "User-Agent": "maskinmodell"}
        if n:
            h["Authorization"] = "Bearer " + n
        gammel = _husket.get((sti, n))
        if gammel:
            h["If-None-Match"] = gammel[0]
        try:
            with urllib.request.urlopen(urllib.request.Request(API + sti, headers=h), timeout=20) as r:
                svar = json.load(r)
                if r.headers.get("ETag"):
                    _husket[sti, n] = (r.headers["ETag"], svar)
                return svar
        except urllib.error.HTTPError as e:
            if e.code == 304 and gammel:
                return gammel[1]
            feil = e
            forklar(e, "RUNNER_TOKEN" if n and n == os.environ.get("RUNNER_TOKEN") else "github.token" if n else "uten nøkkel", sti)
    raise feil


def forklar(e, nokkel, sti):
    """Skriver hvorfor GitHub sa nei (grense, utløpt eller manglende rettighet). Aldri selve nøkkelen."""
    h = e.headers
    try:
        tekst = json.loads(e.read()).get("message", "")[:200]
    except Exception:  # noqa: BLE001
        tekst = ""
    igjen = h.get("X-RateLimit-Remaining")
    nullstilles = h.get("X-RateLimit-Reset")
    kl = dt.datetime.fromtimestamp(int(nullstilles), dt.timezone.utc).strftime("%H:%M UTC") if nullstilles else "?"
    print(f"GitHub svarte {e.code} på {sti.split('?')[0]} med {nokkel}: «{tekst}» – igjen {igjen} av {h.get('X-RateLimit-Limit')} "
          f"(brukt {h.get('X-RateLimit-Used')}, nullstilles {kl}), Retry-After {h.get('Retry-After')}, "
          f"nøkkelen utløper {h.get('github-authentication-token-expiration') or 'ikke oppgitt'}", flush=True)


def tid(s):
    return dt.datetime.fromisoformat(s.replace("Z", "+00:00"))


def minutter(fra, til=None):
    return ((til or dt.datetime.now(dt.timezone.utc)) - fra).total_seconds() / 60


def sted(jobb):
    """"mac", "github" eller None (jobben bygger ikke Apple-apper)."""
    e = jobb.get("labels") or []
    return "mac" if "self-hosted" in e and "macOS" in e else "github" if "xcode-27" in e else None


def hvilken(wf, jobb):
    """(slag, app) for en byggejobb."""
    if wf == "provebygg.yml":
        return "prove", jobb["name"].replace("kompiler ", "")
    return "full", wf[:-4]


def nede_mens_andre_gaar(mac):
    """Er alle borte, sover Macen eller er uten nett: da er det ingen feil. Er bare én borte, har tjenesten dens stoppet."""
    mac = [r for r in mac if r["name"] != "torsmbp-4"]      # den fjerde er av med vilje når minnet er trangt (mac-minnevakt.py)
    borte = [r["name"] for r in mac if r["status"] != "online"]
    return borte if len(borte) < len(mac) else []


def macer():
    """Mac-runnerne som er på nett, spurt direkte. Kan feile på grensen: se macer_fra_jobber."""
    if time.time() < _stengt["til"]:
        raise RuntimeError("runner-lista svarte nei for litt siden")
    try:
        alle = hent("/actions/runners?per_page=100", runner=True)["runners"]
    except Exception:
        _stengt["til"] = time.time() + 600      # ikke bruk flere kall på en grense som er nådd
        raise
    mac = [r for r in alle if r["name"].startswith("torsmbp")]
    global sett_runnere, nede
    nede = nede_mens_andre_gaar(mac)
    sett_runnere = ", ".join(f"{r['name']} {('opptatt' if r['busy'] else 'ledig') if r['status'] == 'online' else 'IKKE PÅ NETT'}" for r in mac) or "ingen"
    return [r for r in mac if r["status"] == "online"]


def macer_fra_jobber(t):
    """Mac-runnerne ut fra hva de har gjort, når GitHub ikke svarer på runner-lista. Har Macen bygget noe siste 20 min, er den på.
    Har den bygget siste 6 timer og GitHubs kø er over 10 min, prøver vi den også: mac-vakt flytter etter 4 min hvis den er borte."""
    grense = 360 if github_ko(t["ventet"], t["i_ko"]) > 10 else 20
    return [{"name": n, "busy": alder == 0} for n, alder in t["mac_sett"].items() if alder <= grense]


def apple(run):
    wf = (run.get("path") or "").split("@")[0].split("/")[-1]
    return wf if wf == "provebygg.yml" or wf.endswith(("-ios.yml", "-mac.yml")) else None


def aktive():
    return [r for s in ("in_progress", "queued") for r in hent(f"/actions/runs?status={s}&per_page=100")["workflow_runs"] if apple(r)]


def tilstand(uten=None):
    """Køen nå: {"mac_gaar", "mac_ko", "gh_gaar", "gh_ko" (minutter), "ventet", "i_ko", "ferske"}. uten: kjøringen som velger;
    eldre kjøringer i samme workflow og gren blir avbrutt av den og telles ikke."""
    na = dt.datetime.now(dt.timezone.utc)
    ferdige = [r for r in hent("/actions/runs?status=completed&per_page=100")["workflow_runs"] if apple(r)][:10]
    runs = {r["id"]: r for r in aktive() + ferdige}
    if uten:
        runs = {i: r for i, r in runs.items() if i != uten["id"] and (r["status"] == "completed" or
                (r["path"], r["head_branch"]) != (uten["path"], uten["head_branch"]))}
    with ThreadPoolExecutor(8) as ex:
        jobber = list(ex.map(lambda r: (apple(r), hent(f"/actions/runs/{r['id']}/jobs?per_page=100")["jobs"]), runs.values()))
    alle = [(wf, j, sted(j)) for wf, jj in jobber for j in jj if sted(j)]
    t = {k: [] for k in ("mac_gaar", "mac_ko", "gh_gaar", "gh_ko", "ventet", "i_ko")}
    t["ferske"], t["mac_sett"] = {}, {}
    for _, j, s in alle:
        if s == "mac" and j.get("runner_name") and j["status"] in ("in_progress", "completed"):
            alder = 0 if j["status"] == "in_progress" else max(0.01, minutter(tid(j["completed_at"]), na))
            t["mac_sett"][j["runner_name"]] = min(alder, t["mac_sett"].get(j["runner_name"], 1e9))
    for wf, j, s in alle:
        if j["status"] == "completed" and j.get("conclusion") == "success":
            t["ferske"].setdefault((*hvilken(wf, j), s), []).append(minutter(tid(j["started_at"]), tid(j["completed_at"])))
    tab = tabell()
    for wf, j, s in alle:
        d = varighet(hvilken(wf, j)[1], hvilken(wf, j)[0], tab, t["ferske"])[s == "github"]
        k = "mac" if s == "mac" else "gh"
        if j["status"] == "in_progress":
            t[k + "_gaar"].append(max(0.5, d - minutter(tid(j["started_at"]), na)))
        elif j["status"] != "completed":
            t[k + "_ko"].append(d)
            if s == "github":
                t["i_ko"].append(minutter(tid(j["created_at"]), na))
        if s == "github" and j.get("runner_name") and minutter(tid(j["started_at"]), na) <= 30:
            t["ventet"].append(max(0.0, minutter(tid(j["created_at"]), tid(j["started_at"]))))
    return t


def plan(apper, slag, t, macer_):
    """Fordeler appene i denne kjøringen. apper: [navn]. Gir det samme som fordel."""
    tab = tabell()
    mac = ledig_fra(t["mac_gaar"], t["mac_ko"], len(macer_)) if macer_ else []
    # En opptatt runner uten kjent jobb (nettopp startet): regn ett minutt
    opptatt = sum(1 for r in macer_ if r["busy"])
    mac = [max(m, 1.0) if i >= len(mac) - opptatt else m for i, m in enumerate(mac)]
    return fordel([(a, *varighet(a, slag, tab, t["ferske"])) for a in apper], mac,
                  ledig_fra(t["gh_gaar"], t["gh_ko"], GITHUB_TAK), github_ko(t["ventet"], t["i_ko"]))
