#!/usr/bin/env python3
"""Hjemme over nett: den ene kommandoen for alt som bare er endret i hjem-rn/ (Tor 28.12.2026: «alt jeg har bedt om er bare react og ikke nytt build»).

  Commit først, så:
  python3 .github/scripts/send-rn.py --bestilt "<det Tor skrev>" [--skisse "<det Tor valgte>"] [--punkter "bygget: …; mangler: …"]
  python3 .github/scripts/send-rn.py --prov        bare prøvene, ingenting sendes
  python3 .github/scripts/send-rn.py --tilbake     skjermene går tilbake til koden som gjaldt før

Kjører typesjekk og prøver, sjekker at koden passer appen som er ute (samme motor og bro), pusher til main, og venter til koden er lagt
ut (3–6 min). Sier hvilke skjermer som har byttet. Er noe endret utenfor hjem-rn/ som trengs på skjermen, må det et bygg til (send.py)."""
import json, os, pathlib, subprocess, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import tegnsett  # noqa: E402,F401

HER = pathlib.Path(__file__).resolve().parent
ROT = HER.parents[1]
RN = ROT / "hjem-rn"
FLYT = "hjem-rn-kode.yml"
LOV = ("hjem-rn/", ".github/", "design/", "supabase/")


def git(*a):
    return subprocess.run(["git", "-C", str(ROT), *a], capture_output=True, text=True)


def gh(*a):
    p = subprocess.run(["gh", *a], capture_output=True, text=True, cwd=ROT)
    return p.stdout.strip() if p.returncode == 0 else ""


def stopp(t):
    print(f"\n✗ IKKE SENDT: {t}")
    sys.exit(1)


def prov():
    if not (RN / "node_modules").exists():
        print("── npm ci", flush=True)
        if subprocess.run(["npm", "ci", "--no-audit", "--no-fund", "--ignore-scripts"], cwd=RN).returncode:
            stopp("fikk ikke hentet pakkene.")
    for navn, k in [("typesjekk", ["npx", "tsc", "--noEmit"]), *[(f"prøver: {p.parts[-3]}", ["bash", str(p)]) for p in sorted(RN.glob("*/prove/kjor.sh"))]]:
        print("──", navn, flush=True)
        r = subprocess.run(k, cwd=RN, capture_output=True, text=True)
        if r.returncode:
            print((r.stdout + r.stderr)[-3000:])
            stopp(f"{navn} er rød.")


def folg(etter):
    """Venter på kjøringen og skriver det Tor trenger å vite"""
    r, frist = None, time.time() + 15 * 60
    while time.time() < frist:
        l = json.loads(gh("run", "list", "--workflow", FLYT, "-L", "5", "--json", "databaseId,status,conclusion,headSha,createdAt,url") or "[]")
        r = next((x for x in l if etter(x)), None)
        if r and r["status"] == "completed":
            break
        time.sleep(12)
    if not r or r["status"] != "completed":
        print("Ikke ferdig ennå:", (r or {}).get("url", "kjøringen er ikke startet"))
        return 2
    for x in gh("run", "view", str(r["databaseId"]), "--log").splitlines():
        t = x.split("Z ", 1)[-1]
        if t.startswith(("Raden peker", "Tilbake til", "SKJERM:", "BEKREFTET", "Ingen skjerm", "##[error]")):
            print(t[:300])
    print("✓ Lagt ut:" if r["conclusion"] == "success" else "✗ Rødt:", r["url"])
    return 0 if r["conclusion"] == "success" else 1


def main():
    argv = sys.argv[1:]
    if "--tilbake" in argv:
        naa = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() - 5))
        if subprocess.run(["gh", "workflow", "run", FLYT, "-f", "hva=tilbake"], cwd=ROT).returncode:
            stopp("fikk ikke startet den.")
        time.sleep(8)
        sys.exit(folg(lambda x: x["createdAt"] >= naa))
    if "--prov" in argv:
        prov(); print("✓ Prøvene er grønne"); return
    if "--bestilt" not in argv:
        print(__doc__); sys.exit(2)
    if git("status", "--porcelain", "--untracked-files=no").stdout.strip():
        stopp("det er endringer som ikke er committet.")
    if git("pull", "-q", "--rebase", "origin", "main").returncode:
        stopp("fikk ikke hentet main (konflikt?).")
    filer = git("diff", "--name-only", "origin/main...HEAD").stdout.split()
    andre = [f for f in filer if not f.startswith(LOV) and not f.endswith(".md")]
    if andre:
        stopp("dette trenger et bygg (send.py): " + ", ".join(andre[:8]))
    motorfiler = [f for f in filer if f in ("hjem-rn/package-lock.json", "hjem-rn/app.json") or f.startswith("hjem-rn/skript/")]
    if motorfiler:
        # Bare en ren JavaScript-pakke gir samme motor (publiser/motor.py)
        ny = subprocess.run([sys.executable, str(RN / "publiser/motor.py")], capture_output=True, text=True).stdout.strip()
        git("worktree", "add", "-q", "--detach", "/tmp/rn-for", "origin/main")
        gml = subprocess.run([sys.executable, "/tmp/rn-for/hjem-rn/publiser/motor.py"], capture_output=True, text=True).stdout.strip()
        git("worktree", "remove", "--force", "/tmp/rn-for")
        if not gml or ny != gml:
            stopp("motoren er endret, og det trenger et bygg: " + ", ".join(motorfiler))
    prov()
    if subprocess.run([sys.executable, str(HER / "feil-sjekk.py"), "--nye", "hjem-rn", *argv], cwd=ROT).returncode:
        stopp("feilsjekken stoppet. Les hva den skrev over.")
    p = git("push", "origin", "HEAD:main")
    if p.returncode:
        stopp("pushen gikk ikke: " + p.stderr[-600:])
    sha = git("rev-parse", "HEAD").stdout.strip()
    print(f"✓ Pushet {sha[:8]}. Venter på at koden legges ut.", flush=True)
    sys.exit(folg(lambda x: x["headSha"] == sha))


if __name__ == "__main__":
    main()
