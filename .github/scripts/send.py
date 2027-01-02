#!/usr/bin/env python3
"""Ett push-skript (Tor 25.12.2026): sjekkene og prøvebygget kan ikke glemmes. Brukes av Chat og Code for appkode.

  Commit først, så (versjonsnummeret økes av skriptet for alt pushen bygger; --stor ved noe stort nytt):
  python3 .github/scripts/send.py <app> [<app> …] --bestilt "<det Tor skrev>" --punkter "bygget: …; halvveis: …; mangler: …"
      [--skisse "<det Tor valgte>"] [--bare-kode] [--stor] [--ikke-push] [--uten-bygg] [--mote macbook|vent|github]

--mote: Tors svar når skriptet stoppet fordi han sitter i møte (2.1.2027, BYGG-MACBOOK.md øverst). Bruk det aldri uten at han har svart.

--uten-bygg: bare byggeoppsettet er endret (28.12.2026). Alle sjekkene og prøvebygget kjøres, men ingen ny utgave lages eller sendes ut.

<app> er mappa, f.eks. brev-ios brev-mac. Stopper ved første røde sjekk, og pusher ikke til main.
Får prøvebygget ikke noe svar (kø, GitHub nede), pushes det likevel, som før (BYGG.md «Prøvebygg før push»).
"""
import os, pathlib, subprocess, sys
sys.path.insert(0, __import__("os").path.dirname(__import__("os").path.abspath(__file__)))
import tegnsett  # noqa: E402,F401 – UTF-8 også på Windows-PC-en (26.12.2026)
import versjon_synk  # noqa: E402
import workflow_stier  # noqa: E402

HER = pathlib.Path(__file__).resolve().parent
ROT = HER.parents[1]


def git(*a):
    return subprocess.run(["git", "-C", str(ROT), *a], capture_output=True, text=True)


def kjor(skript, *a):
    print(f"── {skript} {' '.join(x for x in a[:3])}", flush=True)
    return subprocess.run([sys.executable, str(HER / skript), *a], cwd=ROT).returncode


def stopp(hvorfor):
    print(f"\n✗ IKKE PUSHET: {hvorfor}")
    sys.exit(1)


def hent_main():
    if git("pull", "-q", "--rebase", "origin", "main").returncode != 0:
        stopp("fikk ikke hentet main (konflikt?). Rydd opp og kjør igjen.")


def ok_versjoner(stor):
    """Hvert bygg får nytt versjonsnummer (Tor 27.12.2026). Gjøres rett før push, etter siste rebase."""
    filer = git("diff", "--name-only", "origin/main...HEAD").stdout.split()
    apper = sorted({w.removesuffix(".yml") for w in workflow_stier.workflows_for(filer, bare_med_stier=True)})
    endret, linjer = versjon_synk.ok(ROT, apper, lambda f: git("show", f"origin/main:{f}").stdout, stor)
    if not endret:
        return
    git("add", *endret)
    # Maskinvalget leses fra siste commit i pushen, og det er denne
    logg = git("log", "--format=%B", "origin/main..HEAD").stdout
    merke = "".join(f" {m}" for m in ("[ikke-mac]", "[bare-mac]", *MOTE.values()) if m in logg)
    if git("commit", "-q", "-m", "Versjon: " + ", ".join(linjer) + merke).returncode != 0:
        stopp("fikk ikke committet nytt versjonsnummer.")
    print("✓ Nytt versjonsnummer: " + ", ".join(linjer))


MOTE = {"macbook": "[mote-mac]", "github": "[mote-github]"}


def motevalg(argv):
    """Tar --mote <valg> ut av argv. Gir (valget eller None, resten)."""
    if "--mote" not in argv:
        return None, argv
    i = argv.index("--mote")
    valg = argv[i + 1] if i + 1 < len(argv) else ""
    if valg not in (*MOTE, "vent"):
        stopp("--mote må være macbook, vent eller github (det Tor svarte).")
    return valg, argv[:i] + argv[i + 2:]


def merk_mote(valg):
    """Tors valg følger pushen som et merke i en tom commit: maskinvalget leser det fra siste commit (velg-maskin.py)."""
    logg = git("log", "--format=%B", "origin/main..HEAD").stdout
    for m in MOTE.values():
        if m in logg and m != MOTE[valg]:
            stopp(f"commitene har alt merket {m} fra et tidligere valg. Fjern den commiten (git rebase) og kjør igjen.")
    if MOTE[valg] not in logg and git("commit", "-q", "--allow-empty", "-m", f"Møtevalg (Tor): bygg {'på MacBooken' if valg == 'macbook' else 'hos GitHub denne ene gangen'} {MOTE[valg]}").returncode != 0:
        stopp("fikk ikke laget commiten med Tors møtevalg.")


def main():
    argv = sys.argv[1:]
    mote, argv = motevalg(argv)
    ikke_push = "--ikke-push" in argv
    stor = "--stor" in argv
    uten_bygg = "--uten-bygg" in argv
    argv = [a for a in argv if a not in ("--ikke-push", "--stor", "--uten-bygg")]
    apper = []
    while argv and not argv[0].startswith("--"):
        apper.append(argv.pop(0).rstrip("/"))
    if not apper or "--bestilt" not in argv:
        print(__doc__)
        sys.exit(2)
    if git("status", "--porcelain", "--untracked-files=no").stdout.strip():
        stopp("det er endringer som ikke er committet.")
    hent_main()
    if mote == "vent":
        print("✓ Tor valgte å vente: INGENTING er pushet. Kjør send.py på nytt uten --mote når møtet er slutt (sett ÉN send_later til da).")
        return
    if mote:
        merk_mote(mote)
    for a in apper:
        if (a.endswith("-ios") or a == "brev-mac" or a.endswith("-windows")) and kjor("design-sjekk.py", a, *argv):
            stopp(f"designsjekken for {a} er rød.")
    if kjor("feil-sjekk.py", "--nye", *apper, *argv):
        stopp("feilsjekken stoppet. Les hva den skrev over.")
    svar = kjor("prove.py")
    if svar == 1:
        stopp("prøvebygget er rødt.")
    if svar == 3:
        stopp("Tor sitter i møte. Spør ham (se over), og kjør send.py igjen med --mote macbook | vent | github.")
    if svar != 0:
        print("! Prøvebygget ga ikke noe svar. Pusher som før; det vanlige bygget kompilerer.")
    if ikke_push:
        print("✓ Alt sjekket. --ikke-push: ingenting pushet til main.")
        return
    hent_main()
    if uten_bygg:   # til slutt, for [skip ci] i siste commit hadde ellers stoppet prøvebygget også
        if git("commit", "-q", "--allow-empty", "-m", "Bare byggeoppsett, ingen nye utgaver [skip ci]").returncode != 0:
            stopp("fikk ikke laget commiten som hindrer nye utgaver.")
    else:
        ok_versjoner(stor)
    os.environ["KAL_SEND"] = "1"   # forbi sperren i .githooks/pre-push: sjekkene er kjørt
    p = git("push", "origin", "HEAD:main")
    if p.returncode != 0:
        stopp("pushen til main ble avvist: " + p.stderr.strip()[-300:])
    print(f"\n✓ PUSHET til main ({git('rev-parse', '--short', 'HEAD').stdout.strip()}).")
    # Går ved siden av og holder aldri igjen versjonen (BYGG.md «Send først, prøv ved siden av»)
    if "hjem-ios" in apper and not uten_bygg and kjor("hjem-ipad.py", "--start") == 0:
        print("→ iPad-prøven går (rundt 30 min). Si til Tor: «Prøvene går fortsatt, den kan krasje». Svaret: python3 .github/scripts/hjem-ipad.py --svar")
    print(f"→ Chat: ÉN send_later med: python3 .github/scripts/bygg-status.py {' '.join(apper)}\n"
          "→ Code: python3 .github/scripts/byggevakt.py folg (i bakgrunnen).")


if __name__ == "__main__":
    main()
