#!/usr/bin/env python3
"""Stopper ord og tall fra Elisabeth før de havner i det offentlige repoet (22.12.2026).

Regelen: aldri sitat fra meldingene hennes, tall, navn eller datoer fra kontoen hennes, eller noe om helsa hennes – verken i kode,
kommentarer, tester, patchnotes, dokumentasjon eller commit-meldinger. Skriv hva appen gjør. Testdata skal være tydelig oppdiktet.

  python3 .github/scripts/privat-sjekk.py [<basis>]   nye linjer og commit-meldinger siden basis (standard: origin/main)
  python3 .github/scripts/privat-sjekk.py --selvtest

Skriver bare fil, linje eller commit – aldri teksten, for byggeloggen er også offentlig. Finner de vanlige formene, ikke omskrivninger.
Kalles av for_push.py (chattene) og kontroll.py (byggejobbene til appene hennes).
"""
import pathlib, re, subprocess, sys
sys.path.insert(0, __import__("os").path.dirname(__import__("os").path.abspath(__file__)))
import tegnsett  # noqa: E402,F401 – UTF-8 også på Windows-PC-en (26.12.2026)

ROT = pathlib.Path(__file__).resolve().parents[2]
SITAT = [
    re.compile(r"Elisabeth(s ord)?\b[^«»\n]{0,30}:\s*[«“]"),            # navnet, kolon og sitat
    re.compile(r"[»”]\s*[(–-]+\s*Elisabeth\b"),                          # sitat fulgt av navnet i parentes eller etter tankestrek
    re.compile(r"\b([Hh]un|Elisabeth) (skrev|sa|sier|ba om|spurte|ønsket)\b[^«»\n.]{0,20}[«“]"),
]
# Tall fra kontoen (bare i commit-meldinger, der de har sneket seg inn i sjekklista)
KONTOTALL = re.compile(r"\b\d+\s+(?:\w+\s+){0,3}(?:i|på)\s+(?:kontoen|kontoen hennes|hennes konto)\b")
UNNTATT = (".github/scripts/privat-sjekk.py",)


def git(*a):
    return subprocess.run(["git", "-C", str(ROT), "-c", "core.quotepath=false", *a], capture_output=True, text=True, errors="ignore").stdout


def sitat(linje):
    return any(r.search(linje) for r in SITAT)


def funn(basis):
    ut, fil, nr = [], None, 0
    for l in git("diff", "-U0", "--no-color", basis).splitlines():
        if l.startswith("+++ "):
            fil = l[6:] if l.startswith("+++ b/") else None
        elif l.startswith("@@"):
            nr = int(re.search(r"\+(\d+)", l)[1])
        elif l.startswith("+"):
            if fil and fil not in UNNTATT and sitat(l[1:]):
                ut.append(f"{fil} linje {nr}")
            nr += 1
    for f in git("ls-files", "-o", "--exclude-standard").splitlines():
        if f in UNNTATT:
            continue
        try:
            for i, l in enumerate((ROT / f).read_text(encoding="utf-8").splitlines(), 1):
                if sitat(l):
                    ut.append(f"{f} linje {i}")
        except (OSError, UnicodeDecodeError):
            pass
    for c in git("log", "--format=%h", f"{basis}..HEAD").split():
        if any(sitat(l) or KONTOTALL.search(l) for l in git("show", "-s", "--format=%B", c).splitlines()):
            ut.append(f"commit-meldingen til {c}")
    return ut


def selvtest():
    ja = ["Elisabeth: «oppdiktet»", "Elisabeths ord 1.1.: «oppdiktet»", "// «oppdiktet» (Elisabeth 1.1.2026)", "Hun skrev «oppdiktet» i dag", "«oppdiktet» – Elisabeth"]
    nei = ["Tor 1.1.2026: «oppdiktet»", "Elisabeths data er hellige", "(Elisabeth ba om det 1.1.2026)", "skriver hun «prøv igjen»", "Elisabeths apper: retting"]
    feil = [x for x in ja if not sitat(x)] + [x for x in nei if sitat(x)]
    if not KONTOTALL.search("alle 3 ferdige saker i kontoen er med") or KONTOTALL.search("12 felt i koden"):
        feil.append("kontotall")
    print("Selvtest: " + ("ok" if not feil else f"FEIL {feil}"))
    return 1 if feil else 0


if __name__ == "__main__":
    if "--selvtest" in sys.argv:
        sys.exit(selvtest())
    f = funn(sys.argv[1] if len(sys.argv) > 1 else "origin/main")
    if f:
        print("STOPP: ser ut til å gjengi ord eller tall fra Elisabeth (repoet er offentlig). Skriv nøytralt hva appen gjør:\n" + "\n".join("   " + x for x in f))
        sys.exit(1)
    print("Ingen sitater eller kontotall fra Elisabeth i endringen.")
