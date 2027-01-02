#!/usr/bin/env python3
"""Skjermbilde-gjennomgangen (Tor 22.12.2026). Brukes av workflowen skjermbilder-ios.yml, og av chatter for å starte den.

    python3 .github/scripts/skjermbilder.py start <app> [<app> …]   start for én eller flere apper (eller «alle») og vent ikke
    python3 .github/scripts/skjermbilder.py plan <apper>            (workflowen) lag matrisen
    python3 .github/scripts/skjermbilder.py forbered <app>          (workflowen) legg motoren og de oppdiktede dataene inn i appen

Appene står i .github/skjermbilder/apper.json. Hver app har <app>.swift i samme mappe med oppdiktede data og scenene.
«forbered» kjøres BARE på byggemaskinen: den kopierer Motor.swift og <app>.swift inn i appens kildemappe og tar bort
@main fra den ekte appen, så skjermbilde-appen starter i stedet. Ingenting av dette ligger i appmappene i repoet.
"""
import json, os, re, shutil, subprocess, sys
sys.path.insert(0, __import__("os").path.dirname(__import__("os").path.abspath(__file__)))
import tegnsett  # noqa: E402,F401 – UTF-8 også på Windows-PC-en (26.12.2026)

ROT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
MAPPE = os.path.join(ROT, ".github", "skjermbilder")
APPER = json.load(open(os.path.join(MAPPE, "apper.json")))


def velg(tekst):
    navn = [n.strip() for n in re.split(r"[,\s]+", tekst or "") if n.strip()]
    if not navn or navn == ["alle"]:
        return list(APPER)
    ukjent = [n for n in navn if n not in APPER]
    if ukjent:
        sys.exit(f"Ukjent app: {', '.join(ukjent)}. Finnes: {', '.join(APPER)}")
    return navn


def plan(tekst):
    apper = velg(tekst)
    ut = json.dumps([{"app": a} for a in apper])
    print(ut)
    if os.environ.get("GITHUB_OUTPUT"):
        with open(os.environ["GITHUB_OUTPUT"], "a") as f:
            f.write(f"apper={ut}\n")


def maskin():
    """MacBooken, med GitHub som reserve (Tor 28.12.2026): Tor i møte, [ikke-mac] i commit-meldingen, eller Macen av."""
    import importlib
    v = importlib.import_module("velg-maskin")
    try:
        if v.M.BARE_MACBOOK:      # prøveuka fra 2.1.2027 (BYGG.md): aldri GitHub og ingen vakt, også når «github» er krysset av
            sted, grunn = "mac", v.BARE_MAC_GRUNN
        elif os.environ.get("TIL_GITHUB") == "true":
            sted, grunn = "github", "flyttet fordi Macen forsvant underveis"
        elif "[ikke-mac]" in ((v.M.hent("/actions/runs/" + os.environ["RUN_ID"]).get("head_commit") or {}).get("message") or ""):
            sted, grunn = "github", "[ikke-mac] i commit-meldingen"
        elif v.i_mote():
            sted, grunn = "github", "Tor sitter i møte (kalenderen)"
        elif v.M.macer():
            sted, grunn = "mac", "Macen er på"
        else:
            sted, grunn = "github", "Macen er av eller uten nett"
    except Exception as e:  # noqa: BLE001
        sted, grunn = ("mac" if v.M.BARE_MACBOOK else "github"), f"fikk ikke sjekket Macen ({type(e).__name__}: {e})"
    print(f"Byggemaskin: {v.NAVN[sted]} – {grunn}")
    with open(os.environ.get("GITHUB_OUTPUT", "/dev/null"), "a") as f:
        # Én simulator om gangen på Macen (16 GB), den bygger ofte noe annet også
        f.write(f"runs_on={json.dumps(v.MERKER[sted])}\nparallelt={1 if sted == 'mac' else 3}\n"
                f"vakt={'nei' if v.M.BARE_MACBOOK else 'ja'}\n")


def vakt():
    """Forsvinner Macen underveis, startes bildene på nytt hos GitHub (28.12.2026: kjøringen ble stående). Høyst én gang:
    den nye kjøringen går på GitHub og har ingen vakt."""
    import importlib, time, urllib.request
    M = importlib.import_module("velg-maskin").M
    borte = ko = 0
    for _ in range(80):
        time.sleep(60)
        try:
            jobber = M.hent(f"/actions/runs/{os.environ['RUN_ID']}/jobs?per_page=100")["jobs"]
            if all(j["status"] == "completed" for j in jobber if "self-hosted" in j["labels"]):
                return print("Bildene er ferdige")
            # Macen kan stå som «på nett» uten å ta imot noe (28.12.2026), så ventetiden i køen teller også
            ko = ko + 1 if any(j["status"] == "queued" for j in jobber if "self-hosted" in j["labels"]) else 0
            borte = 0 if M.macer() else borte + 1
        except Exception as e:  # noqa: BLE001
            print(f"Fikk ikke sjekket ({type(e).__name__}: {e})")   # vet ikke: hverken borte eller tilbake
        if borte >= 4 or ko >= 8:
            data = {"ref": os.environ["REF"], "inputs": {"apper": ",".join(a["app"] for a in json.loads(os.environ["APPER"])),
                                                       "bare": os.environ.get("BARE", ""), "github": "true"}}
            urllib.request.urlopen(urllib.request.Request(
                f"{M.API}/actions/workflows/skjermbilder-ios.yml/dispatches", data=json.dumps(data).encode(), method="POST",
                headers={"Authorization": "Bearer " + os.environ["ACTIONS_TOKEN"], "Accept": "application/vnd.github+json",
                         "User-Agent": "skjermbilder"}), timeout=20)
            return print(f"Macen svarer ikke (borte {borte} min, i kø {ko} min): startet på nytt hos GitHub")


def forbered(app):
    if not os.environ.get("GITHUB_ACTIONS"):
        sys.exit("«forbered» endrer appens kildefiler og skal bare kjøres på byggemaskinen (GitHub Actions).")
    a = APPER[app]
    mal = os.path.join(ROT, a["kildemappe"])
    shutil.copy(os.path.join(MAPPE, "Motor.swift"), os.path.join(mal, "SkjermbildeMotor.swift"))
    shutil.copy(os.path.join(MAPPE, app + ".swift"), os.path.join(mal, "SkjermbildeScener.swift"))
    hoved = os.path.join(ROT, a["hovedfil"])
    kode = open(hoved, encoding="utf-8").read()
    ny, n = re.subn(r"(?m)^@main[ \t]*\n", "", kode)
    if n != 1:
        sys.exit(f"Fant {n} @main i {a['hovedfil']} – ventet nøyaktig én. Rett «hovedfil» i apper.json.")
    open(hoved, "w", encoding="utf-8").write(ny)
    with open(os.environ["GITHUB_ENV"], "a") as f:
        f.write(f"PROSJEKT={a['prosjekt']}\nSKJEMA={a['skjema']}\nBUNDLE={a['bundle']}\n")
    print(f"{app}: motoren og de oppdiktede dataene er lagt i {a['kildemappe']}, @main tatt ut av {a['hovedfil']}")


def start(apper):
    """Starter workflowen ved å pushe HEAD til grenen skjermbilder/<apper> (samme måte som prove.py)."""
    navn = velg(" ".join(apper))
    gren = "skjermbilder/" + ("alle" if len(navn) == len(APPER) and len(navn) > 1 else "+".join(navn))
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    from prove import uten_skip_ci   # [skip ci] øverst ville stoppet workflowen (25.12.2026)
    os.chdir(ROT)
    sha = uten_skip_ci(subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip())
    p = subprocess.run(["git", "push", "-q", "-f", "origin", f"{sha}:refs/heads/{gren}"], capture_output=True, text=True)
    if p.returncode != 0:
        sys.exit("Fikk ikke pushet grenen: " + (p.stderr or p.stdout).strip()[-300:] + "\n→ Vent to minutter og prøv én gang til.")
    sha = subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip()
    print(f"Startet skjermbilder for {', '.join(navn)} på grenen {gren} ({sha[:7]}).")
    print("Følg med:  gh run list --workflow skjermbilder-ios.yml -L 3")
    print("Hent bildene når den er ferdig:  gh run download <run-id> -D /tmp/skjermbilder")


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    if sys.argv[1] == "plan":
        plan(sys.argv[2] if len(sys.argv) > 2 else "")
    elif sys.argv[1] == "maskin":
        maskin()
    elif sys.argv[1] == "vakt":
        vakt()
    elif sys.argv[1] == "forbered":
        forbered(sys.argv[2])
    elif sys.argv[1] == "start":
        start(sys.argv[2:])
    else:
        sys.exit(__doc__)
