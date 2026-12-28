#!/usr/bin/env python3
"""Bygg GitHub ga opp uten å finne en maskin, startes igjen (funn kode-bygg-github-starter-ikke, 25.12.2026).

GitHub avbryter en jobb som ikke får en maskin på 15–30 minutter («The job was not acquired by Runner of type hosted»).
22.–24.12 skjedde det i 13 kjøringer, og versjonene kom ikke i TestFlight før noen pushet noe nytt.

  python3 .github/scripts/bygg-igjen.py              (bygg-igjen.yml, hver halve time)
  python3 .github/scripts/bygg-igjen.py --selvtest   (uten nett)

Bare Tors Apple-bygg (*-ios.yml og *-mac.yml; ikke venneappene, og aldri Android: Elisabeths apper sendes ikke ut på
eget initiativ). Bare det nyeste bygget av hver workflow på main, høyst 6 timer gammelt og høyst to nye forsøk. Hele kjøringen startes
på nytt (rerun), så velg-maskin velger på nytt og MacBooken kan ta den (Tor 28.12.2026); forsøkene telles av GitHub.
Byggnummeret (run_number) er det samme ved en omstart. Har en byggejobb alt lykkes (og dermed kanskje lastet opp til Apple),
startes derfor bare de røde jobbene (rerun-failed-jobs), ellers ville samme byggnummer blitt sendt to ganger.
bygg-status.py og opplastingskøen (opplasting.py) bruker samme kjennetegn: uten_maskin().
"""
import datetime as dt, json, os, sys, urllib.request

REPO = "torsparhell/kal-pdabl66y"
MERKE = "was not acquired by Runner"
MAKS_FORSOK = 3                        # første kjøring og to nye
MAKS_ALDER = dt.timedelta(hours=6)
VENNER = ("marit-",)
HJELPEJOBBER = ("velg-maskin", "mac-vakt")   # bygger og laster aldri opp noe


def vaart(run):
    """Et av Tors Apple-bygg?"""
    navn = (run.get("path") or "").split("@")[0].rsplit("/", 1)[-1]
    return navn.endswith(("-ios.yml", "-mac.yml")) and not navn.startswith(VENNER)


def api(sti, metode="GET"):
    h = {"Accept": "application/vnd.github+json", "User-Agent": "bygg-igjen"}
    if os.environ.get("GH_TOKEN"):
        h["Authorization"] = "Bearer " + os.environ["GH_TOKEN"]
    req = urllib.request.Request(f"https://api.github.com/repos/{REPO}{sti}", method=metode, headers=h,
                                 data=b"" if metode == "POST" else None)
    with urllib.request.urlopen(req, timeout=20) as r:
        svar = r.read()
    return json.loads(svar) if svar else None


def uten_maskin(jobber, merknader):
    """Er kjøringen rød BARE fordi GitHub ikke fant maskin? merknader(job-id) gir annotasjonene til én jobb.
    Feilet en jobb som faktisk gikk, er det en ekte feil og svaret er nei."""
    rode = [j for j in jobber if j.get("conclusion") in ("failure", "cancelled")]
    if not rode or any(j.get("runner_name") or j.get("steps") for j in rode if j.get("conclusion") == "failure"):
        return False
    return any(not j.get("runner_name") and any(MERKE in (a.get("message") or "") for a in merknader(j["id"])) for j in rode)


def hvordan(jobber):
    """"rerun" (hele kjøringen, maskinen velges på nytt) eller "rerun-failed-jobs" når en byggejobb alt har lykkes."""
    bygget = any(j.get("conclusion") == "success" and j.get("name", "").rsplit("/", 1)[-1].strip() not in HJELPEJOBBER for j in jobber)
    return "rerun-failed-jobs" if bygget or not jobber else "rerun"


def jobber_i(run_id):
    return api(f"/actions/runs/{run_id}/jobs?per_page=100")["jobs"]


def merknader(job_id):
    return api(f"/check-runs/{job_id}/annotations")


def sjekk_run(run):
    """uten_maskin for en kjøring fra GitHub. Feiler aldri: kan vi ikke lese den, er svaret nei."""
    try:
        return uten_maskin(jobber_i(run["id"]), merknader)
    except Exception:  # noqa: BLE001
        return False


def tid(s):
    return dt.datetime.fromisoformat(s.replace("Z", "+00:00"))


def kandidater(runs, na):
    """Nyeste kjøring per workflow på main som er ferdig uten å lykkes, fersk nok og med forsøk igjen."""
    nyeste = {}
    for r in runs:
        if r.get("head_branch") == "main" and vaart(r) and (r["workflow_id"] not in nyeste or r["id"] > nyeste[r["workflow_id"]]["id"]):
            nyeste[r["workflow_id"]] = r
    return [r for r in nyeste.values()
            if r["status"] == "completed" and r.get("conclusion") in ("failure", "cancelled")
            and r.get("run_attempt", 1) < MAKS_FORSOK and na - tid(r["created_at"]) <= MAKS_ALDER]


def main():
    na = dt.datetime.now(dt.timezone.utc)
    runs = []
    for side in (1, 2, 3):
        biter = api(f"/actions/runs?branch=main&per_page=100&page={side}")["workflow_runs"]
        runs += biter
        if len(biter) < 100 or na - tid(biter[-1]["created_at"]) > MAKS_ALDER:
            break
    for r in kandidater(runs, na):
        if not sjekk_run(r):
            continue
        try:
            api(f"/actions/runs/{r['id']}/{hvordan(jobber_i(r['id']))}", "POST")
            print(f"::warning title=Startet igjen::{r['name']} (kjøring {r['id']}): GitHub fant ingen maskin. "
                  f"Forsøk {r.get('run_attempt', 1) + 1} av {MAKS_FORSOK}.")
        except Exception as e:  # noqa: BLE001
            print(f"::warning::Fikk ikke startet {r['id']} igjen ({type(e).__name__}: {e})")
    return 0


def selvtest():
    feil = []

    def sjekk(navn, fikk, ventet):
        print(f"{'✓' if fikk == ventet else '✗'} {navn}" + ("" if fikk == ventet else f": fikk {fikk}, ventet {ventet}"))
        if fikk != ventet:
            feil.append(navn)
    borte = {"message": "The job was not acquired by Runner of type hosted even after multiple attempts"}
    j = lambda i, k="failure", navn="", steg=(): {"id": i, "conclusion": k, "runner_name": navn, "steps": list(steg)}
    med = lambda *ider: (lambda i: [borte] if i in ider else [])
    sjekk("byggejobben fikk ingen maskin", uten_maskin([j(1, "success", "GitHub 1"), j(2)], med(2)), True)
    sjekk("avbrutt av GitHub uten maskin", uten_maskin([j(2, "cancelled")], med(2)), True)
    sjekk("kompileringsfeil er en feil", uten_maskin([j(2, "failure", "GitHub 2", [1])], med()), False)
    sjekk("en ekte feil ved siden av: ikke start igjen", uten_maskin([j(2), j(3, "failure", "torsmbp", [1])], med(2)), False)
    sjekk("avbrutt av en nyere push", uten_maskin([j(2, "cancelled")], med()), False)
    sjekk("grønt", uten_maskin([j(1, "success", "GitHub 1")], med()), False)
    n = lambda navn, k: {"name": navn, "conclusion": k}
    velg = n("bygg / velg-maskin", "success")
    sjekk("byggejobben gikk aldri: hele kjøringen, maskinen velges på nytt", hvordan([velg, n("bygg / testflight", "failure")]), "rerun")
    sjekk("maskinvalget fikk ingen maskin: hele kjøringen", hvordan([n("bygg / velg-maskin", "failure"), n("bygg / testflight", "skipped")]), "rerun")
    sjekk("bygget lyktes, bare vakta mangler: aldri samme byggnummer to ganger",
          hvordan([velg, n("bygg / mac-vakt", "failure"), n("bygg / testflight", "success")]), "rerun-failed-jobs")
    sjekk("bygg lyktes, opplastingen mangler (voidlink)", hvordan([n("bygg", "success"), n("last-opp", "failure")]), "rerun-failed-jobs")
    sjekk("fikk ikke jobbene: forsiktig", hvordan([]), "rerun-failed-jobs")
    na = dt.datetime(2026, 12, 25, 12, 0, tzinfo=dt.timezone.utc)
    r = lambda i, wf=1, forsok=1, k="failure", t="2026-12-25T11:00:00Z", gren="main", s="completed", fil="brev-ios.yml": {
        "path": ".github/workflows/" + fil, "id": i, "workflow_id": wf, "run_attempt": forsok, "conclusion": k, "created_at": t, "head_branch": gren, "status": s}
    ider = lambda *runs: sorted(x["id"] for x in kandidater(list(runs), na))
    sjekk("bare nyeste per workflow", ider(r(1), r(2, k="success")), [])
    sjekk("to workflows", ider(r(1), r(2, wf=2)), [1, 2])
    sjekk("nytt bygg går alt", ider(r(1), r(2, k=None, s="queued")), [])
    sjekk("høyst to nye forsøk", (ider(r(1, forsok=2)), ider(r(1, forsok=3))), ([1], []))
    sjekk("for gammelt", ider(r(1, t="2026-12-25T01:00:00Z")), [])
    sjekk("aldri Android eller venneapper", ider(r(1, fil="loft-android.yml"), r(2, wf=2, fil="marit-ios.yml")), [])
    sjekk("prøvegrener startes ikke igjen", ider(r(1, gren="prove/abc")), [])
    print("\nSelvtest: " + ("ALT OK" if not feil else f"{len(feil)} FEIL"))
    return 1 if feil else 0


if __name__ == "__main__":
    sys.exit(selvtest() if "--selvtest" in sys.argv else main())
