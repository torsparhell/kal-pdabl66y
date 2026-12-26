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
import collections, pathlib, subprocess, sys
sys.path.insert(0, __import__("os").path.dirname(__import__("os").path.abspath(__file__)))
import tegnsett  # noqa: E402,F401 – UTF-8 også på Windows-PC-en (26.12.2026)

ROT = pathlib.Path(__file__).resolve().parents[2]
KODE = (".swift", ".kt", ".kts", ".ts", ".js", ".html", ".py", ".sh", ".yml", ".yaml", ".sql")
HOPP = ("design/", "vendor/", "node_modules/", "/build/", ".xcodeproj/", "patchnotes.json")
KONTEKST = 10            # linjer rundt hver endring i diffen
TEGN_PER_TOKEN = 3.2     # norsk kode med æøå og lange navn


def git(*a):
    return subprocess.run(["git", "-c", "core.quotepath=false", "-C", str(ROT), *a], capture_output=True, text=True, check=True).stdout


def app(sti):
    d = sti.split("/")
    if d[0] == ".github":
        return ".github"
    if d[0] == "supabase":
        return "supabase"
    if d[0] == "felles":
        return "felles"
    return d[0].replace("-ios", "").replace("-mac", "").replace("-android", "").replace("-web", "").replace("motelogg", "referat")


def main():
    arg = [a for a in sys.argv[1:] if not a.startswith("--")]
    if not arg:
        sys.exit(__doc__)
    sha = arg[0]
    try:
        git("cat-file", "-e", sha + "^{commit}")
    except subprocess.CalledProcessError:
        sys.exit(f"Finner ikke {sha} i klonen. Kjør: git fetch --depth=300 origin main")
    linjer = git("diff", "--numstat", "--no-renames", f"{sha}..HEAD").splitlines()
    per = collections.defaultdict(lambda: {"filer": [], "inn": 0, "ut": 0})
    for l in linjer:
        inn, ut, sti = l.split("\t")
        if inn == "-" or not sti.endswith(KODE) or any(h in sti for h in HOPP):
            continue
        p = per[app(sti)]
        p["filer"].append(sti); p["inn"] += int(inn); p["ut"] += int(ut)
    if not per:
        print("Ingen kodeendringer siden", sha); return
    skriv = "--skriv" in sys.argv
    ut = pathlib.Path("/tmp/gjennomgang")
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
            (ut / f"{navn}.diff").write_text(diff)
        if "--filer" in sys.argv:
            for f in p["filer"]:
                print("    " + f)
    print(f"{'SUM':<14}{sum(len(p['filer']) for p in per.values()):>6}{sum(p['inn'] for p in per.values()):>9}"
          f"{sum(p['ut'] for p in per.values()):>9}{sum_d:>14,}{sum_f:>13,}".replace(",", " "))
    print("\nLes diffen (kolonnen «Diff, tokens»), ikke hele filene. Regn ca. 2–3 ganger diff-tallet for hele gjennomgangen")
    print("(lesing + kontroll + rapport). Over ca. 300 000: si fra til Tor om kostnaden før du starter.")
    if skriv:
        print(f"Diffene ligger i {ut}/<app>.diff")


if __name__ == "__main__":
    main()
