#!/usr/bin/env python3
"""Startpakke for en app-chat (Tor 18.12.2026).

    python3 .github/scripts/start.py <app>        f.eks. gjoreliste, brev, regnskap, mote, brev-windows, chrome
    python3 .github/scripts/start.py --tak        bare tegngrensene (kjøres av for_push.py; exit 1 når noe er over)
    python3 .github/scripts/start.py --alle       én linje per app: hvor mye en chat leser

Hvorfor: en app-chat leste ca. 120 000 tegn med regler før første kodelinje, og slankingene 1.12 og 12.12 vokste
tilbake på under en uke. Skriptet sier hva akkurat denne oppgaven trenger, og skriver ut «GJELDER NÅ» for appen.

INGENTING ER SKREVET FOR HÅND HER. Alt skriptet skriver ut er klippet ordrett fra designfilene, som er fasit:
  * «GJELDER NÅ»-seksjonen i appens DESIGN.md
  * hver seksjon som er NYERE enn sammendraget (står etter seksjonen i linja «Dekker til og med: …», eller har en
    dato i overskriften som er nyere enn den nyeste datoen i sammendraget) – så en ny beslutning ikke kan bli
    borte selv om noen glemmer å rette sammendraget
Har en app ikke «GJELDER NÅ», sier skriptet at hele fila må leses. Ingen regel slettes eller skrives om av skriptet.

Tegngrensene står i design/start-tak.json. Øk dem ikke uten Tors ja.
"""
import json, pathlib, re, sys
sys.path.insert(0, __import__("os").path.dirname(__import__("os").path.abspath(__file__)))
import tegnsett  # noqa: E402,F401 – UTF-8 også på Windows-PC-en (26.12.2026)

ROT = pathlib.Path(__file__).resolve().parents[2]
TAK = ROT / "design" / "start-tak.json"
DATO = re.compile(r"(?<![\d.])(\d{1,2})\.(\d{1,2})(?:\.(20\d{2}))?(?!\.?\d)")
OVERSKRIFT = re.compile(r"^## (.+)$", re.M)


def tegn(sti):
    return len((ROT / sti).read_text(encoding="utf-8")) if (ROT / sti).exists() else 0


def datoer(tekst, aar):
    """Datoer i teksten som (år, måned, dag). d.m uten år får året til nærmeste fulle dato i fila."""
    ut = []
    for d, m, y in DATO.findall(tekst):
        d, m = int(d), int(m)
        if 1 <= d <= 31 and 1 <= m <= 12:
            ut.append((int(y) if y else aar, m, d))
    return ut


def seksjoner(tekst):
    """[(overskrift, startlinje, sluttlinje, kropp)] for hver ##-seksjon. Linjene er 1-baserte, som i Read."""
    treff = list(OVERSKRIFT.finditer(tekst))
    ut = []
    for i, m in enumerate(treff):
        slutt = treff[i + 1].start() if i + 1 < len(treff) else len(tekst)
        start_l = tekst.count("\n", 0, m.start()) + 1
        slutt_l = tekst.count("\n", 0, slutt) + (0 if tekst[:slutt].endswith("\n") else 1)
        ut.append((m.group(1).strip(), start_l, slutt_l, tekst[m.start():slutt].rstrip() + "\n"))
    return ut


def del_opp(sti):
    """(gjelder_naa eller None, [nyere seksjoner], alle seksjoner) for én designfil."""
    tekst = (ROT / sti).read_text(encoding="utf-8")
    sek = seksjoner(tekst)
    gi = next((i for i, s in enumerate(sek) if "GJELDER NÅ" in s[0]), None)
    if gi is None:
        return None, [], sek
    gn = sek[gi]
    fulle = [int(y) for _, _, y in DATO.findall(tekst) if y]
    aar = max(fulle) if fulle else 2026
    nyere = []
    merke = re.search(r"^Dekker til og med:\s*(.+?)\s*$", gn[3], re.M)
    grense = None
    if merke:
        grense = next((i for i, s in enumerate(sek) if s[0].startswith(merke.group(1))), None)
    if grense is not None:
        nyere = [s for i, s in enumerate(sek) if i > grense and i != gi]
    else:
        nyeste = max(datoer(gn[0] + gn[3], aar), default=(0, 0, 0))
        for i, s in enumerate(sek):
            if i == gi:
                continue
            d = [x for x in datoer(s[0], aar)]
            if d and max(d) > nyeste:
                nyere.append(s)
    return gn, nyere, sek


def designfiler(app):
    """Appens mappe og designfiler. «brev» → brev-ios; «brev-windows» og «chrome» → mappa selv."""
    for mappe in (app, app + "-ios"):
        if (ROT / mappe).is_dir() and sorted((ROT / mappe).glob("DESIGN*.md")):
            filer = sorted(p.relative_to(ROT).as_posix() for p in (ROT / mappe).glob("DESIGN*.md"))
            hoved = mappe + "/DESIGN.md"
            return mappe, ([hoved] if hoved in filer else []) + [f for f in filer if f != hoved]
    return None, []


def tak():
    return json.loads(TAK.read_text(encoding="utf-8")) if TAK.exists() else {}


def tak_sjekk():
    """Linjer for alt som er over taket. Tom liste = alt i orden."""
    t = tak()
    over = []
    for sti, grense in t.get("filer", {}).items():
        n = tegn(sti)
        if n > grense:
            over.append(f"{sti} er {n} tegn, taket er {grense}")
    std = t.get("gjelder_naa", 6500)
    unntak = t.get("gjelder_naa_unntak", {})
    for p in sorted(ROT.glob("*/DESIGN*.md")):
        sti = p.relative_to(ROT).as_posix()
        gn, _, _ = del_opp(sti)
        if gn and len(gn[3]) > unntak.get(sti, std):
            over.append(f"«GJELDER NÅ» i {sti} er {len(gn[3])} tegn, taket er {unntak.get(sti, std)}")
    return over


TAK_HJELP = """Gjør plass uten at noe forsvinner (Tor 18.12.2026: ingen regel får forsvinne):
  * «GJELDER NÅ» er et sammendrag: skriv punktet kortere og la detaljene stå i seksjonen under (pek på den).
  * CLAUDE.md, BYGG.md og design/*.md: flytt bakgrunn og historikk ORDRETT til fila det hører hjemme i
    (appens README/DESIGN, design/ENDRINGSLOGG.md) og legg igjen én linje om når den skal leses.
  * Slå en ny regel sammen med den den utvider, og behold Tors dato.
  * Aldri kutt eller skriv om Tors regler for å få plass. Øk ikke taket i design/start-tak.json uten Tors ja."""


def vis(app):
    mappe, filer = designfiler(app)
    if not mappe:
        print(f"Fant ingen designfil for «{app}». Prøv mappenavnet (f.eks. gjoreliste, brev, brev-windows, chrome).")
        print("Appen har da ingen egne designvalg ennå: følg CLAUDE.md, og lag <app>-ios/DESIGN.md ved første designvalg.")
        return 0
    ios, smak, bygg = tegn("design/IOS-DESIGNREGLER.md"), tegn("design/TORS-SMAK.md"), tegn("BYGG.md")
    print(f"START FOR {mappe} – klippet ordrett fra kildene nå, ingenting er skrevet for hånd")
    print()
    print("LES FØR DU BEGYNNER (har du ikke alt gjort det):")
    print("  * CLAUDE.md i repoet, config chat og config chat-apper, og ctx p-<app> for appen (STATUS NÅ)")
    print()
    print("SYNES ENDRINGEN PÅ SKJERMEN? (ny eller endret skjerm, knapp, tekst, farge, rekkefølge, animasjon, oppførsel Tor merker)")
    print("  NEI (ren retting i logikk, synk, database, bygg): les IKKE designfilene. Det under holder.")
    print(f"  JA eller USIKKER: les design/IOS-DESIGNREGLER.md ({ios} tegn) og design/TORS-SMAK.md ({smak} tegn),")
    print("     og «GJELDER NÅ» for skjermen du endrer (linjene står under). Ny skjerm eller redesign: tegnet skisse først.")
    print("  Historikken under «GJELDER NÅ» i designfilene: bare når sammendraget ikke svarer, eller Tor spør hvorfor.")
    print(f"  BYGG.md ({bygg} tegn): bare når et bygg feiler eller du lager en ny workflow. Kommandoene før push står i CLAUDE.md.")
    print()
    lest = 0
    for n, sti in enumerate(filer):
        gn, nyere, sek = del_opp(sti)
        hele = tegn(sti)
        if gn is None:
            print(f"--- {sti} ({hele} tegn) har ikke «GJELDER NÅ». Synes endringen på skjermen: les HELE fila. ---")
            continue
        if n == 0:
            print(f"--- GJELDER NÅ for hele appen: {sti} linje {gn[1]}–{gn[2]} (fila er {hele} tegn, les ikke resten uten grunn) ---")
            print(gn[3])
            lest += len(gn[3])
            for s in nyere:
                print(f"--- NYERE ENN SAMMENDRAGET, ordrett fra {sti} linje {s[1]}–{s[2]}. Rett «GJELDER NÅ» når du likevel endrer fila. ---")
                print(s[3])
                lest += len(s[3])
        else:
            ekstra = "".join(f"; nyere seksjon linje {s[1]}–{s[2]} «{s[0][:40]}»" for s in nyere)
            print(f"--- {sti}: les bare når du endrer den skjermen – «GJELDER NÅ» er linje {gn[1]}–{gn[2]} ({len(gn[3])} av {hele} tegn){ekstra} ---")
    print()
    print(f"Skrevet ut her: {lest} tegn. Leste du alle designfilene for appen i sin helhet, ville det vært {sum(tegn(f) for f in filer)} tegn.")
    over = tak_sjekk()
    if over:
        print()
        print("OVER TAKET (for_push.py stopper pushen til det er rettet):")
        for l in over:
            print("  * " + l)
    return 0


def alle():
    for p in sorted(ROT.glob("*/DESIGN.md")):
        mappe, filer = designfiler(p.parent.name)
        gn, nyere, _ = del_opp(filer[0])
        start = (len(gn[3]) + sum(len(s[3]) for s in nyere)) if gn else tegn(filer[0])
        print(f"{mappe:16} startpakke {start:6} tegn | alle designfilene {sum(tegn(f) for f in filer):6} tegn" + ("" if gn else " | mangler «GJELDER NÅ»"))
    felles = tegn("CLAUDE.md")
    print(f"Felles for alle app-chatter: CLAUDE.md {felles} tegn (+ config chat og chat-apper i databasen).")
    return 0


if __name__ == "__main__":
    a = sys.argv[1:]
    # Sperren mot å pushe appkode uten sjekkene (.githooks/pre-push, Tor 25.12.2026). Bare i chatter og på Tors maskiner.
    import os, subprocess
    if not os.environ.get("GITHUB_ACTIONS"):
        subprocess.run(["git", "-C", str(ROT), "config", "core.hooksPath", ".githooks"], capture_output=True)
    if a[:1] == ["--tak"]:
        over = tak_sjekk()
        for l in over:
            print("OVER TAKET: " + l)
        if over:
            print(TAK_HJELP)
        sys.exit(1 if over else 0)
    if a[:1] == ["--alle"]:
        sys.exit(alle())
    if not a:
        print(__doc__)
        sys.exit(2)
    sys.exit(vis(a[0]))
