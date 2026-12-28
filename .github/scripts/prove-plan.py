#!/usr/bin/env python3
"""Hvilke Apple-apper et prøvebygg skal kompilere (Tor 18.12.2026: «sett opp prøvebuilds for alt mac og iphone»).

Leser de endrede filene (én per linje på stdin) og hver <app>-ios.yml / <app>-mac.yml: en app er med når en endret fil
treffer `paths:` i appens egen workflow – samme regel som bestemmer hva som bygges på main. prosjekt og scheme hentes
fra workflowen (feltene under with: – før 28.12.2026 PROJECT og SCHEME). Skriver matrisen som JSON til $GITHUB_OUTPUT (apper=...) og en liste til $GITHUB_STEP_SUMMARY.
Moonbum (voidlink-ios) er ikke med: kildekoden ligger i forken og hentes først i det vanlige bygget.
"""
import glob, json, os, re, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import workflow_stier

UTELAT = {"voidlink-ios"}
# Filene testene i tester/ kan berøres av (tester/kjor.sh --endret velger hvilke moduler). Endres bare tester/, kjøres de også.
TESTER = re.compile(r"^(felles/(Sources|Package|Kalender/|KalenderSkjermerMac/|Handle/|Regnskap/|Epost/|Pausespill/)"
                    r"|(almanakk|gjoreliste|budsjett|mote|regnskap|brev|jobb|hjem|ny1)-(ios|mac)/.*\.swift$|tester/(?!edge/))")
EDGE = re.compile(r"^((regnskap|budsjett)-ios/supabase/|supabase/functions/|tester/edge/)")


def les(fil):
    """(PROJECT, SCHEME, paths) fra appens egen workflow."""
    tekst = open(fil, encoding="utf-8").read()
    prosjekt = re.search(r"^\s+(?:PROJECT|prosjekt):\s*(\S+)", tekst, re.M)
    skjema = re.search(r"^\s+(?:SCHEME|scheme):\s*(\S+)", tekst, re.M)
    push = workflow_stier.les(fil)[1] or {}
    return (prosjekt.group(1) if prosjekt else None), (skjema.group(1) if skjema else None), push.get("paths") or []


def android(filer):
    """Android-appene endringen berører, med mappe og Gradle-versjon fra appens egen workflow (25.12.2026)."""
    ut = []
    for fil in sorted(glob.glob(".github/workflows/*-android.yml")):
        app = os.path.basename(fil)[:-4]
        tekst = open(fil, encoding="utf-8").read()
        gradle = re.search(r'gradle-version:\s*"?([0-9.]+)', tekst)
        paths = [p for p in (workflow_stier.les(fil)[1] or {}).get("paths") or [] if not p.lstrip("!").startswith(".github/")]
        if gradle and os.path.isdir(app) and paths and workflow_stier.treffer(filer, paths):
            ut.append({"app": app, "gradle": gradle.group(1)})
    return ut


def main():
    filer = [l.strip() for l in sys.stdin if l.strip()]
    apper = []
    for fil in sorted(glob.glob(".github/workflows/*-ios.yml") + glob.glob(".github/workflows/*-mac.yml")):
        app = os.path.basename(fil)[:-4]
        if app in UTELAT:
            continue
        prosjekt, skjema, paths = les(fil)
        if not (prosjekt and skjema and paths):
            continue
        # Workflowen selv teller ikke (en endret <app>.yml skal ikke prøvebygge alt)
        paths = [p for p in paths if not p.startswith(".github/")]
        if workflow_stier.treffer(filer, paths):
            apper.append({"app": app, "prosjekt": prosjekt, "skjema": skjema,
                          "plattform": "iOS" if app.endswith("-ios") else "macOS"})
    # Swift-testene er en jobb på linje med appene (Tor 22.12.2026: testene kjører i hvert prøvebygg), så de følger med når
    # kjøringen deles eller flyttes. Edge-testene går på Linux.
    berorte = [f for f in filer if TESTER.match(f)]
    if berorte:
        apper.append({"app": "tester", "filer": "\n".join(berorte[:400])})
    edge = any(EDGE.match(f) for f in filer)
    print(json.dumps(apper, ensure_ascii=False, indent=1))
    ut = os.environ.get("GITHUB_OUTPUT")
    if ut:
        with open(ut, "a") as f:
            f.write("apper=" + json.dumps(apper) + "\n")
            f.write("antall=" + str(len(apper)) + "\n")
            f.write("edge=" + ("true" if edge else "false") + "\n")
            f.write("android=" + json.dumps(android(filer)) + "\n")
    sammendrag = os.environ.get("GITHUB_STEP_SUMMARY")
    if sammendrag:
        with open(sammendrag, "a") as f:
            f.write("Prøvebygg: " + (", ".join(a["app"] for a in apper + android(filer)) or "ingen apper endret") + (", edge-tester" if edge else "") + "\n")


if __name__ == "__main__":
    main()
