#!/usr/bin/env python3
"""Feilsjekk for Tors apper (Tor 4.12.2026).

Leter etter kodemønstre som har gitt Tor feil før: hakking, treg lukking, ting som laster
for mye eller for lite, og knapper/innhold som forsvinner. Se FEILJAKT.md for bakgrunnen
og hvilken feil hvert mønster kom fra.

Sjekken stopper ingen bygg. Den lager en rapport som den faste feiljakten (planlagt oppgave)
og app-chattene bruker til å finne kandidater. Hvert treff må vurderes – ikke alle er feil.

Bruk:
  python3 .github/scripts/feil-sjekk.py                 # rapport for alle appene
  python3 .github/scripts/feil-sjekk.py brev-ios        # bare én mappe
  python3 .github/scripts/feil-sjekk.py --nye           # bare treff som ikke var der sist (mot design/feil-grunnlinje.json)
  python3 .github/scripts/feil-sjekk.py --lagre         # skriv dagens treff som ny grunnlinje
  python3 .github/scripts/feil-sjekk.py --siden <commit> # bare filer endret siden den commiten (feiljakten bruker dette)

FØR PUSH (12.12.2026): med --nye kjøres også sperren i for_push.py. Den stopper (exit 1) når bestillingen
mangler eller er et spørsmål, og når endringen har en ny skjerm uten valgt skisse – og sier hvor lenge bygget
tar, og at du aldri skal vente på det:
  python3 .github/scripts/feil-sjekk.py --nye brev-ios --bestilt "<Tors ord>" [--skisse "<Tors valg>"]
"""
import subprocess
import json, pathlib, re, sys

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
        ("android-blokkerer", "Blokkerer hovedtråden (Android)",
         "runBlocking/Thread.sleep på hovedtråden fryser appen."),
        ("android-uten-nokkel", "Lazy-liste uten key (Android)",
         "items(...) uten key gjør at rader bytter innhold og mister tilstand når lista endres."),
    ]


def filer(mappe):
    for p in sorted(mappe.rglob("*")):
        if not p.is_file() or p.suffix not in (".swift", ".kt", ".js", ".html", ".ts"):
            continue
        rel = str(p.relative_to(ROT))
        if any(h in rel for h in HOPP_OVER) or rel.startswith(".github/"):
            continue
        yield p, rel


def sjekk_swift(rel, linjer, treff):
    tekst = "\n".join(linjer)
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


def main():
    argv = sys.argv[1:]
    sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
    import for_push
    bestilt, skisse, argv = for_push.fra_argv(argv)
    sys.argv = sys.argv[:1] + argv
    for_push_status = 0
    siden = None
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
            prefikser = tuple(str((ROT / a).resolve().relative_to(ROT.resolve())).rstrip("/") + "/" for a in args)

            def i_omfang(k):
                rel = k.split("|", 2)[1] if k.count("|") >= 2 else ""
                if siden and rel not in endret:
                    return False
                return not prefikser or rel.startswith(prefikser)
            nye_nokler |= {k for k in json.loads(GRUNNLINJE.read_text()) if not i_omfang(k)}
        GRUNNLINJE.write_text(json.dumps(sorted(nye_nokler), ensure_ascii=False, indent=1) + "\n")
        print(f"Grunnlinje lagret: {len(treff)} treff → {GRUNNLINJE.relative_to(ROT)}")
        return
    if "--nye" in sys.argv and GRUNNLINJE.exists():
        kjent = set(json.loads(GRUNNLINJE.read_text()))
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
        for_push_status = for_push.sjekk(bestilt, skisse)
    return for_push_status


if __name__ == "__main__":
    sys.exit(main() or 0)
