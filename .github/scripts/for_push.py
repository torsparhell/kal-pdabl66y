#!/usr/bin/env python3
"""Sperre og påminnelser før push (oppsettgjennomgangen 12.12.2026).

Reglene her ble brutt gang på gang mens de bare sto som tekst (ctx notater-review): les BYGG.md før push,
skisse før kode, aldri stå og vente på bygg, si hvor det bygges, et spørsmål fra Tor er ikke en bestilling,
aldri ASCII-skisser. Derfor ligger de nå i skriptene chatten uansett kjører før hver push:

    python3 .github/scripts/feil-sjekk.py --nye <app> --bestilt "<Tors ord>" [--skisse "<Tors valg>"]
    python3 .github/scripts/design-sjekk.py <app>-ios   (samme flagg; også brev-mac og brev-windows fra 20.12.2026)

Sperren STOPPER (exit 1) når:
  * appkode er endret og --bestilt mangler, eller det Tor skrev er et spørsmål
  * endringen har en ny skjerm / ny flyt (ny View, nytt ark, ny dialog, ny lenke) og --skisse mangler
  * en endret kodefil har fått ubalanse i parenteser, eller Swift-koden lar seg ikke lese (syntakssjekk med
    tree-sitter – ikke en kompilering: typefeil og navn som ikke finnes, ser først bygget)
  * en ny linje kutter tekst med «…» uten // kutt-ok – gjelder også felles/ og Mac-appene, som designsjekken ikke ser

Den VARSLER (stopper ikke) om det åpenbare som Tor har måttet be om selv: liste uten dra-for-å-oppdatere,
og ny skjerm uten linje i design/ENDRINGSLOGG.md. «Kan jeg få …?» og «Kan du …?» er bestillinger, ikke spørsmål.

Ellers skriver den bare ut det som gjelder akkurat denne pushen: hvilke apper som bygger, målt byggetid og
når påminnelsen skal settes, og kommandoen som sier hvor det bygges.

I GITHUB ACTIONS (22.12.2026): byggene kjører designsjekken som første steg, og der er sperren av – bygget skal ikke stoppes av
en manglende bestilling. Men kreditt-jobbene «retting» og «feilmeldinger» (planlagt-claude.py), der Claude retter kode og pusher
til main uten Tor, setter SPERRE_PAA=1. Da gjelder ALLE kode-stoppene (parenteser, Swift-syntaks, for stor kodebit, ellipser,
tegngrenser, og i feil-sjekk.py knappe-pille, kø-kaster og tre prikker) akkurat som i en chat. Det som krever Tors ord, har en
egen vei der: bestillingen må være «feil: …» eller «planlagt: …», og en ny skjerm eller ny flyt godtas bare som
«ikke ny skjerm: <hvorfor>» – en planlagt jobb bygger aldri nye skjermer. Før 22.12 var hele sperren av der, med exit 0.
SPERRE_BASIS=<commit> sammenligner mot den commiten i stedet for origin/main (etterkontrollen i planlagt-claude.py, etter push).
"""
import json, os, pathlib, re, subprocess, sys, urllib.request
sys.path.insert(0, __import__("os").path.dirname(__import__("os").path.abspath(__file__)))
import tegnsett  # noqa: E402,F401 – UTF-8 også på Windows-PC-en (26.12.2026)

ROT = pathlib.Path(__file__).resolve().parents[2]
REPO = "torsparhell/kal-pdabl66y"
KODE = (".swift", ".kt", ".kts", ".js", ".ts", ".html", ".css", ".plist", ".pbxproj", ".xml", ".cs", ".xaml")
IKKE_APP = (".github/", "design/", "feiljakt/")

NY_VISNING = [
    re.compile(r"^\+\s*(?:(?:private|fileprivate|public|internal|final)\s+)*struct\s+(\w+)\s*:\s*[^{]*\bView\b"),
    re.compile(r"^\+\s*(?:(?:private|fileprivate|public|internal|final)\s+)*class\s+(\w+)\s*:\s*[^{]*\b(?:UI|NS)\w*ViewController\b"),
    re.compile(r"^\+\s*(?:private\s+)?fun\s+(\w*(?:Screen|Skjerm|Side|Dialog|Sheet|Ark))\s*\("),
]
NY_FLYT = re.compile(r"^\+.*(\.sheet\(|\.fullScreenCover\(|\.confirmationDialog\(|\.popover\(|NavigationLink\b|navigationDestination\()")
OK_BOKS = re.compile(r"^\+.*\.alert\(")
# Høflige bestillinger som slutter med spørsmålstegn (12.12.2026: «Kan jeg få en refresh-knapp …?» ble stoppet
# som spørsmål, og Tor måtte skrive «push»). «Kan <appen> …?» og «er det ikke …?» er fortsatt spørsmål.
HOFLIG_BESTILLING = re.compile(r"\s*(kan jeg få|kan vi få|får jeg|kan du|kan dere|vil du|gidder du|klarer du å)\b", re.I)
# Spørsmål som ser høflige ut, men ber om svar, ikke endring (gjennomgang 21.12.2026): «Kan du forklare …?», «Kan jeg få vite …?»
HOFLIG_SPORSMAL = re.compile(r"\s*(kan|vil|gidder|klarer)\s+(du|dere|jeg|vi)\s+(få\s+)?(forklare|si|fortelle|vise meg hvorfor|vite|svare|sjekke om|se om|"
                             r"finne ut|undersøke|tenke|vurdere|anbefale|foreslå|gi meg en forklaring)\b", re.I)
PAR = ("{}", "()", "[]")
BALANSE_FILER = (".swift", ".kt", ".kts", ".ts", ".js")
ELLIPSE = re.compile(r"^\+(?!.*kutt-ok).*(\.lineLimit\(\s*1\s*\)|truncationMode|text-overflow:\s*ellipsis"
                     r"|lineBreakMode\s*=\s*\.byTruncating|numberOfLines\s*=\s*1\b|maximumNumberOfLines\s*=\s*1\b"
                     # Brev Windows (20.12.2026): TextTrimming med ellipse i XAML og C#
                     r"|TextTrimming\s*(?:=\s*\"\s*|=\s*TextTrimming\.|\.)(?:Character|Word)Ellipsis)")


def uten_tor():
    """Kreditt-jobb i GitHub Actions der Claude retter kode og pusher uten Tor (planlagt-claude.py setter SPERRE_PAA=1)."""
    return bool(os.environ.get("GITHUB_ACTIONS")) and os.environ.get("SPERRE_PAA") == "1"


def lokalt():
    """Skal sperren gjelde? Ja i en chat, og i kreditt-jobbene som pusher kode. Nei i byggene (designsjekken er første steg der)."""
    return not os.environ.get("GITHUB_ACTIONS") or uten_tor()


def basis():
    """Commiten endringen måles mot: det som ligger på origin/main, eller SPERRE_BASIS når den er satt (etterkontroll etter push)."""
    b = os.environ.get("SPERRE_BASIS", "").strip()
    if b and git("rev-parse", "--verify", "--quiet", b + "^{commit}").strip():
        return b
    return git("merge-base", "origin/main", "HEAD").strip() or "HEAD"


def bare_filer():
    """SPERRE_FILER (ett filnavn per linje): etterkontrollen ser bare på disse. None = alle."""
    v = os.environ.get("SPERRE_FILER")
    return {x.strip() for x in v.splitlines() if x.strip()} if v else None


def git(*a):
    return subprocess.run(["git", "-C", str(ROT), *a], capture_output=True, text=True).stdout


def ta_flagg(argv, navn):
    """Henter '--navn verdi' ut av argv. Gir (verdi eller None, resten)."""
    if navn in argv:
        i = argv.index(navn)
        if i + 1 < len(argv) and not argv[i + 1].startswith("--"):
            return argv[i + 1], argv[:i] + argv[i + 2:]
        return "", argv[:i] + argv[i + 1:]
    return None, argv


def endring():
    """(endrede filer, nye linjer per fil) for alt som ikke ligger på main ennå: commits + arbeidskopien + nye filer."""
    basis_ = basis()
    filer = {l.strip() for l in git("diff", "--name-only", basis_).splitlines() if l.strip()}
    nye = {l.strip() for l in git("ls-files", "-o", "--exclude-standard").splitlines() if l.strip()}
    lagt_til = {}
    fil = None
    # Flyttet kode er ikke ny kode (15.12.2026): når en stor skjerm deles i biter, flyttes linjene uendret med nytt
    # innrykk. Linjer som bare er flyttet (samme tekst fjernet et annet sted i endringen) telles ikke som nye.
    fjernet = {}
    for l in git("diff", "-U0", basis_).splitlines():
        if l.startswith("+++ "):
            fil = l[6:] if l.startswith("+++ b/") else None
        elif l.startswith("---"):
            continue
        elif l.startswith("-") and l[1:].strip():
            fjernet[l[1:].strip()] = fjernet.get(l[1:].strip(), 0) + 1
        elif l.startswith("+") and fil:
            lagt_til.setdefault(fil, []).append(l)
    for f, linjer in lagt_til.items():
        igjen = []
        for l in linjer:
            k = l[1:].strip()
            if k and fjernet.get(k, 0) > 0:
                fjernet[k] -= 1
            else:
                igjen.append(l)
        lagt_til[f] = igjen
    for f in nye:
        try:
            lagt_til[f] = ["+" + x for x in (ROT / f).read_text(encoding="utf-8", errors="ignore").splitlines()]
        except OSError:
            pass
    bare = bare_filer()
    if bare is not None:   # etterkontrollen: bare filene jobben selv har endret
        return (filer | nye) & bare, {f: l for f, l in lagt_til.items() if f in bare}, nye & bare
    return filer | nye, lagt_til, nye


def balanse(tekst):
    return tuple(tekst.count(a) - tekst.count(b) for a, b in PAR)


def nytt_merke(merke, na, f, nye_filer, basis_):
    """Merkene balanse-ok og storrelse-ok gjelder bare pushen de kommer i (22.12.2026, fe-oppsett-3). Før slo ett merke av
    sjekken for hele fila for alltid. Begge sjekkene måler mot fila på main, så gamle merker trengs ikke."""
    return na.count(merke) > (0 if f in nye_filer else git("show", f"{basis_}:{f}").count(merke))


def ubalanse(filer, nye_filer):
    """Kodefiler der pushen endrer balansen i {} () [] – nesten alltid en glemt eller ekstra parentes.
    Sammenligner med fila på main, så tegn i tekststrenger som sto der fra før ikke gir utslag."""
    basis_ = basis()
    funn = []
    for f in sorted(filer):
        if not (f.endswith(BALANSE_FILER) and er_appkode(f)):
            continue
        try:
            na = (ROT / f).read_text(encoding="utf-8", errors="ignore")
        except OSError:
            continue  # slettet fil
        if nytt_merke("balanse-ok", na, f, nye_filer, basis_):
            continue
        for_ = (0, 0, 0) if f in nye_filer else balanse(git("show", f"{basis_}:{f}"))
        etter = balanse(na)
        if etter != for_:
            hva = ", ".join(f"{p[0]}{p[1]} {e - b:+d}" for p, b, e in zip(PAR, for_, etter) if e != b)
            funn.append(f"{f}: {hva}")
    return funn


GRENSE_BIT = 150


def store_biter(tekst):
    """SwiftUI-egenskaper (`var x: some View/ToolbarContent {` og `var body`) som er lengre enn GRENSE_BIT linjer.
    Én kjede på 320 linjer i Brevs innboks fikk kompilatoren til å gi opp («unable to type-check this expression
    in reasonable time») og stoppet bygget tre ganger (Tor 15.12.2026). Gir [(navn, linje, lengde)]."""
    import re
    linjer = tekst.split("\n")
    funn = []
    for i, l in enumerate(linjer):
        m = re.match(r"\s*(?:@\w+ )*(?:private |fileprivate |public )?var (\w+)\s*:\s*some (?:View|ToolbarContent|Scene)\s*\{", l)
        if not m:
            continue
        dybde, j = 0, i
        while j < len(linjer):
            dybde += linjer[j].count("{") - linjer[j].count("}")
            if dybde <= 0 and j > i:
                break
            j += 1
        lengde = j - i
        if lengde > GRENSE_BIT:
            funn.append((m.group(1), i + 1, lengde))
    return funn


def for_store(filer, nye_filer):
    """Endrede Swift-filer der en SwiftUI-bit er over grensen OG har vokst (eller er ny) siden main.
    Gamle store biter som ikke røres, stopper ikke pushen (de står i grunnlinja under)."""
    basis_ = basis()
    funn = []
    for f in sorted(filer):
        if not (f.endswith(".swift") and er_appkode(f)):
            continue
        try:
            na = (ROT / f).read_text(encoding="utf-8", errors="ignore")
        except OSError:
            continue
        if nytt_merke("storrelse-ok", na, f, nye_filer, basis_):
            continue
        for_ = {} if f in nye_filer else {n: l for n, _, l in store_biter(git("show", f"{basis_}:{f}"))}
        for navn, linje, lengde in store_biter(na):
            if lengde > for_.get(navn, 0):
                funn.append(f"{f}:{linje} `{navn}` er {lengde} linjer (grense {GRENSE_BIT})")
    return funn


def swift_leser():
    """Swift-leseren tree-sitter (ren syntaks, ingen Mac nødvendig). Installeres selv første gang (ca. 10 s)."""
    for forsok in (1, 2):
        try:
            import tree_sitter_swift
            from tree_sitter import Language, Parser
            return Parser(Language(tree_sitter_swift.language()))
        except Exception:
            if forsok == 1:
                subprocess.run([sys.executable, "-m", "pip", "install", "-q", "--break-system-packages",
                                "tree-sitter", "tree-sitter-swift"], capture_output=True, timeout=180)
    return None


def syntaksfeil_i(leser, kilde):
    """Linjenumrene der leseren ikke forstår Swift-koden."""
    linjer, stabel = [], [leser.parse(kilde).root_node]
    while stabel:
        x = stabel.pop()
        if x.type == "ERROR" or x.is_missing:
            linjer.append(x.start_point[0] + 1)
        elif x.has_error:
            stabel.extend(x.children)
    return sorted(linjer)


def syntaksfeil(filer, nye_filer):
    """Swift-filer der endringen har gitt FLERE syntaksfeil enn fila hadde på main (12.12.2026).
    Dette er ikke en kompilering: typefeil, manglende navn og feil argumenter ser den ikke.
    Gir (funn, virket) – virket er False når leseren ikke lot seg installere."""
    leser = swift_leser()
    if leser is None:
        return [], False
    basis_ = basis()
    funn = []
    for f in sorted(filer):
        if not (f.endswith(".swift") and er_appkode(f)):
            continue
        try:
            na = (ROT / f).read_bytes()
        except OSError:
            continue
        etter = syntaksfeil_i(leser, na)
        if not etter:
            continue
        for_ = [] if f in nye_filer else syntaksfeil_i(leser, git("show", f"{basis_}:{f}").encode("utf-8"))
        if len(etter) > len(for_):
            funn.append(f"{f}: linje {', '.join(str(x) for x in etter[:6])} ({len(for_)} → {len(etter)} steder)")
    return funn, True


def uten_oppdatering(lagt_til, nye_filer):
    """Nye Swift-skjermer som henter data og viser en liste, men mangler dra-for-å-oppdatere."""
    funn = []
    for f in sorted(nye_filer):
        if not (f.endswith(".swift") and er_appkode(f)):
            continue
        t = "\n".join(lagt_til.get(f, []))
        if re.search(r"\b(List|ScrollView)\b", t) and re.search(r"\.task\b|\bawait\b", t) and ".refreshable" not in t:
            funn.append(f)
    return funn


def er_appkode(f):
    return f.endswith(KODE) and not f.startswith(IKKE_APP) and "/" in f


def workflows_for(filer):
    """Hvilke workflows en push av disse filene starter (samme regel som prøvebygget og start-bygg.py)."""
    sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
    import workflow_stier
    return workflow_stier.workflows_for(filer, bare_med_stier=True)


def api(sti):
    with urllib.request.urlopen(f"https://api.github.com/repos/{REPO}{sti}", timeout=10) as r:
        return json.load(r)


def byggetid(wf):
    """Målt byggetid i minutter for siste vellykkede kjøring, eller None."""
    try:
        from datetime import datetime
        r = api(f"/actions/workflows/{wf}/runs?status=success&per_page=1")["workflow_runs"][0]
        t = lambda s: datetime.strptime(s, "%Y-%m-%dT%H:%M:%SZ")
        return max(1, round((t(r["updated_at"]) - t(r["run_started_at"])).total_seconds() / 60))
    except Exception:
        return None


def opplasting_linje(wfs):
    """Hvor mye av Apples dagstak som er brukt, og hva det betyr for denne pushen (Tor 22.12.2026)."""
    if not any(w.endswith(("-ios.yml", "-mac.yml")) for w in wfs):
        return
    try:
        sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
        import opplasting
        s = opplasting.hent()
        print("\n" + opplasting.linje(s))
        if s.brukt() > opplasting.BARE_BESTILT_OVER:
            print(f"  Over {opplasting.BARE_BESTILT_OVER}: bare bestilt eller haster slipper gjennom. Har Tor bestilt akkurat dette, skriv [bestilt] i\n"
                  "  commit-meldingen ([haster] for en feil som ikke kan vente). Ellers sender køen det når tallet synker.")
        elif s.samler():
            print("  Samling: høyst én opplasting per utgave per time. Koden kompileres med en gang; køen sender nyeste kode.\n"
                  "  Agenter i en gjennomgang: push med [skip ci] etter grønt prøvebygg.")
    except Exception as e:  # noqa: BLE001 – skal aldri stoppe pushen
        print(f"\n(fikk ikke lest hvor mange opplastinger som er brukt: {type(e).__name__})")


def nye_skjermer(lagt_til, nye_filer):
    visninger, flyt, bokser, ellipser = [], [], [], []
    for f, linjer in lagt_til.items():
        if not er_appkode(f):
            continue
        if f in nye_filer and f.endswith(".html"):
            visninger.append(f"{f} (ny side)")
        for l in linjer:
            for rx in NY_VISNING:
                m = rx.match(l)
                if m:
                    visninger.append(f"{m.group(1)} ({f})")
            if NY_FLYT.match(l):
                flyt.append(f"{f}: {l[1:].strip()[:80]}")
            if OK_BOKS.match(l):
                bokser.append(f"{f}: {l[1:].strip()[:80]}")
            if ELLIPSE.match(l):
                ellipser.append(f"{f}: {l[1:].strip()[:80]}")
    return visninger, flyt, bokser, ellipser


def tak_brudd(filer):
    """Tegngrensene for det app-chatter leser ved oppstart (Tor 18.12.2026). Bare filer denne pushen har endret."""
    try:
        sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
        import start
        over = [l for l in start.tak_sjekk() if any(f in l for f in filer)]
        return [l + ".\n" + start.TAK_HJELP for l in over]
    except Exception as e:  # sperren skal aldri velte selve sjekken
        print(f"(tegngrensene ble ikke sjekket: {e})")
        return []


PUNKT_STATUS = ("bygget", "halvveis", "mangler")
# Ord i bestillingen som tyder på at feilen har vært der før
GJENTATT = re.compile(r"\b(igjen|fortsatt|fremdeles|andre gang|flere ganger|mange ganger|\w+ ganger før)\b", re.I)


def sjekk_punkter(bestilt, punkter, monster, filer):
    """Punkt for punkt, og fast mønster for feil som går igjen (Tor 24.12.2026). Gir lista over stopp."""
    stopp = []
    deler = [d.strip() for d in (punkter or "").split(";") if d.strip()]
    gale = [d for d in deler if not re.match(r"(%s)\s*:\s*\S" % "|".join(PUNKT_STATUS), d, re.I)]
    if not deler or gale:
        stopp.append("PUNKT FOR PUNKT MANGLER. Les bestillingen til Tor på nytt, del den i punkter og sammenlign hvert punkt med\n"
                     "   koden du faktisk har endret. Kjør så på nytt med ett ledd per punkt, skilt med semikolon:\n"
                     "   --punkter \"bygget: <punkt>; halvveis: <punkt og hva som gjenstår>; mangler: <punkt og hvorfor>\""
                     + ("\n   Disse starter ikke med bygget:, halvveis: eller mangler: – " + " | ".join(gale[:3]) if gale else ""))
    else:
        print(f"✓ Punkter: {len(deler)}")
        for d in deler:
            print("    " + d[:140])
        if any(not d.lower().startswith("bygget") for d in deler):
            print("! Noe er halvveis eller mangler: si det til Tor i svaret, punkt for punkt. Bygg det ferdig først hvis du kan.")
    if GJENTATT.search(bestilt or ""):
        m = (monster or "").strip()
        if not m:
            stopp.append("FEILEN SER UT TIL Å HA VÆRT DER FØR. Legg et mønster i .github/scripts/feil-sjekk.py (eller design-sjekk.py)\n"
                         "   som stopper den i nye linjer, og kjør med --monster \"<hva mønsteret fanger>\".\n"
                         "   Lar den seg ikke fange i koden:  --monster \"ikke mønster: <hvorfor>\"\n"
                         "   Er det ikke en gjentatt feil:     --monster \"ikke gjentatt: <hvorfor>\"")
        elif m.lower().startswith("ikke"):
            print(f"✓ Mønster: «{m[:140]}»")
        elif not filer & {".github/scripts/feil-sjekk.py", ".github/scripts/design-sjekk.py"}:
            stopp.append("MØNSTERET ER IKKE LAGT INN. Verken feil-sjekk.py eller design-sjekk.py er endret i denne pushen.")
        else:
            print(f"✓ Mønster: «{m[:140]}»")
    return stopp


def sjekk(bestilt, skisse, bare_kode=False, punkter=None, monster=None, krev_punkter=False):
    """Skriver ut påminnelsene og gir 1 hvis pushen skal stoppes. Kalles av feil-sjekk.py og design-sjekk.py.
    bare_kode: etterkontrollen i planlagt-claude.py – bare kode-stoppene, ikke bestilling og skisse (de ble sjekket før push)."""
    if not lokalt():
        return 0
    planlagt = uten_tor()
    try:
        filer, lagt_til, nye = endring()
    except Exception as e:  # sperren skal aldri velte selve sjekken
        print(f"(før push-sjekken fikk ikke lest endringene: {e})")
        return 0
    kode = sorted(f for f in filer if er_appkode(f))
    stopp = tak_brudd(filer | nye)
    # Elisabeths ord og tall skal aldri inn i det offentlige repoet (22.12.2026). Skriver bare fil og linje, aldri teksten.
    privat = subprocess.run([sys.executable, str(ROT / ".github/scripts/privat-sjekk.py"), basis()], capture_output=True, text=True)
    if privat.returncode == 1 and privat.stdout.strip():
        stopp.append(privat.stdout.strip())
    # Bygges Elisabeths apper fra det private repoet (22.12.2026), når en endring her aldri fram til henne.
    if json.loads((ROT / "supabase/edge-kart.json").read_text(encoding="utf-8")).get("elisabeth_flyttet"):
        hennes = [f for f in filer if re.match(r"e\d+-android/", f) or f.startswith(("vaner-android/", "loft-android/", "hard75-android/", "symptomer-android/", "mat-android/", "elisabeth-felles/", "trening/supabase/", "trening/agent/", "supabase/functions/elisabeth-vakt/"))]
        if hennes:
            stopp.append(f"Elisabeths apper er flyttet til det private repoet torsparhell/elisabeth-apper. Gjør endringen der (add_repo). Gjelder: {', '.join(sorted(hennes)[:3])}")
    strek = "═" * 72
    print(f"\n{strek}\nFØR PUSH – reglene som oftest glipper (BYGG.md, design/TORS-SMAK.md, config chat)\n{strek}")
    if not kode:
        if stopp:
            print("STOPP – IKKE PUSH ENNÅ\n" + "\n\n".join(stopp))
            return 1
        print("Ingen appkode er endret – ingen sperre. (Bare dokumentasjon, skript eller database.)")
        return 0

    # 1. Er dette bestilt? Et spørsmål er ikke en bestilling.
    if bare_kode:
        print("Etterkontroll: bare kode-stoppene (bestilling og skisse hører til sjekken før push).")
    elif planlagt and not re.match(r"\s*(feil|planlagt)\s*:\s*\S", bestilt or ""):
        # Uten Tor finnes det ingen «Tors ord» å vise til – bare en meldt feil eller en planlagt oppgave er bestilling her.
        stopp.append("BESTILLING I PLANLAGT JOBB. Her er ikke Tor med, så bestillingen må være en av disse:\n"
                     "   --bestilt \"feil: <feilen som rettes>\"   eller   --bestilt \"planlagt: <oppgave og funn>\".")
    elif bestilt is None or not bestilt.strip():
        stopp.append("BESTILLING MANGLER. Kjør på nytt med --bestilt \"<det Tor skrev, ordrett>\".\n"
                     "   Retter du en feil han har meldt eller en feil fra feilregisteret/app_feil: --bestilt \"feil: <hva som ikke virker>\".\n"
                     "   Planlagt oppgave uten Tor: --bestilt \"planlagt: <oppgave og funn>\".")
    elif (bestilt.strip().endswith("?") and not re.match(r"\s*(feil|planlagt)\s*:", bestilt, re.I)
          and (not HOFLIG_BESTILLING.match(bestilt) or HOFLIG_SPORSMAL.match(bestilt))):
        stopp.append(f"ET SPØRSMÅL ER IKKE EN BESTILLING. Tor skrev: «{bestilt.strip()}»\n"
                     "   Svar på spørsmålet og spør om han vil ha endringen. Ikke push.\n"
                     "   (Melder han at noe ikke virker, er det en feil: --bestilt \"feil: <hva som ikke virker>\".\n"
                     "   Et skjermbilde med kryss eller en strek er heller ikke en bestilling.)")
    else:
        print(f"✓ Bestilt: «{bestilt.strip()[:120]}»")

    # 1b. Punkt for punkt, og mønster for gjentatte feil (bare i chatter, fra feil-sjekk.py).
    if krev_punkter and not (planlagt or bare_kode):
        stopp += sjekk_punkter(bestilt, punkter, monster, filer)

    # 2. Skisse før kode.
    visninger, flyt, bokser, ellipser = nye_skjermer(lagt_til, nye)
    if visninger or flyt:
        hva = []
        if visninger:
            hva.append("   Nye visninger: " + ", ".join(visninger[:8]) + (" …" if len(visninger) > 8 else ""))
        if flyt:
            hva.append(f"   Nye ark/dialoger/lenker ({len(flyt)}): " + " | ".join(flyt[:3]))
        if bare_kode:
            print("! Ny skjerm eller ny flyt i endringen (skal ikke komme fra en planlagt jobb – se over den):\n" + "\n".join(hva))
        elif planlagt and not re.match(r"\s*ikke ny skjerm\s*:\s*\S", skisse or "", re.I):
            # Ingen kan ha valgt en skisse her. Eneste vei: si hvorfor det ikke er en ny skjerm (hjelpevisning, feilretting).
            stopp.append("NY SKJERM ELLER NY FLYT I PLANLAGT JOBB – det bygges aldri uten Tor:\n" + "\n".join(hva) + "\n"
                         "   Er det ikke en ny skjerm (hjelpevisning i en skjerm som finnes, eller en feilretting):\n"
                         "   --skisse \"ikke ny skjerm: <hvorfor>\". Ellers: ta endringen ut og la funnet ligge til en chat med Tor.")
        elif skisse is None or not skisse.strip():
            stopp.append("SKISSE FØR KODE. Endringen har ny skjerm eller ny flyt:\n" + "\n".join(hva) + "\n"
                         "   Har Tor valgt en skisse i chatten? Da: --skisse \"<hva han valgte, og når>\".\n"
                         "   Skissen skal være TEGNET (show_widget/mockup) og vise hele flyten: knapp → neste skjerm → hva trykkene gjør.\n"
                         "   ALDRI ASCII eller tekst-tegning. «Bygg», «lag nå», «kan du bygge» er ikke unntak.\n"
                         "   Er det ikke en ny skjerm (hjelpevisning i en skjerm han har bedt om, eller en feilretting):\n"
                         "   --skisse \"ikke ny skjerm: <hvorfor>\". Fjernet bekreftelse eller endret oppførsel teller som design.")
        else:
            print(f"✓ Skisse: «{skisse.strip()[:120]}»")
            print("\n".join(hva))
    # 2b. Koden kompileres ikke her. Ubalanse i parenteser har stoppet bygg flere ganger (Regnskap 1.22/1.23).
    skjev = ubalanse(filer, nye)
    if skjev:
        stopp.append("PARENTESENE GÅR IKKE OPP i fil(er) du har endret – bygget vil feile:\n"
                     + "\n".join("   " + x for x in skjev[:8]) + "\n"
                     "   Tallet er endringen fra main (+1 = én åpnet som ikke lukkes). Les endringen din og rett.\n"
                     "   Er det med vilje (tegnet står i en tekststreng): skriv en ny kommentar // balanse-ok: <hvorfor> i fila\n"
                     "   (gjelder bare denne pushen; et gammelt merke teller ikke).")
    # 2c. For store SwiftUI-biter: kompilatoren gir opp (Brev-innboksen 15.12.2026)
    store = for_store(filer, nye)
    if store:
        stopp.append("FOR STOR KODEBIT – kompilatoren kan gi opp («unable to type-check … in reasonable time»):\n"
                     + "\n".join("   " + x for x in store[:8]) + "\n"
                     "   Del den opp før du pusher: verktøylinja i `@ToolbarContentBuilder var …: some ToolbarContent`,\n"
                     "   ark og .onChange/.task i egne lag (`private var xMedArk: some View { x.sheet(…) }`), eller egne View-structer.\n"
                     "   Utseendet skal ikke endres. Bare hvis det er umulig å dele: skriv en ny // storrelse-ok: <hvorfor> i fila (gjelder bare denne pushen) og si fra til Tor.")
    galt, virket = syntaksfeil(filer, nye)
    if galt:
        stopp.append("SWIFT-KODEN LAR SEG IKKE LESE – bygget vil feile på syntaks:\n"
                     + "\n".join("   " + x for x in galt[:8]) + "\n"
                     "   Se på linjene (og linjene rett over): manglende komma, parentes, anførselstegn eller en halv setning.\n"
                     "   Dette er bare syntaks. Typefeil og navn som ikke finnes, oppdages først i bygget.")
    elif virket:
        print("✓ Swift-syntaksen i de endrede filene lar seg lese (ikke en kompilering – typefeil ser først bygget).")
    else:
        print("! Swift-leseren lot seg ikke installere (pip install tree-sitter tree-sitter-swift) – syntaksen er ikke sjekket.")
    if (visninger or flyt) and "design/ENDRINGSLOGG.md" not in filer:
        print("! Ny skjerm/flyt, men ingen linje i design/ENDRINGSLOGG.md. Før den der (hva, hvorfor, hvordan det angres),\n"
              "  ellers kan ikke Tor gå tilbake. (8.–11.12: ca. 40 Regnskap-versjoner, 15 linjer i loggen.)")
    stille = uten_oppdatering(lagt_til, nye)
    if stille:
        print("! Ny liste som henter data, uten dra-for-å-oppdatere (.refreshable): " + ", ".join(stille[:4]) + "\n"
              "  Tor måtte be om det selv 12.12. Gå også gjennom «Det åpenbare» i design/TORS-SMAK.md.")
    if bokser:
        print(f"! {len(bokser)} ny(e) .alert( – Tor vil ikke ha OK-bokser. Bare ekte feilmeldinger skal være popup; ellers Angre-boblen.")
        for b in bokser[:3]:
            print("    " + b)
    if ellipser:
        # Stopper fra 12.12.2026: designsjekken i bygget ser bare iOS-mappene, ikke felles/ og Mac-appene
        # (25 + 36 steder kuttet tekst der). Her gjelder den alle nye linjer, uansett mappe.
        stopp.append(f"ALDRI ELLIPSER – {len(ellipser)} ny(e) linje(r) kutter tekst med «…»:\n"
                     + "\n".join("   " + b for b in ellipser[:6]) + "\n"
                     "   La teksten bryte over flere linjer, eller skriv den kortere. Er det forhåndsvisning av lengre\n"
                     "   innhold (e-posttekst, sammendrag, notat): skriv // kutt-ok: <hvorfor> på samme linje.")

    # Utvidelser med annen versjon enn appen (17.12.2026: Apple-varsel ITMS-90473 i 15+ bygg). Rettes automatisk.
    try:
        import versjon_synk
        for f in kode:
            if f.endswith("project.pbxproj") and (ROT / f).exists():
                r = versjon_synk.synk(ROT / f)
                if r:
                    stopp.append(f"VERSJONSNUMMER RETTET i {f}: {', '.join(r[0])} -> {r[1]}.\n"
                                 "   Commit endringen (git commit --amend) og kjør sjekken på nytt.")
    except Exception as e:
        stopp.append(f"VERSJONSSJEKKEN KJØRTE IKKE ({e}). Rett .github/scripts/versjon_synk.py – ikke push uten den.")

    edge = sorted({f.rsplit("/", 1)[0] for f in kode if "/supabase/" in f or f.startswith("supabase/")})
    if edge:
        print(f"! Edge-funksjon endret ({', '.join(edge[:4])}): pushen legger den ut (edge-utlegg.yml) når den står i\n"
              "  supabase/edge-kart.json og SUPABASE_ACCESS_TOKEN finnes. Sjekk kjøringen etterpå:\n"
              "      python3 .github/scripts/bygg-status.py edge-utlegg\n"
              "  Sier den at nøkkelen mangler: legg funksjonen ut for hånd (deploy_edge_function) og si fra til Tor.")

    # 3. Bygget: hvor lenge, hvor, og aldri vente.
    wfs = [] if (planlagt or bare_kode) else workflows_for(kode)
    if planlagt or bare_kode:
        print("\nPlanlagt jobb: skriptet starter byggene etter deg og venter på dem. Ingen prøvebygg, ingen påminnelse.")
    elif wfs:
        tider = {w: byggetid(w) for w in wfs[:8]}
        lengst = max([t for t in tider.values() if t] or [8])
        ekstra = 3 if len(wfs) > 1 else 1
        print(f"\nDENNE PUSHEN BYGGER {len(wfs)} app-utgave(r):")
        for w in wfs:
            t = tider.get(w)
            print(f"   {w:<24} sist {str(t) + ' min' if t else 'ukjent (regn 8 min)'}")
        apper = " ".join(w[:-4] for w in wfs)
        opplasting_linje(wfs)
        print(f"""
 a) MØTE? I prøveuka fra 2.1.2027 sjekker send.py selv: sitter Tor i møte, stopper den og sier hva du spør ham om
    (svaret gis med --mote macbook | vent | github). [ikke-mac] virker ikke nå. Se øverst i BYGG-MACBOOK.md.
 b) git pull --rebase, push med send.py (den øker versjonen) – og AVSLUTT svaret.
 c) ALDRI vent på bygget: ingen sleep, ingen løkke, ingen gjentatte «gh run list» – heller ikke når bygget
    blir avbrutt (cancelled) av en annen chats push. Sett ÉN send_later om {lengst + ekstra} min som kjører:
        python3 .github/scripts/bygg-status.py {apper}
    Ingen dørklokke, ingen påminnelser i andre chatter, aldri update_/fire_/delete_trigger (krever Tors godkjenning).
 d) SI HVOR DET BYGGES – gjett aldri. bygg-status.py skriver «Byggemaskin: …» fra GitHub;
    vis Tor den ene linja i en kodeblokk. Vet du det ikke ennå: si «vet ikke før maskinvalget er ferdig».
 e) SI BARE DET DU HAR SETT. Etter push: git fetch og sjekk at commiten din står i git log origin/main FØR du
    skriver «pushet» til Tor eller «inne» i ctx p-<app>. Koden er ikke kompilert og ikke prøvd på telefonen –
    si det én gang, kort. Påstår du noe om hva appen, Fiken eller databasen gjør: les koden/raden først.""")
    else:
        print("\nIngen workflow bygger på denne endringen.")

    if stopp:
        print(f"\n{strek}\nSTOPP – IKKE PUSH ENNÅ\n{strek}")
        for i, s in enumerate(stopp, 1):
            print(f"{i}. {s}\n")
        return 1
    print(f"{strek}\n")
    return 0


def fra_argv(argv):
    """Tar --bestilt og --skisse ut av argv. Gir (bestilt, skisse, resten)."""
    bestilt, argv = ta_flagg(argv, "--bestilt")
    skisse, argv = ta_flagg(argv, "--skisse")
    return bestilt, skisse, argv


if __name__ == "__main__":
    b, s, _ = fra_argv(sys.argv[1:])
    sys.exit(sjekk(b, s))
