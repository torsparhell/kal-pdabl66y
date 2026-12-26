#!/usr/bin/env python3
"""Omfang for en kodegjennomgang (Tor 7.12.2026): hva er nytt siden forrige gjennomgang, og hva koster det å lese?

Den fulle gjennomgangen 6.–7.12.2026 leste hele repoet (4,7 MB, ca. 5,7 mill. tokens). Dette skriptet gjør at neste
gjennomgang bare leser det som er endret. Se GJENNOMGANG.md.

Bruk:
  python3 .github/scripts/gjennomgang-omfang.py <commit>            # tabell per app: filer, linjer, anslått tokens
  python3 .github/scripts/gjennomgang-omfang.py <commit> --skriv    # skriver også én diff per app til /tmp/gjennomgang/
  python3 .github/scripts/gjennomgang-omfang.py <commit> --filer    # lister de endrede filene per app

<commit> er sha-en i feiljakt_status id «gjennomgang» (Supabase). Klonen må ha historikk tilbake dit:
  git fetch --depth=300 origin main
"""
import collections, pathlib, subprocess, sys, tempfile
sys.path.insert(0, __import__("os").path.dirname(__import__("os").path.abspath(__file__)))
import tegnsett  # noqa: E402,F401 – UTF-8 også på Windows-PC-en (26.12.2026)

ROT = pathlib.Path(__file__).resolve().parents[2]
# 26.12.2026 (funn gj-oppsett-omfang-utelater-filer): Brev for Windows (C#/XAML), Windows-skript og .mjs var ikke med – 112 filer
# og 4352 linjer ble aldri lest. Det som fortsatt hoppes over, skrives nå ut med antall, så ingenting forsvinner stille.
KODE = (".swift", ".kt", ".kts", ".ts", ".js", ".mjs", ".cjs", ".html", ".css", ".py", ".sh", ".ps1", ".psm1", ".cs", ".xaml", ".csproj",
        ".yml", ".yaml", ".sql")
HOPP = ("design/", "vendor/", "node_modules/", "/build/", ".xcodeproj/", "patchnotes.json")
KONTEKST = 10            # linjer rundt hver endring i diffen
TEGN_PER_TOKEN = 3.2     # norsk kode med æøå og lange navn


def git(*a):
    return subprocess.run(["git", "-c", "core.quotepath=false", "-C", str(ROT), *a], capture_output=True, text=True, encoding="utf-8",
                          errors="replace", check=True).stdout


def app(sti):
    d = sti.split("/")
    if d[0] == ".github":
        return ".github"
    if d[0] == "supabase":
        return "supabase"
    if d[0] == "felles":
        return "felles"
    return d[0].replace("-ios", "").replace("-mac", "").replace("-android", "").replace("-windows", "").replace("-web", "").replace("motelogg", "referat")


def del_opp(linjer):
    """numstat-linjer → (per app: filer og linjer, {filtype: antall} for det som IKKE er med)."""
    per = collections.defaultdict(lambda: {"filer": [], "inn": 0, "ut": 0})
    utelatt = collections.Counter()
    for l in linjer:
        inn, ut, sti = l.split("\t")
        if any(h in sti for h in HOPP):
            continue
        if inn == "-" or not sti.endswith(KODE):
            utelatt[pathlib.PurePosixPath(sti).suffix or pathlib.PurePosixPath(sti).name] += 1
            continue
        p = per[app(sti)]
        p["filer"].append(sti); p["inn"] += int(inn); p["ut"] += int(ut)
    return per, utelatt


def selvtest():
    feil = 0

    def sjekk(hva, fikk, ventet):
        nonlocal feil
        feil += fikk != ventet
        print(f"{'✓' if fikk == ventet else '✗'} {hva}" + ("" if fikk == ventet else f": fikk {fikk}, ventet {ventet}"))
    per, utelatt = del_opp(["10\t2\tbrev-windows/Brev.App/Hoved.xaml.cs", "5\t0\tbrev-windows/Brev.App/Hoved.xaml", "3\t1\tpc/oppsett.ps1",
                            "7\t0\ttester/nett/x_test.mjs", "4\t4\tbrev-ios/Brev/A.swift", "1\t1\tbrev-ios/README.md", "-\t-\tbrev-ios/ikon.png",
                            "9\t9\tchrome/vendor/stor.js"])
    sjekk("Brev for Windows er med, sammen med Brev", (sorted(per["brev"]["filer"]), per["brev"]["inn"]),
          (["brev-ios/Brev/A.swift", "brev-windows/Brev.App/Hoved.xaml", "brev-windows/Brev.App/Hoved.xaml.cs"], 19))
    sjekk("Windows-skript og .mjs er med", (per["pc"]["filer"], per["tester"]["filer"]), (["pc/oppsett.ps1"], ["tester/nett/x_test.mjs"]))
    sjekk("det som ikke leses, telles per filtype", dict(utelatt), {".md": 1, ".png": 1})
    print("\nSelvtest: " + ("ALT OK" if not feil else f"{feil} FEIL"))
    return 1 if feil else 0


def main():
    if "--selvtest" in sys.argv:
        sys.exit(selvtest())
    arg = [a for a in sys.argv[1:] if not a.startswith("--")]
    if not arg:
        sys.exit(__doc__)
    sha = arg[0]
    try:
        git("cat-file", "-e", sha + "^{commit}")
    except subprocess.CalledProcessError:
        sys.exit(f"Finner ikke {sha} i klonen. Kjør: git fetch --depth=300 origin main")
    linjer = git("diff", "--numstat", "--no-renames", f"{sha}..HEAD").splitlines()
    per, utelatt = del_opp(linjer)
    if not per:
        print("Ingen kodeendringer siden", sha); return
    skriv = "--skriv" in sys.argv
    ut = pathlib.Path(tempfile.gettempdir()) / "gjennomgang"   # /tmp finnes ikke på Windows
    if skriv:
        ut.mkdir(exist_ok=True)
    print(f"Endret siden {sha} ({git('log', '-1', '--format=%ci', sha).strip()[:16]}), {len(git('log', '--oneline', sha + '..HEAD').splitlines())} commits\n")
    print(f"{'App':<14}{'Filer':>6}{'+linjer':>9}{'-linjer':>9}{'Diff, tokens':>14}{'Hele filene':>13}")
    sum_d = sum_f = 0
    for navn in sorted(per, key=lambda n: -per[n]["inn"]):
        p = per[navn]
        diff = git("diff", f"-U{KONTEKST}", "--no-renames", f"{sha}..HEAD", "--", *p["filer"])
        t_diff = int(len(diff) / TEGN_PER_TOKEN)
        t_fil = int(sum((ROT / f).stat().st_size for f in p["filer"] if (ROT / f).exists()) / TEGN_PER_TOKEN)
        sum_d += t_diff; sum_f += t_fil
        print(f"{navn:<14}{len(p['filer']):>6}{p['inn']:>9}{p['ut']:>9}{t_diff:>14,}{t_fil:>13,}".replace(",", " "))
        if skriv:
            (ut / f"{navn}.diff").write_text(diff, encoding="utf-8")
        if "--filer" in sys.argv:
            for f in p["filer"]:
                print("    " + f)
    print(f"{'SUM':<14}{sum(len(p['filer']) for p in per.values()):>6}{sum(p['inn'] for p in per.values()):>9}"
          f"{sum(p['ut'] for p in per.values()):>9}{sum_d:>14,}{sum_f:>13,}".replace(",", " "))
    if utelatt:
        print("\nIKKE med (leses ikke som kode): " + ", ".join(f"{n} {t}" for t, n in utelatt.most_common(12))
              + ". Er en filtype med kode her, legg den i KODE øverst i skriptet.")
    print("\nLes diffen (kolonnen «Diff, tokens»), ikke hele filene. Regn ca. 2–3 ganger diff-tallet for hele gjennomgangen")
    print("(lesing + kontroll + rapport). Over ca. 300 000: si fra til Tor om kostnaden før du starter.")
    if skriv:
        print(f"Diffene ligger i {ut}/<app>.diff")


if __name__ == "__main__":
    main()
