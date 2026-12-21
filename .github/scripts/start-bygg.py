#!/usr/bin/env python3
"""Start byggene en push fra GitHub Actions ikke starter selv (Tor 20.12.2026, kjøringene på API-kreditten).

  python3 .github/scripts/start-bygg.py <sha før endringen> [--vent] [--ut resultat.json]

En push gjort med GITHUB_TOKEN inne i en workflow starter ikke andre workflows (GitHub stopper det for å hindre
løkker). Kjøringen «feilmeldinger» retter feil og pusher fra GitHub, så dette skriptet finner hvilke workflows
endringen ville startet (on.push.paths for main) og starter dem med workflow_dispatch – det er lov med GITHUB_TOKEN.
--vent: venter til byggene er ferdige (høyst 60 min) og avslutter med 1 hvis noe feilet. Bruker ingen Claude-kvote.
Trenger GH_TOKEN (github.token med actions: write).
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


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    fra = sys.argv[1]
    vent = "--vent" in sys.argv
    utfil = sys.argv[sys.argv.index("--ut") + 1] if "--ut" in sys.argv else None
    subprocess.run(["git", "fetch", "-q", "--depth=100", "origin", "main"], check=False)
    filer = subprocess.run(["git", "diff", "--name-only", fra, "origin/main"], capture_output=True, text=True).stdout.split()
    if not filer:
        print("Ingen endringer på main – ingenting å bygge.")
        return 0
    wfs = workflows_for(filer)
    print(f"{len(filer)} endrede filer → starter: {', '.join(wfs) or 'ingen'}")
    startet = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() - 5))
    for wf in wfs:
        gh("workflow", "run", wf, "-R", REPO, "--ref", "main")
    if not vent or not wfs:
        return 0
    resultat = {}
    slutt = time.time() + 60 * 60
    time.sleep(30)
    while time.time() < slutt:
        ferdig = True
        for wf in wfs:
            runs = json.loads(gh("api", f"repos/{REPO}/actions/workflows/{wf}/runs?event=workflow_dispatch&created=>={startet}&per_page=3"))
            # Den første kjøringen startet etter oss er vår (API-et gir nyeste først; sortér eksplisitt)
            alle = sorted(runs.get("workflow_runs") or [], key=lambda x: x.get("created_at") or "")
            r = alle[0] if alle else None
            if not r or r["status"] != "completed":
                ferdig = False
                continue
            resultat[wf] = {"konklusjon": r["conclusion"], "id": r["id"], "url": r["html_url"]}
        if ferdig:
            break
        time.sleep(30)
    feilet = {wf: v for wf, v in resultat.items() if v["konklusjon"] not in ("success", "skipped")}
    mangler = [wf for wf in wfs if wf not in resultat]
    for wf in wfs:
        print(f"{wf}: {resultat.get(wf, {}).get('konklusjon', 'ikke ferdig')}")
    for wf, v in feilet.items():
        v["utdrag"] = gh("run", "view", str(v["id"]), "-R", REPO, "--log-failed", sjekk=False)[-6000:]
    if utfil:
        json.dump({"startet": wfs, "resultat": resultat, "feilet": feilet, "ikke_ferdig": mangler}, open(utfil, "w"), ensure_ascii=False)
    # Ikke ferdig på 60 minutter er ikke grønt (gjennomgang 21.12.2026)
    return 1 if feilet or mangler else 0


if __name__ == "__main__":
    sys.exit(main())
