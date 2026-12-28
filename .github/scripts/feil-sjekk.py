#!/usr/bin/env python3
"""Feilsjekk for Tors apper (Tor 4.12.2026).

Leter etter kodemønstre som har gitt Tor feil før: hakking, treg lukking, ting som laster
for mye eller for lite, og knapper/innhold som forsvinner. Se FEILJAKT.md for bakgrunnen
og hvilken feil hvert mønster kom fra.

Sjekken stopper ingen bygg. Den lager en rapport som den faste feiljakten (planlagt oppgave)
og app-chattene bruker til å finne kandidater. Hvert treff må vurderes – ikke alle er feil.

TRE TING STOPPER PUSHEN (exit 1) med --nye (Tor 21.12.2026: «Ok hvis du anbefaler det») – i chatter og, fra 22.12.2026, i
kreditt-jobbene som retter kode og pusher uten Tor (SPERRE_PAA=1, se for_push.py). I byggene er de av. Bare på linjer
som er nye eller endret i det som skal pushes – aldri på gammel kode:
  * knappe-pillen: Label i en knapp med ramme (kategorien label-knapp)
  * kø-kasteren: køen fjerner endringen i catch (kategorien ko-kaster)
  * tre prikker («…» eller «...») skrevet i tekst som vises, i Swift, Kotlin, C#, JS/TS og HTML
Meldingen sier fil:linje og hvordan det rettes, så chatten retter selv og kjører på nytt – Tor skal ikke spørres.
Ett unntak per linje: kommentaren  // sjekk-ok: <grunn>  på samme linje (HTML: <!-- sjekk-ok: <grunn> -->).
Unntakene telles ved hver kjøring;  --unntak  lister alle med grunn (til gjennomgangene).

Bruk:
  python3 .github/scripts/feil-sjekk.py                 # rapport for alle appene
  python3 .github/scripts/feil-sjekk.py brev-ios        # bare én mappe
  python3 .github/scripts/feil-sjekk.py --nye           # bare treff som ikke var der sist (mot design/feil-grunnlinje.json)
  python3 .github/scripts/feil-sjekk.py --lagre         # senk grunnlinja etter opprydding. Den kan bare SYNKE (21.12.2026):
                                                        # treff som ikke sto der fra før, legges aldri inn uten Tors ja
                                                        # (--lagre --tors-ja "<det Tor skrev, ordrett>")
  python3 .github/scripts/feil-sjekk.py --unntak        # alle linjer merket sjekk-ok, balanse-ok, storrelse-ok og kutt-ok
  SPERRE_BASIS=<commit> python3 .github/scripts/feil-sjekk.py --nye --bare-kode   # etterkontroll: kode-stoppene mot en commit
  python3 .github/scripts/feil-sjekk.py --siden <commit> # bare filer endret siden den commiten (feiljakten bruker dette)

FØR PUSH (12.12.2026): med --nye kjøres også sperren i for_push.py. Den stopper (exit 1) når bestillingen
mangler eller er et spørsmål, og når endringen har en ny skjerm uten valgt skisse – og sier hvor lenge bygget
tar, og at du aldri skal vente på det:
  python3 .github/scripts/feil-sjekk.py --nye brev-ios --bestilt "<Tors ord>" [--skisse "<Tors valg>"] \\
      --punkter "bygget: <punkt>; halvveis: <punkt>; mangler: <punkt>" [--monster "<mønster for gjentatt feil>"]
"""
import subprocess
import json, pathlib, re, sys
sys.path.insert(0, __import__("os").path.dirname(__import__("os").path.abspath(__file__)))
import tegnsett  # noqa: E402,F401 – UTF-8 også på Windows-PC-en (26.12.2026)

ROT = pathlib.Path(__file__).resolve().parents[2]
GRUNNLINJE = ROT / "design" / "feil-grunnlinje.json"
HOPP_OVER = ("vendor/", "node_modules/", "/build/", "Tests/", "/test/")

# Tabeller som vokser hver dag. Hentes de uten filter/sider, kutter Supabase stille ved 1000 rader.
VOKSER = ("tasks", "wins", "endringslogg", "spill_logg", "kjoringer", "chore_log", "mote_dokumenter",
          "mote_saker", "referat_sessions", "brev_spam_logg", "brev_neste_logg", "oppgaveforslag", "ctx")

FORMATTER = re.compile(r"\b(DateFormatter|ISO8601DateFormatter|NumberFormatter|DateComponentsFormatter|RelativeDateTimeFormatter)\(\)")


def kategorier():
    """(id, kort navn, forklaring) – rekkefølgen er rekkefølgen i rapporten."""
    return [
        ("formatter", "Formatter lages på nytt",
         "Å lage DateFormatter/ISO8601DateFormatter er dyrt. Inne i en funksjon, en beregnet egenskap eller en visning "
         "lages den for hver rad hver gang skjermen tegnes → hakking (Gjøreliste 4.12: ~7000 per sortering). Gjør den static."),
        ("tidsgrense", "Nettkall uten tidsgrense",
         "Standard er 60 s. På dårlig mobilnett står hjul, knapper og ark og venter i et helt minutt. Sett timeoutInterval 15–20 s."),
        ("venter-for-lukk", "Venter på nettet før arket lukkes",
         "Tor 2.12/3.12: «Lagre tok for lang tid», «avkryssing tok 1–2 s». Lukk først, gjør jobben i bakgrunnen (kø), vis feil etterpå."),
        ("hele-tabellen", "Henter en voksende tabell uten sider/filter",
         "Supabase gir høyst 1000 rader per kall og kutter resten uten å si fra → ting mangler («laster for lite»). Bruk filter eller side for side."),
        ("id-offset", "Liste med plassnummer som ID",
         "ForEach(…enumerated(), id: \\.offset) gjør at rader bytter innhold/hopper når noe legges til eller fjernes (Brev 4.12: lista hoppet ved arkivering)."),
        ("fast-pause", "Fast pause før noe skjer",
         "asyncAfter/Task.sleep for å «vente på» at noe er klart gir hakk, blinking og ting som kommer for sent eller aldri. Reager på hendelsen i stedet."),
        ("bytter-knapp", "Knapp byttes ut med hjul",
         "Når knappen erstattes av ProgressView, hopper verktøylinja og knappen forsvinner. Behold knappen og slå den av (.disabled) med hjulet ved siden av."),
        ("ko-kaster", "Køen kaster endringen ved feil",
         "Gjennomgangen 7.12.2026: Gjøreliste, Hjem og Almanakk fjernet endringen fra køen ved alle feil som ikke var nettfeil, "
         "også 429/5xx når Supabase eller Google er nede et øyeblikk → det Tor krysset av eller skrev, var borte for godt. "
         "Behold endringen i køen ved 408/429/5xx; fjern den bare ved feil som skyldes selve raden."),
        ("svelger-feil", "Skrivekall med try? (feilen forsvinner stille)",
         "Gjennomgangen 7.12.2026: opplasting, sletting og lagring med try? await feilet uten et ord (Møter, Referat, Brev Mac). "
         "Tor tror det er lagret. Fang feilen og vis en kort norsk melding, eller legg endringen i køen."),
        ("label-knapp", "Label i en knapp med ramme (blir høy pille uten tekst)",
         "Gjøreliste 15.12 og 18.12.2026, Regnskap 15.12: Label(...) i en .bordered/.borderedProminent-knapp ble vist som bare "
         "symbol i en høy, smal pille når plassen var trang (Tor har sendt samme feil fem ganger). Bruk KnappEtikett "
         "(egen Text + symbol, fixedSize, fast høyde) – ikke Label, og ikke minHeight/maxHeight på knappeteksten."),
        ("nostet-foreach", "ForEach rett i ForEach inne i ViewThatFits (krasjer)",
         "Hjemme 0.8.0 (28.12.2026) krasjet på iPaden hver gang: id-ene i den indre ForEach går igjen for hver runde i den ytre, og "
         "ViewThatFits stopper appen («child view IDs must be unique»). Lag én liste med alle forsøkene og egne id-er, og én ForEach."),
        ("android-blokkerer", "Blokkerer hovedtråden (Android)",
         "runBlocking/Thread.sleep på hovedtråden fryser appen."),
        ("android-uten-nokkel", "Lazy-liste uten key (Android)",
         "items(...) uten key gjør at rader bytter innhold og mister tilstand når lista endres."),
    ]


def filer(mappe):
    for p in sorted(mappe.rglob("*")):
        if not p.is_file() or p.suffix not in (".swift", ".kt", ".js", ".html", ".ts"):
            continue
        rel = p.relative_to(ROT).as_posix()   # skråstrek også på Windows, ellers ser gamle treff nye ut (26.12.2026)
        if any(h in rel for h in HOPP_OVER) or rel.startswith(".github/"):
            continue
        yield p, rel


def nostet_foreach(tekst):
    """Linjene der en ForEach ligger rett i en annen ForEach inne i ViewThatFits. En beholder imellom (VStack osv.) er greit;
    if, switch og Group er ikke en beholder."""
    ren = re.sub(r'"""[\s\S]*?"""|"(?:\\.|[^"\\\n])*"|//[^\n]*|/\*[\s\S]*?\*/', lambda m: re.sub(r"[^\n]", " ", m.group()), tekst)
    ut, stabel, parenteser, ord_, setning = [], [], [], "", ""
    for m in re.finditer(r"[^\W\d]\w*|[(){}\n;]|[^\s\w]", ren):
        t = m.group()
        if t == "(":
            parenteser.append(ord_)
        elif t == ")":
            ord_ = parenteser.pop() if parenteser else ""
        elif t == "{":
            hva = "gjennom" if setning in ("if", "else", "switch", "for", "Group") else ord_
            if hva == "ForEach":
                over = []
                for x, _ in reversed(stabel):
                    if x not in ("gjennom", "ForEach", "ViewThatFits"):
                        break
                    over.append(x)
                    if x == "ViewThatFits":
                        break
                if "ViewThatFits" in over and "ForEach" in over:
                    ut.append(ren.count("\n", 0, m.start()) + 1)
            stabel.append((hva, parenteser))
            parenteser, ord_, setning = [], "", ""
        elif t == "}":
            if stabel:
                parenteser = stabel.pop()[1]
            ord_ = setning = ""
        elif t in "\n;":
            if not parenteser:
                setning = ""
        elif t == "in" and not parenteser:
            setning = ""   # etter «{ n in» begynner innholdet
        elif re.match(r"[^\W\d]", t):
            ord_ = t
            if not setning or setning == "else" and t == "if":
                setning = t
    return ut


def sjekk_swift(rel, linjer, treff):
    tekst = "\n".join(linjer)
    for n in nostet_foreach(tekst):
        treff.append(("nostet-foreach", rel, n, linjer[n - 1].strip()))
    for i, l in enumerate(linjer):
        s = l.strip()
        if s.startswith("//"):
            continue
        # formatter: ikke static/let-på-typenivå og ikke inne i en { … }()-initialiserer for en static
        if FORMATTER.search(l):
            forrige = "\n".join(linjer[max(0, i - 3):i + 1])
            if not re.search(r"\b(static|lazy)\s+(let|var)\b|^\s{0,4}(private |fileprivate )?let \w+", forrige, re.M):
                treff.append(("formatter", rel, i + 1, s))
        if "URLRequest(" in l and "timeoutInterval" not in "\n".join(linjer[i:i + 10]):
            treff.append(("tidsgrense", rel, i + 1, s))
        if re.search(r"\bdismiss\(\)", l) and not s.startswith("Button"):
            blokk = "\n".join(linjer[max(0, i - 3):i])
            if re.search(r"^\s*(try\s+)?await\b|=\s*(try\s+)?await\b", blokk, re.M) and "Task {" not in blokk:
                treff.append(("venter-for-lukk", rel, i + 1, s))
        if re.search(r"id:\s*\\\.offset", l):
            treff.append(("id-offset", rel, i + 1, s))
        if re.search(r"DispatchQueue\.main\.asyncAfter|Task\.sleep\(", l) and "/Services/" not in rel:
            treff.append(("fast-pause", rel, i + 1, s))
        if re.search(r"if\s+\w*(saving|loading|lagrer|laster|sender|sending|busy|deleting|sletter)\w*\s*\{\s*ProgressView", l, re.I):
            treff.append(("bytter-knapp", rel, i + 1, s))
        if re.search(r"\}\s*catch\s*\{", l):
            blokk = "\n".join(linjer[i:i + 4])
            if re.search(r"\b(ko|ventende|queue|koen|outbox)\.remove(All|First)?\b", blokk):
                treff.append(("ko-kaster", rel, i + 1, s))
        if re.search(r"try\?\s+await\s+[\w.]*\.(insert|update|delete|upsert\w*|lastOpp|rest|kall|rpc|slett|lagre|save|send)\w*\(", l):
            treff.append(("svelger-feil", rel, i + 1, s))
        if "Label(" in l and re.search(r"\bButton\b|label:", "\n".join(linjer[max(0, i - 1):i + 1])):
            etter = "\n".join(linjer[i:i + 7])   # .buttonStyle står ofte fem–seks linjer under (feiljakt 20.12.2026)
            if re.search(r"buttonStyle\(\.(bordered|borderedProminent|glass|glassProminent)\)", etter) or (
                    "frame(" in l and "Height" in l):
                treff.append(("label-knapp", rel, i + 1, s))
        m = re.search(r'\bselect(?:Alle)?\(\s*"(\w+)"\s*\)', l)
        if m and m.group(1) in VOKSER and "selectAlle" not in l:
            treff.append(("hele-tabellen", rel, i + 1, s))


def sjekk_js(rel, linjer, treff):
    for i, l in enumerate(linjer):
        neste = l + " " + " ".join(x.strip() for x in linjer[i + 1:i + 3])
        for m in re.finditer(r'from\("(\w+)"\)\.select\([^)]*\)([^;]{0,240})', neste):
            tabell, resten = m.group(1), m.group(2)
            if m.start() >= len(l) or "alleSider(" in l:
                continue
            if tabell in VOKSER and not re.search(r"\.(range|limit|eq|gte|lte|in|not|or|single|maybeSingle|filter)\(", resten):
                treff.append(("hele-tabellen", rel, i + 1, m.group(0)[:120]))


def sjekk_kt(rel, linjer, treff):
    for i, l in enumerate(linjer):
        if re.search(r"\brunBlocking\b|Thread\.sleep\(", l):
            treff.append(("android-blokkerer", rel, i + 1, l.strip()))
        if re.search(r"\bitems\(\s*[\w.]+\s*\)\s*\{", l):
            treff.append(("android-uten-nokkel", rel, i + 1, l.strip()))
        if re.search(r"\bSimpleDateFormat\(|DateTimeFormatter\.ofPattern\(", l) and not re.search(r"\b(val|private val)\s+\w+\s*=", l):
            treff.append(("formatter", rel, i + 1, l.strip()))


def kjor(mapper):
    treff = []
    for mappe in mapper:
        for p, rel in filer(mappe):
            linjer = p.read_text(encoding="utf-8", errors="ignore").splitlines()
            if p.suffix == ".swift":
                sjekk_swift(rel, linjer, treff)
            elif p.suffix == ".kt":
                sjekk_kt(rel, linjer, treff)
            else:
                sjekk_js(rel, linjer, treff)
    return treff


def nokkel(t):
    # Linjenummer flytter seg; filnavn + kategori + selve linja er stabilt nok
    return f"{t[0]}|{t[1]}|{t[3]}"


def endrede_filer(sha):
    ut = subprocess.run(["git", "-C", str(ROT), "diff", "--name-only", f"{sha}..HEAD"], capture_output=True, text=True)
    if ut.returncode != 0:
        sys.exit(f"Fant ikke commit {sha} (hent mer historikk: git fetch --depth=500 origin main)")
    return {l.strip() for l in ut.stdout.splitlines() if l.strip()}


# ───────────── Nye linjer som stopper pushen (Tor 21.12.2026) ─────────────
# Rapporten feilregister-analyse 21.12.2026: knappe-pillen ble meldt fem ganger og kom tilbake som «kjent» i grunnlinja,
# og tre prikker i knapper og statustekst ble funnet 25 ganger 7.12 og 32 ganger 21.12. Varsel hjalp ikke, så de stopper.
# Ingen grunnlinje: bare linjer som er nye i det som skal pushes, blir sett på.
UNNTAK = re.compile(r"sjekk-ok:\s*\S")
PRIKK_FILER = (".swift", ".kt", ".cs", ".js", ".ts", ".html")
PRIKK_HOPP = ("supabase/", "/supabase/", "/functions/", ".github/", "feiljakt/", ".min.js",
              # Elisabeths apper: designet der bestemmer hun
              "vaner-android/", "loft-android/", "hard75-android/", "symptomer-android/", "mat-android/", "trening/",
              *(f"e{n}-android/" for n in range(1, 100)))  # apper hun har bestilt selv
_STRENG = {
    "c": re.compile(r'"((?:[^"\\\n]|\\.)*)"|//.*$'),
    "js": re.compile(r'"((?:[^"\\\n]|\\.)*)"|\'((?:[^\'\\\n]|\\.)*)\'|`((?:[^`\\\n]|\\.)*)`|//.*$|<!--.*?-->'),
}
_TEKSTNODE = re.compile(r">([^<>{}$=;]*(?:…|\.\.\.|&hellip;|&#8230;|&#x2026;)[^<>{}$=;]*)<")
_PRIKKER = re.compile(r"…|\\u\{?2026\}?|&hellip;|&#8230;|&#x2026;|[\wæøåÆØÅ»)!?%] ?\.\.\.(?!\w)")   # også Swifts \\u{2026}
_BARE_PRIKKER = re.compile(r"^\s*(?:…|\.\.\.|\\u\{?2026\}?)\s*$")
# Ikke tekst Tor ser: logg og feilsøking, tekst til KI, og kode som bare leter etter eller bytter ut tegnet
# 22.12.2026 (feiljakt fe-oppsett-2): unntakene var for vide og slapp gjennom de vanligste formene.
# Logg: bare navn som faktisk er logging (logg, Feillogg, kiLogg, loggFeil, logError …) – ikke «Dialog», loggUt/loggInn, logo.
_LOGG = re.compile(r"\bprint\(|debugPrint\(|NSLog\(|os_log|console\.\w+\(|"
                   r"\b(?:[Ll]ogg?|[Ll]ogger|\w*(?:Logg|logg|Log|Logger|logger)|logg?(?!Ut|Inn|In[A-Z(]|Out|ged)[A-Z]\w*)\s*[.(]|"
                   r"\bLog\.\w+\(|Debug\.|Trace\.|assert\w*\(|fatalError\(|precondition")
# Tekst til KI: bare når strengen selv er det som sendes – tilordnet en prompt/instruks, eller første argument i et kall
# på noe med KI-navn. En variabel som heter claudeJobber gjør ikke «Tenker…» til KI-tekst.
_KI = re.compile(r'(?i)\b(?:\w*(?:prompt|instruks)\w*|system)\s*(?:\+?=(?!=)|:)\s*(?:\[\s*)?""|'
                 r'\b\w*(?:claude|gemini|anthropic|haiku|sonnet)\w*(?:\.\w+)*\s*\(\s*(?:\w+\s*:\s*)?""')
_KI2 = re.compile(r'\b(?:KI|ki[A-Z_]\w*|\w+KI|ki(?:tekst|svar|kall)\w*)(?:\.\w+)*\s*\(\s*(?:\w+\s*:\s*)?""')
# Kode som leter etter eller bytter ut tegnet. Sammenligning (==, !=, case "…":) gjelder bare strengen som selv sammenlignes
# – se _SAMMENLIGNES_FOR/_ETTER – ikke hele linja: «case .laster: return "Laster…"» og «x == nil ? "Sender…" : "Send"» vises.
_TEKSTKODE = re.compile(r"hasSuffix|hasPrefix|replacingOccurrences|\.replace(?:All)?\(|\.contains\(|components\(|\.split\(|range\(of|"
                        r"trimmingCharacters|endsWith|startsWith|indexOf|\.includes\(|[Rr]egex|RegExp|\.trim\w*\(")
_SAMMENLIGNES_ETTER = re.compile(r"\s*(?:==|!=)")
# Forhåndsvisning av lengre innhold kortes av som i Mail (designreglene punkt 6)
_UTDRAG = re.compile(r"(?i)\.prefix\(|\.slice\(|substring|\.take\(|truncat|forh[aå]ndsvis|preview|snippet|sammendrag|utdrag|kutt-ok")


def _git(*a):
    return subprocess.run(["git", "-C", str(ROT), *a], capture_output=True, text=True).stdout


def nye_linjenumre():
    """{fil: {linjenummer}} for linjer som er nye eller endret i det som skal pushes: commits som ikke er på
    origin/main, arbeidskopien og nye filer. Linjer som bare er flyttet (samme tekst fjernet et annet sted), er ikke nye."""
    import for_push
    basis = for_push.basis()
    fjernet, lagt, fil, nr = {}, {}, None, 0
    for l in _git("diff", "-U0", basis).splitlines():
        if l.startswith("+++ "):
            fil = l[6:] if l.startswith("+++ b/") else None
        elif l.startswith("---"):
            continue
        elif l.startswith("@@"):
            m = re.match(r"@@ -\S+ \+(\d+)", l)
            nr = int(m.group(1)) if m else 0
        elif l.startswith("-"):
            k = l[1:].strip()
            if len(k) > 12:           # korte linjer («} catch {», «}») sier ingenting om flytting
                fjernet[k] = fjernet.get(k, 0) + 1
        elif l.startswith("+") and fil:
            lagt.setdefault(fil, []).append((nr, l[1:].strip()))
            nr += 1
    nye = {}
    for f, linjer in lagt.items():
        for n, k in linjer:
            if fjernet.get(k, 0) > 0:
                fjernet[k] -= 1
            else:
                nye.setdefault(f, set()).add(n)
    for f in _git("ls-files", "-o", "--exclude-standard").splitlines():
        f = f.strip()
        try:
            nye[f] = set(range(1, len((ROT / f).read_text(encoding="utf-8", errors="ignore").splitlines()) + 1))
        except (OSError, UnicodeError):
            pass
    bare = for_push.bare_filer()
    if bare is not None:
        nye = {f: n for f, n in nye.items() if f in bare}
    return nye


def _er_kommentar(s):
    return s.startswith(("//", "*", "/*", "<!--", "#"))


_RAMME = re.compile(r"buttonStyle\(\.(bordered|borderedProminent|glass|glassProminent)\)")
# Køer heter ko, koen, ventende, venter (Løft), queue, outbox – eller noe som slutter på «ko» (handleKo, lagringsko)
_KO_KAST = re.compile(r"\b(?:\w*[kK]o|koen|ventende|venter|queue|outbox)(?:\.\w+)*\.remove(?:All|First)?\b")


def _knappeblokk(linjer, i):
    """Linjene en Button som starter på linje i (0-basert) dekker: (slutt, rammelinje eller None). Følger parenteser og
    krøllparenteser til knappen er lukket (også «} label: {»), og tar med modifikatorene under (.buttonStyle står ofte der)."""
    dybde, j, apnet = 0, i, False
    while j < len(linjer) and j < i + 80:
        kode = re.sub(r'"(?:[^"\\\n]|\\.)*"', '""', linjer[j])
        dybde += kode.count("{") + kode.count("(") - kode.count("}") - kode.count(")")
        apnet = apnet or "{" in kode or "(" in kode
        neste = linjer[j + 1].strip() if j + 1 < len(linjer) else ""
        if apnet and dybde <= 0 and not neste.startswith(("label:", "} label", "{")):
            break
        j += 1
    slutt = min(j, len(linjer) - 1)
    k = slutt + 1
    while k < len(linjer) and k <= slutt + 12 and linjer[k].strip().startswith((".", "//", "#if", "#endif", "#else")):
        k += 1
    ramme = next((x for x in range(i, k) if _RAMME.search(linjer[x])), None)
    return slutt, ramme


_LABEL = re.compile(r"(?<![A-Za-z])Label\(")   # ikke .accessibilityLabel(


def _i_verktoylinje_eller_meny(linjer, x):
    """Label i systemets verktøylinje eller som rad i en meny er riktig (IOS-DESIGNREGLER punkt 2: symbol OG tittel) og kan ikke
    bli en pille – systemet tegner den. Leter oppover etter linjene som er rykket mindre inn (22.12.2026: 30 av 44 treff var slike)."""
    innrykk = len(linjer[x]) - len(linjer[x].lstrip())
    for y in range(x, max(-1, x - 120), -1):
        l = linjer[y]
        if not l.strip():
            continue
        n = len(l) - len(l.lstrip())
        if y != x and n >= innrykk:
            continue
        innrykk = n
        if re.search(r"\bToolbarItem(Group)?\b", l):
            return True
        if y != x and re.search(r"\b(Menu|contextMenu|Picker)\b.*\{\s*$", l):
            return True
        if re.search(r"\b(var|func|struct)\b.*\{\s*$", l):
            return "ToolbarContent" in l
    return False


def stopp_monstre_swift(linjer):
    """Knappe-pillen og kø-kasteren: [(kategori, linjenummer, linjene som utgjør mønsteret)].
    22.12.2026 (fe-oppsett-2): knappen følges fra Button-linja til den er lukket, så Label i en HStack inne i knappen og
    .buttonStyle langt under også fanges – før så sjekken bare én linje opp og seks ned."""
    funn, sett = [], set()
    for i, l in enumerate(linjer):
        if _er_kommentar(l.strip()):
            continue
        if re.search(r"\bButton\b\s*[({]", l) or re.search(r"\bButton\b\s*$", l.split("//")[0].rstrip()):
            slutt, ramme = _knappeblokk(linjer, i)
            if ramme is not None:
                for x in range(i, slutt + 1):
                    if _LABEL.search(linjer[x]) and not _er_kommentar(linjer[x].strip()) and x not in sett and not _i_verktoylinje_eller_meny(linjer, x):
                        # en knapp inni knappen (meny-rad) har sin egen blokk; Label der hører ikke til denne rammen
                        indre = any(y != i and re.search(r"\b(Button|Menu|Picker)\b\s*[({]", linjer[y]) for y in range(i + 1, x + 1))
                        if not indre:
                            sett.add(x)
                            funn.append(("label-knapp", x + 1, {x + 1, ramme + 1}))
        # Den gamle nærhetsregelen beholdes ved siden av: rammen kan stå på beholderen rundt knappene (HStack { … }.buttonStyle(.bordered))
        if _LABEL.search(l) and i not in sett and not _i_verktoylinje_eller_meny(linjer, i) and re.search(r"\bButton\b|label:", "\n".join(linjer[max(0, i - 1):i + 1])):
            stil = [j for j in range(i, min(len(linjer), i + 7)) if _RAMME.search(linjer[j])]
            if stil or ("frame(" in l and "Height" in l):
                sett.add(i)
                funn.append(("label-knapp", i + 1, {i + 1} | {j + 1 for j in stil[:1]}))
        # Brikker som ruller sidelengs i en liten boble: Tor så ikke at det var flere (Søppel-menyen i Gjøreliste, meldt to ganger)
        if re.search(r"\.popover\(", l):
            inn = len(l) - len(l.lstrip())
            for y in range(i + 1, min(len(linjer), i + 40)):
                if linjer[y].strip() and len(linjer[y]) - len(linjer[y].lstrip()) <= inn:
                    break
                if re.search(r"ScrollView\(\s*\.horizontal", linjer[y]):
                    funn.append(("popover-rull", y + 1, {y + 1}))
        if re.search(r"\}\s*catch\s*\{", l):   # bare catch uten mønster: «catch let avvist as …» er nettopp den bevisste 4xx-veien
            kast = [j for j in range(i, min(len(linjer), i + 4)) if _KO_KAST.search(linjer[j])]
            if kast:
                funn.append(("ko-kaster", i + 1, {i + 1} | {j + 1 for j in kast}))
    return funn


def prikker_i_linje(l, endelse):
    """Tekst med tre prikker som Tor vil se på skjermen, i én linje. Gir teksten, eller None når linja er grei."""
    s = l.strip()
    if not s or _er_kommentar(s) or UNNTAK.search(l):
        return None
    rx = _STRENG["c" if endelse in (".swift", ".kt", ".cs") else "js"]
    # (tekst, det som står foran strengen, det som står etter) – for å se om akkurat denne strengen sammenlignes
    strenger = [(next((g for g in m.groups() if g is not None), None), l[:m.start()], l[m.end():]) for m in rx.finditer(l)]
    strenger = [x for x in strenger if x[0] is not None]
    kode = rx.sub(lambda m: '""' if any(g is not None for g in m.groups()) else "", l)   # linja uten tekst og kommentarer
    if endelse in (".html", ".js", ".ts"):
        strenger += [(m.group(1), "", "") for m in _TEKSTNODE.finditer(l)]
    for tekst, foran, etter in strenger:
        rent = re.sub(r"\$\{[^{}]*\}", "X", tekst)     # innsatte verdier er kode: ${...x} og \(a...b), også med parenteser inni
        for _ in range(6):
            kortere = re.sub(r"\\?\([^()]*\)", "X", rent) if "\\(" in rent else rent
            if kortere == rent:
                break
            rent = kortere
        if not _PRIKKER.search(rent) and not _BARE_PRIKKER.match(rent):
            continue
        # Strengen sammenlignes med noe (== "…", case "…":) – da er den kode, ikke tekst som vises. Bare denne strengen slippes.
        if _SAMMENLIGNES_ETTER.match(etter) or (re.search(r"(?:==|!=)\s*$", foran)
                                               or re.search(r"\bcase\s+(?:\"\"\s*,\s*)*$", rx.sub('""', foran))):
            continue
        if _LOGG.search(kode) or _KI.search(kode) or _KI2.search(kode) or _TEKSTKODE.search(kode) or _UTDRAG.search(l):
            return None
        if _BARE_PRIKKER.match(rent) and not re.search(r'\+\s*""|""\s*\+', kode):
            # En ren «…» alene er lov: knappen som bare tar fram flere valg (Tor 21.12.2026), eller tegnet i en tabell.
            # «…» limt på en tekst med + er kutting og stopper (forhåndsvisning med prefix/utdrag er alt sluppet gjennom).
            continue
        return tekst.strip()
    return None


def unntak_i_koden():
    """Alle linjer merket sjekk-ok i appkoden: [(fil, linje, grunn)]."""
    ut = _git("grep", "-n", "-I", "sjekk-ok:", "--", *[f"*{e}" for e in PRIKK_FILER])
    funn = []
    for l in ut.splitlines():
        d = l.split(":", 2)
        if len(d) == 3 and not d[0].startswith(".github/"):
            funn.append((d[0], d[1], d[2].split("sjekk-ok:", 1)[1].replace("-->", "").strip()[:100]))
    return funn


def andre_unntak():
    """De andre merkene som slår av en stopp (22.12.2026, fe-oppsett-3: de ble ikke talt noe sted):
    balanse-ok og storrelse-ok gjelder bare pushen de kom i (parentes- og størrelsessjekken i for_push.py), kutt-ok gjelder linja.
    Gir {merke: [(fil, linje, teksten etter merket)]}."""
    ut = {}
    for merke in ("balanse-ok", "storrelse-ok", "kutt-ok"):
        rader = []
        for l in _git("grep", "-n", "-I", merke, "--", "*.swift", "*.kt", "*.kts", "*.ts", "*.js", "*.cs", "*.xaml", "*.html", "*.css").splitlines():
            d = l.split(":", 2)
            if len(d) == 3 and not d[0].startswith((".github/", "design/")):
                rader.append((d[0], d[1], d[2].split(merke, 1)[1].lstrip(": ").replace("-->", "").strip()[:100]))
        ut[merke] = rader
    return ut


def nye_linjer_stopp():
    """Stopper pushen (gir 1) når en NY linje har knappe-pillen, kø-kasteren eller tre prikker i tekst som vises."""
    try:
        nye = nye_linjenumre()
    except Exception as e:   # sjekken skal aldri velte resten
        print(f"(nye linjer ble ikke sjekket: {e})")
        return 0
    piller, kastere, prikker, rull, unntak, sett = [], [], [], [], 0, 0
    for f in sorted(nye):
        p = ROT / f
        if p.suffix not in PRIKK_FILER or any(h in f for h in HOPP_OVER) or not p.is_file():
            continue
        linjer = p.read_text(encoding="utf-8", errors="ignore").splitlines()
        mine = {n for n in nye[f] if n <= len(linjer)}
        sett += len(mine)
        unntak += sum(1 for n in mine if UNNTAK.search(linjer[n - 1]))
        if p.suffix == ".swift" and not f.startswith(".github/"):
            for kat, nr, deler in stopp_monstre_swift(linjer):
                if not deler & mine or any(UNNTAK.search(linjer[d - 1]) for d in deler):
                    continue
                {"label-knapp": piller, "popover-rull": rull}.get(kat, kastere).append(f"{f}:{nr}  {linjer[nr - 1].strip()[:90]}")
        if not any(h in f or f.startswith(h) for h in PRIKK_HOPP):
            for n in sorted(mine):
                tekst = prikker_i_linje(linjer[n - 1], p.suffix)
                if tekst is not None:
                    prikker.append(f"{f}:{n}  «{tekst[:70]}»")
    strek = "═" * 72
    alle = len(unntak_i_koden())
    if not (piller or kastere or prikker or rull):
        print(f"✓ Nye linjer ({sett}): ingen knappe-pille, kø-kaster eller tre prikker i tekst. "
              f"Unntak merket sjekk-ok: {unntak} i denne pushen, {alle} i hele koden.")
        return 0
    print(f"\n{strek}\nSTOPP – IKKE PUSH ENNÅ (nye linjer). Rett selv og kjør sjekken på nytt – ikke spør Tor.\n{strek}")
    if piller:
        print(f"KNAPPE-PILLEN – {len(piller)} ny(e) knapp(er) med Label og ramme. Blir en høy pille uten tekst når plassen er trang\n"
              "(Tor har meldt den fem ganger):\n" + "\n".join("   " + x for x in piller[:12]) + "\n"
              "   Slik retter du: bytt  Label(\"Tekst\", systemImage: \"x\")  med  KnappEtikett(tekst: \"Tekst\", symbol: \"x\")\n"
              "   fra pakken Felles (felles/Sources/Felles/KnappEtikett.swift: egen Text + Image, fixedSize, fast høyde).\n"
              "   Ikke Label, og ikke minHeight/maxHeight på knappeteksten.\n"
              "   Har knappen garantert god plass (alene på full bredde):  // sjekk-ok: <hvorfor>  på Label-linja.\n")
    if rull:
        print("BRIKKER SOM RULLER SIDELENGS I EN BOBLE – Tor ser ikke at det er flere (Søppel-menyen, meldt to ganger):\n"
              + "\n".join("   " + x for x in rull[:12]) + "\n"
              "   Slik retter du: vis valgene som rader under hverandre, eller la brikkene brytes over flere linjer.\n")
    if kastere:
        print(f"KØ-KASTEREN – {len(kastere)} nytt sted der køen fjerner endringen i catch. Det Tor skrev, blir borte ved 429/5xx:\n"
              + "\n".join("   " + x for x in kastere[:12]) + "\n"
              "   Slik retter du: fjern endringen fra køen bare når den er lagret, eller når feilen skyldes selve raden (4xx utenom\n"
              "   408 og 429). Ved nettfeil, 408, 429, 5xx og utløpt innlogging skal den bli liggende og prøves igjen.\n"
              "   Skiller koden alt på feilkoden:  // sjekk-ok: <hvorfor>  på catch-linja.\n")
    if prikker:
        print(f"TRE PRIKKER I TEKST SOM VISES – {len(prikker)} ny(e) linje(r) (Tor: «aldri vis elipser», presisert 21.12.2026):\n"
              + "\n".join("   " + x for x in prikker[:15]) + ("\n   (og flere)" if len(prikker) > 15 else "") + "\n"
              "   Slik retter du: ta bort prikkene og skriv teksten kortere, så hele får plass. «Sender…» blir «Sender»\n"
              "   (hjulet viser at det jobbes), «Søk…» blir «Søk», «Endre…» blir «Endre».\n"
              "   I menyer og på knapper som åpner flere valg: symbol (systemImage: \"ellipsis\" eller \"ellipsis.circle\"), ikke prikker.\n"
              "   Lov uten merke: en ren «…»-knapp som bare åpner en meny, kommentarer, logg og tekst som sendes til KI.\n"
              "   Forhåndsvisning av lengre innhold (e-posttekst, sammendrag, notat) som kortes av som i Mail:\n"
              "   // sjekk-ok: <hvorfor>  på samme linje (HTML: <!-- sjekk-ok: <hvorfor> -->).\n")
    print(f"Unntak merket sjekk-ok: {unntak} i denne pushen, {alle} i hele koden (liste: feil-sjekk.py --unntak).\n")
    return 1


def funksjoner_uten_grant():
    """Varsler om migrasjoner som lager en databasefunksjon uten grant. Nye funksjoner i public er lukket (22.12.2026), og
    drop + create mister rettighetene: appen får da 404/403. «create or replace» av en kjent funksjon er greit. Stopper ikke."""
    basis = "origin/main" if _git("rev-parse", "--verify", "-q", "origin/main").strip() else "HEAD"
    endret = {f for f in (_git("diff", "--name-only", basis) + _git("ls-files", "--others", "--exclude-standard")).split("\n") if f.endswith(".sql") and "/sikkerhet/" not in f}
    if not endret:
        return
    fns = re.compile(r"\bcreate\s+(?:or\s+replace\s+)?function\s+(?:public\.)?\"?(\w+)\"?\s*\(.*?\breturns\s+(\w+)", re.I | re.S)
    varsler = []
    for f in sorted(endret):
        p = ROT / f
        if not p.exists():
            continue
        sql = re.sub(r"--[^\n]*", "", p.read_text(errors="replace"))
        for navn, svar in fns.findall(sql):
            if svar.lower() in ("trigger", "event_trigger"):
                continue
            har_grant = re.search(r"\bgrant\s+(?:execute|all)[^;]*\bfunctions?\b[^;]*\b" + navn + r"\b", sql, re.I)
            lukket = re.search(r"\brevoke\s+(?:execute|all)[^;]*\bfunctions?\b[^;]*\b" + navn + r"\b", sql, re.I)
            droppet = re.search(r"\bdrop\s+function\b[^;]*\b" + navn + r"\b", sql, re.I)
            if har_grant or (lukket and not droppet):
                continue
            kjent = _git("grep", "-liE", r"function +(public\.)?" + navn + r" *\(", basis, "--", "*.sql").strip()
            if kjent and not droppet:
                continue
            bruk = [b.split(":", 1)[-1] for b in _git("grep", "-lwF", navn, "--", "*.swift", "*.kt", "*.cs", "*.html", "*.js", "*.ps1", "*.py", ":!.github").split("\n") if b]
            varsler.append((f, navn, "laget på nytt (drop + create)" if droppet else "ny", bruk))
    if varsler:
        print(f"! {len(varsler)} databasefunksjon(er) uten grant. Nye funksjoner i public er lukket for appene (supabase/README.md):")
        for f, navn, hva, bruk in varsler:
            print(f"    {f}: {navn} er {hva}" + (f" og kalles fra {', '.join(bruk[:3])} – legg til: grant execute on function public.{navn}(…) to authenticated;"
                  if bruk else ". Kaller en app den, legg til grant. Kaller bare serveren den: skriv revoke … from public, så er det tydelig."))


def nye_unntak_i_pushen():
    """Linjer i det som skal pushes, som legger til et merke som slår av en stopp. Skrives ut så det synes i chatten og loggen."""
    try:
        import for_push
        _, lagt_til, _ = for_push.endring()
    except Exception:
        return
    nye = [(f, l[1:].strip()[:110]) for f, linjer in lagt_til.items() if not f.startswith((".github/", "design/"))
           for l in linjer if re.search(r"balanse-ok|storrelse-ok|kutt-ok|sjekk-ok:", l)]
    if nye:
        print(f"! {len(nye)} ny(e) linje(r) i denne pushen slår av en stopp (balanse-ok/storrelse-ok: hele fila, bare denne pushen). Si det til Tor i svaret:")
        for f, l in nye[:10]:
            print(f"    {f}: {l}")


def main():
    argv = sys.argv[1:]
    sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
    import for_push
    bestilt, skisse, argv = for_push.fra_argv(argv)
    tors_ja, argv = for_push.ta_flagg(argv, "--tors-ja")
    punkter, argv = for_push.ta_flagg(argv, "--punkter")
    monster, argv = for_push.ta_flagg(argv, "--monster")
    sys.argv = sys.argv[:1] + argv
    if "--unntak" in argv:
        alle = unntak_i_koden()
        print(f"# Unntak merket sjekk-ok – {len(alle)}")
        for f, n, grunn in alle:
            print(f"- `{f}:{n}` {grunn}")
        for merke, rader in andre_unntak().items():
            hva = {"balanse-ok": "slo av parentessjekken for fila i pushen det kom i", "storrelse-ok": "slo av størrelsessjekken for fila i pushen det kom i",
                   "kutt-ok": "lar linja kutte tekst (forhåndsvisning)"}[merke]
            print(f"\n# Merket {merke} – {len(rader)} ({hva})")
            for f, n, grunn in rader:
                print(f"- `{f}:{n}` {grunn}")
        return 0
    for_push_status = 0
    siden = None
    if "--selvtest" in argv:
        proever = [("ViewThatFits(in: .vertical) {\n ForEach((1...3).reversed(), id: \\.self) { n in\n  ForEach([8.0, 3.0], id: \\.self) { l in Text(\"\") }\n }\n}", 1),
                   ("ViewThatFits { ForEach(a.filter { $0.x }) { n in if n > 1 { ForEach(b) { Text($0) } } } }", 1),
                   ("ViewThatFits { ForEach(a) { n in VStack { ForEach(b.prefix(n)) { rad($0) } } } }", 0),
                   ("ViewThatFits { VStack { ForEach(a) { n in ForEach(b) { rad($0) } } } }", 0),
                   ("VStack { ForEach(a) { n in ForEach(b) { rad($0) } } }", 0)]
        feil = [k for k, n in proever if len(nostet_foreach(k)) != n]
        print("✓ nostet-foreach" if not feil else f"✗ nostet-foreach: {feil}")
        return 1 if feil else 0
    if "--siden" in argv:
        i = argv.index("--siden"); siden = argv[i + 1]; argv = argv[:i] + argv[i + 2:]
    args = [a for a in argv if not a.startswith("--")]
    mapper = [ROT / a for a in args] if args else [p for p in ROT.iterdir() if p.is_dir() and not p.name.startswith(".")]
    treff = kjor(mapper)
    if siden:
        endret = endrede_filer(siden)
        treff = [t for t in treff if t[1] in endret]
    if "--lagre" in sys.argv:
        nye_nokler = {nokkel(t) for t in treff}
        # Begrenset kjøring (mapper eller --siden): behold grunnlinja for alt utenfor det som ble sjekket,
        # ellers melder neste --nye alle gamle treff i de andre appene som nye (feiljakt 2026-12-07-gj-b01-07).
        if (args or siden) and GRUNNLINJE.exists():
            prefikser = tuple((ROT / a).resolve().relative_to(ROT.resolve()).as_posix().rstrip("/") + "/" for a in args)

            def i_omfang(k):
                rel = k.split("|", 2)[1] if k.count("|") >= 2 else ""
                if siden and rel not in endret:
                    return False
                return not prefikser or rel.startswith(prefikser)
            nye_nokler |= {k for k in json.loads(GRUNNLINJE.read_text(encoding="utf-8")) if not i_omfang(k)}
        # Grunnlinja kan bare SYNKE (Tor 21.12.2026). Den vokste fra 263 til 678 på 16 dager fordi hver feiljakt lagret alt
        # som var pushet siden sist som «kjent». Treff som ikke sto der fra før, legges ikke inn uten Tors ja.
        nektet = 0
        if GRUNNLINJE.exists():
            gammel = set(json.loads(GRUNNLINJE.read_text(encoding="utf-8")))
            if tors_ja and tors_ja.strip():
                print(f"Tors ja: «{tors_ja.strip()[:160]}» – {len(nye_nokler - gammel)} nye treff legges inn i grunnlinja.")
            else:
                nektet = len(nye_nokler - gammel)
                nye_nokler &= gammel
            print(f"Grunnlinje: {len(gammel)} → {len(nye_nokler)} treff ({GRUNNLINJE.relative_to(ROT)})")
        GRUNNLINJE.write_text(json.dumps(sorted(nye_nokler), ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
        if nektet:
            print(f"{nektet} treff sto ikke i grunnlinja fra før og er IKKE lagt inn – den kan bare synke.\n"
                  "   De vises fortsatt med --nye til de er rettet. Ikke spør Tor om dette for å få en kjøring gjennom.\n"
                  "   Bare hvis Tor selv har sagt at de skal godtas: --lagre --tors-ja \"<det Tor skrev, ordrett>\".")
        return
    if "--nye" in sys.argv and GRUNNLINJE.exists():
        kjent = set(json.loads(GRUNNLINJE.read_text(encoding="utf-8")))
        treff = [t for t in treff if nokkel(t) not in kjent]
    navn = {k: (n, f) for k, n, f in kategorier()}
    print(f"# Feilsjekk – {len(treff)} treff\n")
    for k, n, f in kategorier():
        mine = [t for t in treff if t[0] == k]
        if not mine:
            continue
        print(f"## {n} ({len(mine)})\n{f}\n")
        for _, rel, ln, s in mine:
            print(f"- `{rel}:{ln}` {s[:110]}")
        print()
    if "--nye" in argv and not siden:
        for_push_status = for_push.sjekk(bestilt, skisse, bare_kode="--bare-kode" in argv,
                                         punkter=punkter, monster=monster, krev_punkter=True)
        if for_push.lokalt():
            if nye_linjer_stopp():
                for_push_status = 1
            krasj = [t for t in kjor([ROT / a for a in args] + [ROT / "felles"] if args else mapper) if t[0] == "nostet-foreach"]
            if krasj:
                print("STOPP: ForEach rett i ForEach inne i ViewThatFits krasjer appen:\n" + "\n".join(f"   {r}:{n}  {x[:90]}" for _, r, n, x in krasj))
                for_push_status = 1
            nye_unntak_i_pushen()
            funksjoner_uten_grant()
    return for_push_status


if __name__ == "__main__":
    sys.exit(main() or 0)
