#!/usr/bin/env python3
"""Start byggene en push fra GitHub Actions ikke starter selv (Tor 20.12.2026, kjøringene på API-kreditten).

  python3 .github/scripts/start-bygg.py <sha før endringen> [--vent] [--ut resultat.json]

En push gjort med GITHUB_TOKEN inne i en workflow starter ikke andre workflows (GitHub stopper det for å hindre
løkker). Kjøringen «feilmeldinger» retter feil og pusher fra GitHub, så dette skriptet finner hvilke workflows
endringen ville startet (on.push.paths for main) og starter dem med workflow_dispatch – det er lov med GITHUB_TOKEN.
--vent: venter til byggene er ferdige (høyst 60 min) og avslutter med 1 hvis noe feilet. Bruker ingen Claude-kvote.
Trenger GH_TOKEN (github.token med actions: write).

Bare jobbens EGNE commits (rettet 21.12.2026, funn ny-oppsett-1): før ble alt som var endret på main siden jobben startet
bygget, også det andre jobber og chatter hadde pushet (én rettejobb startet 18 workflows). Nå leses reflogen i denne klonen:
bare commits som er LAGET her (commit, cherry-pick, flyttet med rebase) og som står på origin/main, teller.
Avbrutt er ikke feilet: blir bygget vårt avbrutt (cancelled) fordi en annen pushet oppå, følger vi det nyeste bygget av samme
workflow i stedet. Finnes ikke noe nyere, er det «avbrutt» – verken grønt eller rødt, og Claude startes ikke på nytt for det.

  python3 .github/scripts/start-bygg.py --selvtest     (uten nett: oppdiktede commits og byggestatuser, før og etter)
"""
import fnmatch, glob, json, re, subprocess, sys, time

import yaml

REPO = "torsparhell/kal-pdabl66y"
HOPP = {"planlagt-claude.yml", "provebygg.yml"}


def gh(*args, sjekk=True):
    p = subprocess.run(["gh", *args], capture_output=True, text=True)
    if sjekk and p.returncode != 0:
        raise RuntimeError((p.stderr or p.stdout).strip()[-400:])
    return p.stdout


def glob_til_re(m):
    r, i = "", 0
    while i < len(m):
        if m.startswith("**", i):
            r += ".*"; i += 2
            if i < len(m) and m[i] == "/":
                i += 1
        elif m[i] == "*":
            r += "[^/]*"; i += 1
        elif m[i] == "?":
            r += "[^/]"; i += 1
        else:
            r += re.escape(m[i]); i += 1
    return re.compile("^" + r + "$")


def treffer(stier, filer):
    """GitHub-regelen: siste mønster som treffer bestemmer; «!» utelater."""
    for f in filer:
        inn = False
        for m in stier:
            neg = m.startswith("!")
            if glob_til_re(m[1:] if neg else m).match(f):
                inn = not neg
        if inn:
            return True
    return False


def workflows_for(filer):
    ut = []
    for wf in sorted(glob.glob(".github/workflows/*.yml")):
        navn = wf.rsplit("/", 1)[1]
        if navn in HOPP:
            continue
        try:
            d = yaml.safe_load(open(wf))
        except Exception:  # noqa: BLE001
            continue
        on = d.get("on", d.get(True)) or {}
        if not isinstance(on, dict) or "workflow_dispatch" not in on:
            continue
        push = on.get("push")
        if not isinstance(push, dict):
            continue
        greiner = push.get("branches")
        if greiner and not any(fnmatch.fnmatch("main", g) for g in greiner):
            continue
        stier = push.get("paths")
        if stier is None or treffer(stier, filer):
            ut.append(navn)
    return ut


# Reflog-linjer som betyr «denne commiten ble laget i denne klonen» (ikke hentet fra andre)
EGEN_HANDLING = re.compile(r"^(commit( \([a-z-]+\))?|cherry-pick|revert|.*\((pick|continue|reword|edit|squash|fixup)\)):")
IKKE_FEIL = ("cancelled", "skipped")


def egne_shaer(reflog):
    """reflog: linjer «<sha> <hva som skjedde>». Gir sha-ene som er laget her."""
    ut = set()
    for linje in reflog:
        sha, _, hva = linje.strip().partition(" ")
        if sha and EGEN_HANDLING.match(hva):
            ut.add(sha)
    return ut


def egne_filer(commits, egne):
    """commits: [(sha, [filer])] for alt nytt på main siden jobben startet. Bare filene i jobbens egne commits."""
    filer = []
    for sha, fl in commits:
        if sha in egne:
            filer += [f for f in fl if f not in filer]
    return filer


def vurder(runs):
    """runs: kjøringene av én workflow startet etter oss (alle hendelser). Gir (status, kjøring, fulgt).
    status: «venter», «avbrutt» (avbrutt uten noe nyere bygg – ikke en feil) eller GitHubs konklusjon (success, failure …).
    fulgt = True når vårt bygg ble avbrutt og svaret kommer fra et nyere bygg av samme workflow."""
    alle = sorted(runs, key=lambda x: (x.get("created_at") or "", x.get("id") or 0))
    i = next((n for n, r in enumerate(alle) if r.get("event") == "workflow_dispatch"), None)
    if i is None:
        return "venter", None, False
    min = alle[i]
    if min.get("status") != "completed":
        return "venter", min, False
    if min.get("conclusion") not in IKKE_FEIL:
        return min.get("conclusion"), min, False
    if i == len(alle) - 1:
        return "avbrutt", min, False
    siste = alle[-1]
    if siste.get("status") != "completed":
        return "venter", siste, True
    if siste.get("conclusion") in IKKE_FEIL:
        return "avbrutt", siste, True
    return siste.get("conclusion"), siste, True


# Apples tak på opplastinger per døgn: koden er bygget, og det finnes ingenting å rette (22.12.2026)
APPLE_TAK = re.compile(r"upload limit reached", re.I)


def feilutdrag(logg):
    """Feillinjene først, så slutten av loggen. Bare slutten holdt ikke: i Brev Mac 22.12.2026 sto selve feilen lenger opp enn
    de siste 6000 tegnene, og Claude fikk et utdrag uten den."""
    logg = logg.strip()
    if not logg:
        return ""
    linjer = []
    for l in logg.splitlines():
        kort = l.split("\t")[-1][:400]
        if re.search(r"##\[error\]|\berror:", l) and kort not in linjer:
            linjer.append(kort)
    return ("Feillinjer:\n" + "\n".join(linjer[-12:])[-2000:] + "\n\nSlutten av loggen:\n" if linjer else "") + logg[-900 if linjer else -3000:]


def git(*args):
    return subprocess.run(["git", *args], capture_output=True, text=True).stdout


def egne_endringer(fra):
    """(antall egne commits, antall andres commits, egne filer) på origin/main siden <fra>."""
    egne = egne_shaer(git("reflog", "show", "HEAD", "--format=%H %gs").splitlines())
    commits = []
    for sha in git("log", "--format=%H", f"{fra}..origin/main").split():
        fl = [f for f in git("diff-tree", "--no-commit-id", "--name-only", "-r", "-z", sha).split("\0") if f]
        commits.append((sha, fl))
    mine = sum(1 for sha, _ in commits if sha in egne)
    return mine, len(commits) - mine, egne_filer(commits, egne)


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    if sys.argv[1] == "--selvtest":
        return selvtest()
    fra = sys.argv[1]
    vent = "--vent" in sys.argv
    utfil = sys.argv[sys.argv.index("--ut") + 1] if "--ut" in sys.argv else None
    subprocess.run(["git", "fetch", "-q", "--depth=100", "origin", "main"], check=False)
    mine, andres, filer = egne_endringer(fra)
    if not filer:
        print(f"Ingen endringer på main fra denne jobben ({andres} commits fra andre) – ingenting å bygge.")
        return 0
    wfs = workflows_for(filer)
    print(f"{mine} egne commits ({andres} fra andre er ikke med), {len(filer)} endrede filer → starter: {', '.join(wfs) or 'ingen'}")
    startet = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() - 5))
    for wf in wfs:
        gh("workflow", "run", wf, "-R", REPO, "--ref", "main")
    if not vent or not wfs:
        return 0
    resultat, avbrutt = {}, []
    slutt = time.time() + 60 * 60
    time.sleep(30)
    while time.time() < slutt:
        ferdig = True
        resultat, avbrutt = {}, []
        for wf in wfs:
            runs = json.loads(gh("api", f"repos/{REPO}/actions/workflows/{wf}/runs?branch=main&created=>={startet}&per_page=30"))
            status, r, fulgt = vurder(runs.get("workflow_runs") or [])
            if status == "venter":
                ferdig = False
            elif status == "avbrutt":
                avbrutt.append(wf)
            else:
                resultat[wf] = {"konklusjon": status, "id": r["id"], "url": r["html_url"], "fulgt_nyere_bygg": fulgt}
        if ferdig:
            break
        time.sleep(30)
    feilet = {wf: v for wf, v in resultat.items() if v["konklusjon"] != "success"}
    mangler = [wf for wf in wfs if wf not in resultat and wf not in avbrutt]
    for wf in wfs:
        if wf in avbrutt:
            print(f"{wf}: avbrutt uten nyere bygg (ikke en feil)")
        else:
            v = resultat.get(wf, {})
            print(f"{wf}: {v.get('konklusjon', 'ikke ferdig')}{' (nyere bygg fulgt – vårt ble avbrutt)' if v.get('fulgt_nyere_bygg') else ''}")
    for wf, v in feilet.items():
        logg = gh("run", "view", str(v["id"]), "-R", REPO, "--log-failed", sjekk=False)
        v["apple_tak"] = bool(APPLE_TAK.search(logg))
        v["utdrag"] = feilutdrag(logg)
        if v.get("fulgt_nyere_bygg") and v["utdrag"].strip():
            v["utdrag"] = "(Nyere bygg med flere commits enn dine – rett bare feil i filer du selv endret.)\n" + v["utdrag"]
    if utfil:
        json.dump({"startet": wfs, "resultat": resultat, "feilet": feilet, "ikke_ferdig": mangler, "avbrutt": avbrutt},
                  open(utfil, "w"), ensure_ascii=False)
    # Ikke ferdig på 60 minutter er ikke grønt (gjennomgang 21.12.2026)
    return 1 if feilet or mangler else 0


def selvtest():
    """Uten nett: oppdiktede commits og byggestatuser. Viser hva skriptet gjorde før rettingen 21.12.2026, og nå."""
    feil = []

    def sjekk(navn, for_, etter, ventet):
        ok = etter == ventet
        print(f"{'✓' if ok else '✗'} {navn}\n    før:  {for_}\n    nå:   {etter}")
        if not ok:
            feil.append(f"{navn}: ventet {ventet}")

    # 1. Hvilke filer bygges: tre jobber pusher samtidig, bare c2 er vår
    commits = [("a1", ["brev-ios/Brev/A.swift"]), ("b1", ["ro-ios/Ro/B.swift", "almanakk-ios/Almanakk/K.swift"]),
               ("c2", ["loft-ios/Loft/C.swift"]), ("d1", ["felles/Sources/D.swift"])]
    reflog = ["c2 pull --rebase origin main (pick): Kodegjennomgang: loft", "d1 pull --rebase origin main (finish): returning to refs/heads/main",
              "c0 commit: Kodegjennomgang: loft", "d1 pull --rebase origin main (start): checkout d1", "f0 checkout: moving from x to main"]
    for_filer = [f for _, fl in commits for f in fl]          # git diff fra..origin/main = alt
    sjekk("filer som bygges når tre andre har pushet", for_filer, egne_filer(commits, egne_shaer(reflog)), ["loft-ios/Loft/C.swift"])
    sjekk("jobben pushet ingenting selv", for_filer, egne_filer(commits, egne_shaer(reflog[1:2] + reflog[3:])), [])
    sjekk("reflog: bare det som er laget her teller", "–",
          sorted(egne_shaer(["a commit: x", "b commit (amend): x", "c cherry-pick: x", "d rebase (pick): x", "e pull: Fast-forward",
                             "f reset: moving to origin/main", "g rebase (finish): returning to refs/heads/main", "h clone: from x"])),
          ["a", "b", "c", "d"])

    # 2. Byggestatus
    def gammel(runs):
        alle = sorted([r for r in runs if r["event"] == "workflow_dispatch"], key=lambda x: x["created_at"])[:3]
        r = alle[0] if alle else None
        if not r or r["status"] != "completed":
            return "venter"
        return "ok" if r["conclusion"] in ("success", "skipped") else "FEILET → Claude startes på nytt"

    def ny(runs):
        status, _, fulgt = vurder(runs)
        if status in ("venter", "avbrutt"):
            return status + (" på nyere bygg" if fulgt and status == "venter" else "")
        return ("ok" if status == "success" else "FEILET → Claude startes på nytt") + (" (nyere bygg)" if fulgt else "")

    def k(id_, tid, hendelse, status, konklusjon=None):
        return {"id": id_, "created_at": f"2026-12-21T13:{tid}Z", "event": hendelse, "status": status, "conclusion": konklusjon}

    tilfeller = [
        ("vårt bygg grønt", [k(1, "00:10", "workflow_dispatch", "completed", "success")], "ok"),
        ("vårt bygg rødt", [k(1, "00:10", "workflow_dispatch", "completed", "failure")], "FEILET → Claude startes på nytt"),
        ("avbrutt av en annens push, nyere bygg grønt",
         [k(1, "00:10", "workflow_dispatch", "completed", "cancelled"), k(2, "01:00", "push", "completed", "success")], "ok (nyere bygg)"),
        ("avbrutt, nyere bygg går ennå",
         [k(1, "00:10", "workflow_dispatch", "completed", "cancelled"), k(2, "01:00", "workflow_dispatch", "in_progress")], "venter på nyere bygg"),
        ("avbrutt, nyere bygg rødt",
         [k(1, "00:10", "workflow_dispatch", "completed", "cancelled"), k(2, "01:00", "push", "completed", "failure")],
         "FEILET → Claude startes på nytt (nyere bygg)"),
        ("avbrutt tre ganger på rad, det siste grønt",
         [k(1, "00:10", "workflow_dispatch", "completed", "cancelled"), k(2, "00:40", "workflow_dispatch", "completed", "cancelled"),
          k(3, "01:10", "workflow_dispatch", "completed", "cancelled"), k(4, "01:40", "push", "completed", "success")], "ok (nyere bygg)"),
        ("avbrutt for hånd, ikke noe nyere bygg", [k(1, "00:10", "workflow_dispatch", "completed", "cancelled")], "avbrutt"),
        ("ikke startet ennå", [], "venter"),
    ]
    for navn, runs, ventet in tilfeller:
        sjekk(navn, gammel(runs), ny(runs), ventet)
    print("\nSelvtest: " + ("ALT OK" if not feil else "FEIL – " + "; ".join(feil)))
    return 1 if feil else 0


if __name__ == "__main__":
    sys.exit(main())
