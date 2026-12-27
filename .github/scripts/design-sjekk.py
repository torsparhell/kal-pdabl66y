#!/usr/bin/env python3
"""Designsjekk for Tors iOS-apper (Tor 30.11.2026), og fra 20.12.2026 også Brev Mac og Brev Windows.

Kjøres i hver iOS-workflow før bygget. Stopper bygget hvis koden bryter
designreglene i design/IOS-DESIGNREGLER.md.

To slags regler:
  * forbudt: mønsteret skal aldri finnes (bygget stopper ved første treff).
  * sperre:  mønsteret finnes fra før i noen apper. Antallet per app står i
             design/sjekk-grunnlinje.json og kan bare gå NED. Går det opp,
             stopper bygget. Går det ned, skal grunnlinja senkes i samme commit.
             Fra 22.12.2026 også «knappe-pille»: Label i en knapp med ramme (iPhone, Mac og felles). Unntak: // sjekk-ok: <grunn>.
  * påkrevd: mønsteret MÅ finnes i appen (for eksempel systemets fanelinje i Jobb).

Bruk:
  python3 .github/scripts/design-sjekk.py jobb-ios          # sjekk én app
  python3 .github/scripts/design-sjekk.py --alle            # sjekk alle
  python3 .github/scripts/design-sjekk.py --senk jobb-ios   # senk grunnlinja etter opprydding

Mac og Windows (Tor 20.12.2026: «sett opp designsjekken for brev på Mac og Windows så jeg slipper elipsene»):
  * brev-mac (Swift): bare regelen «kutter tekst» – de andre reglene gjelder søylen og skjermene på iPhone Duo.
  * brev-windows (C#/XAML): «kutter tekst (Windows)» – TextTrimming="CharacterEllipsis"/"WordEllipsis"
    (også TextTrimming.CharacterEllipsis i C#) og «…»/«...»/&#x2026;/&hellip;/\u2026 i strenger og XAML-tekst.
    Kommentarer telles ikke. Forhåndsvisning av lengre innhold er lov: skriv «// kutt-ok: <hvorfor>» på linja i C#,
    og i XAML «<!-- kutt-ok: <hvorfor> -->» på linja rett over elementet (eller på samme linje).

Felles kode (Tor 21.12.2026, rapporten feilregister-analyse punkt 3): felles/ har egen grunnlinje (59 steder da den ble
satt) med de samme reglene som iPhone-appene. Den sjekkes sammen med hver Swift-app:
  * lokalt, når pushen din endrer noe i felles/: STOPPER hvis tallet øker. Rett de nye stedene (meldingen lister dem).
  * ellers (andres endring, eller i bygget): bare en advarsel, så ingen blir stoppet av andres kode.
  python3 .github/scripts/design-sjekk.py felles           # bare felles (stopper alltid ved økning)
  python3 .github/scripts/design-sjekk.py --senk felles    # senk etter opprydding

Grunnlinja skal ALDRI økes for å få et bygg gjennom. Bare Tor kan godkjenne det.

FØR PUSH (12.12.2026): kjørt lokalt for en app kjøres også sperren i for_push.py (bestilling, skisse før kode,
byggetid, aldri vente på bygg). Samme flagg som feil-sjekk.py: --bestilt "<Tors ord>" og --skisse "<Tors valg>".
I GitHub Actions gjør den ingenting.
"""
import json, pathlib, re, sys
sys.path.insert(0, __import__("os").path.dirname(__import__("os").path.abspath(__file__)))
import tegnsett  # noqa: E402,F401 – UTF-8 også på Windows-PC-en (26.12.2026)

ROT = pathlib.Path(__file__).resolve().parents[2]
GRUNNLINJE = ROT / "design" / "sjekk-grunnlinje.json"
APPER = ["gjoreliste-ios", "almanakk-ios", "brev-ios", "budsjett-ios", "jobb-ios", "hjem-ios", "loft-ios", "ro-ios",
         "regnskap-ios", "mote-ios", "handle-ios", "spill-ios", "mat-ios",
         "brev-mac", "almanakk-mac", "budsjett-mac", "gjoreliste-mac", "hjem-mac", "handle-mac", "spill-mac", "ro-mac", "mote-mac", "regnskap-mac", "brev-windows",
         "gjoreliste-windows", "budsjett-windows", "almanakk-windows",   # frosne (Tor 26.12.2026)
         *sorted(p.name for p in ROT.glob("ny[0-9]*-*")),   # Tors tomme reserver (reserve.py)
         "felles"]
FELLES = "felles"   # delt Swift-kode: reglene for iPhone, egen grunnlinje

# (navn, regex, forklaring)
FORBUDT = [
    ("UIRequiresFullScreen", r"UIRequiresFullScreen\s*=\s*YES|<key>UIRequiresFullScreen</key>\s*<true/>",
     "Appen blir skalert på den indre skjermen til iPhone Duo og kan ikke deles med andre apper."),
    ("FAB", r"\bFloatingActionButton\b|\bFAB\b",
     "Flytende «+»-knapp er Material Design. Legg hovedhandlingen i verktøylinja (havner nederst i søylen på Duo)."),
]
SPERRE = [
    ("UIScreen.main", r"UIScreen\.main\b",
     "Tvetydig på en telefon med to skjermer. Bruk vinduets størrelse eller size classes."),
    ("ToolbarSpacer(.fixed)", r"ToolbarSpacer\(\s*\.fixed",
     "Lag ikke egne mellomrom i verktøylinja. Bruk ToolbarItemGroup, så søylen på Duo pakker riktig."),
    ("tabBarMinimizeBehavior(.never)", r"tabBarMinimizeBehavior\(\s*\.never",
     "La systemet bestemme når fanene krymper (Duo: oppgaveskjermer skal beholde verktøyknappene)."),
    ("font(.system(size:))", r"\.font\(\s*\.system\(\s*size\s*:",
     "Faste skriftstørrelser følger ikke Dynamic Type. Bruk tekststiler (.body, .headline …)."),
    (".monospaced()", r"\.monospaced\(\)",
     "Skrift med lik bredde ser ut som en terminal. Bruk .monospacedDigit() for tall."),
    ("onTapGesture", r"\.onTapGesture\b",
     "Gir ingen trykkmarkering eller VoiceOver-knapp. Bruk Button."),
    ("asyncAfter", r"DispatchQueue\.main\.asyncAfter",
     "Faste pauser kan ikke avbrytes. Bruk animasjoner/overganger fra systemet."),
    ("skjult navigasjonslinje", r"navigationBarHidden\(\s*true|\.toolbar\(\s*\.hidden\s*,\s*for:\s*\.navigationBar",
     "Uten systemets navigasjonslinje får appen ikke søylen på Duo."),
    ("skjult tilbake-knapp", r"navigationBarBackButtonHidden\(\s*true",
     "Tilbake skal alltid virke (sveip fra kanten og knappen øverst i søylen)."),
    ("egen linje øverst/nederst", r"\.safeAreaInset\(\s*edge:\s*\.(top|bottom)",
     "Egne linjer flytter seg ikke til søylen på Duo og spiser av den lave skjermen. Bruk toolbar."),
    # Tor 9.12 og 11.12.2026: «aldri vis elipser». Lagt inn 12.12.2026 fordi regelen bare sto som tekst og ble brutt
    # fem ganger på fire dager. Forhåndsvisning av lengre innhold (e-posttekst, sammendrag, notater) er lov:
    # skriv da «// kutt-ok: <hvorfor>» på samme linje, så telles den ikke.
    ("kutter tekst", r"(?:\.lineLimit\(\s*1\s*\)|\.truncationMode\(|lineBreakMode\s*=\s*\.byTruncating\w*|numberOfLines\s*=\s*1\b)(?![^\n]*kutt-ok)",
     "Tekst som kuttes med «…». La den bryte over flere linjer, eller skriv den kortere (IOS-DESIGNREGLER.md punkt 6). "
     "Er det forhåndsvisning av lengre innhold: skriv «// kutt-ok: <hvorfor>» på linja."),
]
PAAKREVD = {
    "jobb-ios": [("systemets fanelinje", r"\bTabView\b", "Jobb skal bruke TabView, så fanene havner i søylen på Duo og i sidepanelet på den indre skjermen.")],
    "budsjett-ios": [("systemets fanelinje", r"\bTabView\b", "Budsjett skal bruke TabView.")],
    "loft-ios": [("systemets fanelinje", r"\bTabView\b", "Løft skal bruke TabView.")],
    "mat-ios": [("systemets fanelinje", r"\bTabView\b", "Mat skal bruke TabView.")],
    "ro-ios": [("systemets fanelinje", r"\bTabView\b", "Ro skal bruke TabView (Verktøy, Fokus, Nettsteder i søylen).")],
}


# ---- Knappe-pillen (22.12.2026) ----
# Tors høye funn «alle-apper-label-hoy-tom-pille» kom tilbake dagen etter rettingen: stoppen lå bare i feil-sjekk.py --nye,
# som kjøres for hånd, og ingen workflow kjørte den. Nå telles den her, i hvert bygg, med grunnlinje per app (kan bare synke).
# Gjelder iPhone-appene, Mac-appene og felles/ (Pausespill, Kalender, KalenderSkjermer – 16 av de nye pillene lå der).
# Samme mønster som stoppen i feil-sjekk.py (stopp_monstre_swift), og samme unntak:  // sjekk-ok: <grunn>  på Label-linja.
class _Treff:
    def __init__(self, pos):
        self._pos = pos

    def start(self):
        return self._pos


def _knappe_pille(rå, er_xaml=False):
    if "Label(" not in rå or "buttonStyle" not in rå and "Height" not in rå:
        return []
    import importlib.util
    global _FEILSJEKK
    try:
        _FEILSJEKK
    except NameError:
        s = importlib.util.spec_from_file_location("feil_sjekk", pathlib.Path(__file__).resolve().parent / "feil-sjekk.py")
        _FEILSJEKK = importlib.util.module_from_spec(s)
        s.loader.exec_module(_FEILSJEKK)
    linjer = rå.split("\n")
    start, pos = [], 0
    for l in linjer:
        start.append(pos)
        pos += len(l) + 1
    return [_Treff(start[nr - 1]) for kat, nr, _ in _FEILSJEKK.stopp_monstre_swift(linjer)
            if kat == "label-knapp" and not _FEILSJEKK.UNNTAK.search(linjer[nr - 1])]


PILLE = ("knappe-pille", _knappe_pille,
         "Label i en knapp med ramme (.bordered, .borderedProminent, .glass) blir en høy pille uten tekst når plassen er trang "
         "(Tor har meldt den fem ganger). Bruk KnappEtikett(tekst:symbol:) fra pakken Felles – ikke Label. "
         "Har knappen garantert god plass: skriv «// sjekk-ok: <hvorfor>» på Label-linja.")
SPERRE.append(PILLE)

# ---- Mac og Windows (20.12.2026) ----
ELLIPSE_HVORFOR = ("Tekst som kuttes med «…». Få plass til hele teksten, ellers skriv den kortere, ellers la Tor trykke for å "
                   "se alt (Tor 9.12/11.12.2026: «aldri vis elipser»). Forhåndsvisning av lengre innhold (e-posttekst) er lov: "
                   "merk den med kutt-ok, se toppen av dette skriptet.")
# Mac: samme regel som på iPhone, ikke Duo-reglene
MAC_SPERRE = [r for r in SPERRE if r[0] in ("kutter tekst", "knappe-pille")]

# Windows: TextTrimming med ellipse, og ellipsetegnet i strenger/XAML-tekst
WIN_TRIM = re.compile(r"TextTrimming\s*(?:=\s*\"\s*|=\s*TextTrimming\.|\.)(?:Character|Word)Ellipsis")
WIN_TEGN = r"(?:…|\.\.\.|&#x2026;|&#8230;|&hellip;|\\u2026)"
WIN_STRENG_CS = re.compile(r'"(?:[^"\\\n]|\\.)*' + WIN_TEGN + r'(?:[^"\\\n]|\\.)*"')
WIN_STRENG_XAML = re.compile(r'="[^"\n]*' + WIN_TEGN + r'[^"\n]*"|>[^<\n]*' + WIN_TEGN + r'[^<\n]*<')
_CS_KOMMENTAR = re.compile(r'(@?"(?:[^"\\\n]|\\.)*")|//[^\n]*|/\*.*?\*/', re.S)
_XAML_KOMMENTAR = re.compile(r"<!--.*?-->", re.S)


def _blank(m, behold=None):
    """Erstatter en kommentar med mellomrom (linjeskift beholdes, så linjenumrene stemmer)."""
    if behold and m.group(1):
        return m.group(1)
    return re.sub(r"[^\n]", " ", m.group(0))


def _windows_kutt(rå, er_xaml):
    """Treff på ellipser i én C#- eller XAML-fil, uten kommentarer og uten det som er merket kutt-ok."""
    if er_xaml:
        kode = _XAML_KOMMENTAR.sub(_blank, rå)
        monstre = (WIN_TRIM, WIN_STRENG_XAML)
    else:
        kode = _CS_KOMMENTAR.sub(lambda m: _blank(m, behold=True), rå)
        monstre = (WIN_TRIM, WIN_STRENG_CS)
    treff = []
    for rx in monstre:
        for m in rx.finditer(kode):
            linje_start = rå.rfind("\n", 0, m.start()) + 1
            linje_slutt = rå.find("\n", m.end())
            vindu = rå[linje_start:linje_slutt if linje_slutt >= 0 else len(rå)]
            if er_xaml:  # merket på linja rett over elementet
                tagg = rå.rfind("<", 0, m.start())
                forrige = rå.rfind("\n", 0, rå.rfind("\n", 0, tagg) if tagg > 0 else 0) + 1
                vindu = rå[min(forrige, linje_start):linje_slutt if linje_slutt >= 0 else len(rå)]
            if "kutt-ok" not in vindu:
                treff.append(m)
    return treff


WIN_SPERRE = [("kutter tekst (Windows)", _windows_kutt, ELLIPSE_HVORFOR)]


def plattform(app):
    return "windows" if app.endswith("-windows") else "mac" if app.endswith("-mac") else "ios"


def filer(app):
    d = ROT / app
    endelser = (".cs", ".xaml") if plattform(app) == "windows" else (".swift", ".plist", ".pbxproj")
    for p in d.rglob("*"):
        # Lenker til en annen apps filer (Hjemmes GjorelisteKjerne) sjekkes der de bor, ikke to ganger (27.12.2026)
        if p.is_symlink() or any(d_.is_symlink() for d_ in p.parents if d_ != ROT):
            continue
        deler = set(p.parts)
        if p.suffix in endelser and not any("Tests" in x for x in p.parts) and not deler & {".build", "bin", "obj"}:
            yield p


def tell(app):
    tekst = {p: p.read_text(encoding="utf-8", errors="ignore") for p in filer(app)}
    def antall(rx):
        if callable(rx):
            alle = [(p, t, m) for p, t in tekst.items() if p.suffix in (".swift", ".cs", ".xaml") for m in rx(t, p.suffix == ".xaml")]
        else:
            r = re.compile(rx)
            alle = [(p, t, m) for p, t in tekst.items() for m in r.finditer(t)]
        return len(alle), [f"{p.relative_to(ROT).as_posix()}:{t.count(chr(10), 0, m.start()) + 1}" for p, t, m in alle]
    return antall


def sjekk(app, grunn, senk=False):
    antall = tell(app)
    feil, merknader = [], []
    pf = plattform(app)
    forbudt = FORBUDT if pf == "ios" else []
    sperre = {"ios": SPERRE, "mac": MAC_SPERRE, "windows": WIN_SPERRE}[pf]
    for navn, rx, hvorfor in forbudt:
        n, steder = antall(rx)
        if n:
            feil.append(f"{navn}: forbudt ({hvorfor}) – {', '.join(steder[:5])}")
    g = grunn.setdefault(app, {})
    for navn, rx, hvorfor in sperre:
        n, steder = antall(rx)
        tak = g.get(navn, 0)
        if senk:
            # --senk kan bare senke (eller sette første grunnlinje for en ny app/regel) – aldri øke (gjennomgang 21.12.2026)
            if navn not in g or n <= tak:
                g[navn] = n
            else:
                feil.append(f"{navn}: {n} steder, grunnlinja er {tak}. --senk øker aldri grunnlinja – rett de nye stedene.")
        elif n > tak:
            feil.append(f"{navn}: {n} steder, grunnlinja tillater {tak}. {hvorfor}\n      Nye steder: {', '.join(steder[-(n - tak):])}")
        elif n < tak:
            merknader.append(f"{navn}: {n} steder (grunnlinje {tak}). Bra! Senk grunnlinja: python3 .github/scripts/design-sjekk.py --senk {app}")
    for navn, rx, hvorfor in PAAKREVD.get(app, []):
        n, _ = antall(rx)
        if n == 0:
            feil.append(f"{navn} mangler. {hvorfor}")
    return feil, merknader


def main(argv):
    sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
    import for_push
    bestilt, skisse, argv = for_push.fra_argv(argv)
    for flagg in ("--punkter", "--monster"):   # hører til feil-sjekk.py; tas ut så de ikke leses som mappenavn
        _, argv = for_push.ta_flagg(argv, flagg)
    senk = "--senk" in argv
    apper = APPER if "--alle" in argv else [a for a in argv if not a.startswith("--")]
    if not apper:
        print(__doc__); return 2
    grunn = json.loads(GRUNNLINJE.read_text(encoding="utf-8")) if GRUNNLINJE.exists() else {}
    status = 0
    for app in apper:
        feil, merknader = sjekk(app, grunn, senk)
        for m in merknader:
            print(f"::notice title=Designsjekk {app}::{m}")
        for f in feil:
            print(f"::error title=Designsjekk {app}::{f}")
        if feil:
            status = 1
            if app == FELLES:
                print("\nfelles: designsjekken stoppet. Rett de nye stedene over (design/IOS-DESIGNREGLER.md) – grunnlinja økes ikke.")
            else:
                print(f"\n{app}: designsjekken stoppet bygget. Se design/IOS-DESIGNREGLER.md og {app}/DESIGN.md"
                      + (" (Mac: brev-ios/DESIGN.md)." if app.endswith("-mac") else "."))
        else:
            print(f"{app}: designsjekk OK")
    # felles/ følger med hver Swift-app. Stopper bare lokalt og bare når denne pushen endrer felles/ (se toppen).
    if (not senk and "--alle" not in argv and FELLES not in apper and (ROT / FELLES).is_dir()
            and any(plattform(a) != "windows" for a in apper)):
        feil, merknader = sjekk(FELLES, grunn)
        min_endring = False
        if feil and for_push.lokalt():
            try:
                min_endring = any(f.startswith(FELLES + "/") for f in for_push.endring()[0])
            except Exception:
                min_endring = False
        for m in merknader:
            print(f"::notice title=Designsjekk felles::{m}")
        for f in feil:
            print(f"::{'error' if min_endring else 'warning'} title=Designsjekk felles::{f}")
        if feil and min_endring:
            status = 1
            print("\nfelles: pushen din øker designbrudd i felles/. Rett de nye stedene over før du pusher – grunnlinja økes ikke.\n"
                  "   Kuttet tekst: skriv den kortere eller la den bryte. Forhåndsvisning av lengre innhold: // kutt-ok: <hvorfor> på linja.")
        elif feil:
            print("felles: over grunnlinja, men ikke fra denne pushen – stopper ikke. Den som endrer felles/ neste gang, må rette det.")
    if senk:
        GRUNNLINJE.write_text(json.dumps(grunn, ensure_ascii=False, indent=2, sort_keys=True) + "\n", encoding="utf-8")
        print(f"Grunnlinja skrevet: {GRUNNLINJE.relative_to(ROT)}")
    elif "--alle" not in argv and for_push.sjekk(bestilt, skisse):
        status = 1
    return status


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
