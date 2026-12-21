#!/usr/bin/env python3
"""Henter Dark Reader fra npm og gjør den klar for Tors verktøy.

Bruk:  python3 chrome/vendor/darkreader/oppdater.py 4.9.135

Dark Readers API-fil legger et lite skript («proxy») inn i siden som innebygd skript. Det stopper
Chrome i utvidelser (MV3). Derfor:
  1. proxy.js  = funksjonen injectProxy klippet ut, kjøres i sidens egen verden (world MAIN i manifestet)
                 når darkreader.js ber om det med hendelsen __tv__proxy.
  2. darkreader.js = originalen, der den innebygde skript-biten er byttet ut med den hendelsen.
Skriptet stopper med feil hvis en ny versjon ikke lenger ser slik ut – da må dette ses på igjen.
"""
import io, json, re, sys, tarfile, urllib.request, pathlib

versjon = sys.argv[1]
her = pathlib.Path(__file__).parent
data = urllib.request.urlopen(f"https://registry.npmjs.org/darkreader/-/darkreader-{versjon}.tgz").read()
tar = tarfile.open(fileobj=io.BytesIO(data))
kilde = tar.extractfile("package/darkreader.js").read().decode().replace("\r\n", "\n")
lisens = tar.extractfile("package/LICENSE").read().decode()

# 1. Klipp ut injectProxy (fra «    function injectProxy(» til første «\n    }\n» på samme innrykk).
start = kilde.index("    function injectProxy(")
slutt = kilde.index("\n    }\n", start) + len("\n    }\n")
proxy = kilde[start:slutt]

# 2. Bytt ut den innebygde skript-biten med en hendelse.
monster = re.compile(
    r"\{\s*const proxyScript = createOrUpdateScript\(\"darkreader--proxy\"\);.*?proxyScript\.remove\(\);\s*\}",
    re.S)
ny = ('document.dispatchEvent(new CustomEvent("__tv__proxy", {detail: JSON.stringify('
      '[enableStyleSheetsProxy, enableCustomElementRegistryProxy])}));')
kilde, antall = monster.subn(ny, kilde)
assert antall == 1, f"fant {antall} proxy-blokker, ventet 1"

# 2b. To feil i Dark Reader som krasjer på Google Sites og Drive (app_feil 20.12.2026): en variabel som alt er
#     fjernet (varDeclarations.get gir undefined) og document.body som er null. Små vakter, samme oppførsel ellers.
RETT = [
    ("            function rebuildVarRule(key) {\n                const {rule, target, index} = varDeclarations.get(key);",
     "            function rebuildVarRule(key) {\n                const tvVar = varDeclarations.get(key);\n                if (!tvVar) return;\n                const {rule, target, index} = tvVar;"),
    ("            forEach(document.body.children, (el) => {",
     "            forEach(document.body ? document.body.children : [], (el) => {"),
]
for gammel, ny in RETT:
    assert kilde.count(gammel) == 1, "Dark Reader-retting passer ikke lenger: " + gammel[:60]
    kilde = kilde.replace(gammel, ny)

(her / "darkreader.js").write_text(
    f"// Tors verktøy: endret av oppdater.py (innebygd proxy-skript byttet med hendelsen __tv__proxy). // balanse-ok (tegn i tekststrenger)\n" + kilde)
(her / "proxy.js").write_text(
    f"// Dark Reader v{versjon} – funksjonen injectProxy, klippet ut av oppdater.py. MIT, se LICENSE.\n"
    "// Kjører i sidens egen verden og starter først når mørk modus slås på for siden.\n"
    "(() => {\n" + proxy +
    "    document.addEventListener('__tv__proxy', (e) => {\n"
    "        let a = [true, true];\n"
    "        try { a = JSON.parse(e.detail); } catch (feil) { /* bruker standard */ }\n"
    "        injectProxy(!!a[0], !!a[1]);\n"
    "    });\n})();\n")
(her / "LICENSE").write_text(lisens)

# 3. Rettelsene for enkeltnettsteder (ca. 3000). De følger ikke med npm-pakken, så de hentes fra
#    Dark Readers kildekode og gjøres om til JSON. bakgrunn.js slår opp i den for hvert nettsted.
raa = urllib.request.urlopen(
    "https://raw.githubusercontent.com/darkreader/darkreader/main/src/config/dynamic-theme-fixes.config"
).read().decode().replace("\r\n", "\n")
SEKSJONER = {"INVERT": "invert", "CSS": "css", "IGNORE INLINE STYLE": "ignoreInlineStyle",
             "IGNORE IMAGE ANALYSIS": "ignoreImageAnalysis"}
felles, sider = {}, []
for blokk in re.split(r"\n={10,}\n", raa):
    linjer = blokk.strip("\n").split("\n")
    monstre, i = [], 0
    while i < len(linjer) and linjer[i].strip():
        monstre.append(linjer[i].strip()); i += 1
    rett, naa = {}, None
    for linje in linjer[i:]:
        if linje.strip() in SEKSJONER:
            naa = SEKSJONER[linje.strip()]; rett[naa] = []
        elif re.fullmatch(r"[A-Z][A-Z ]{3,}", linje.strip()):
            naa = "_ukjent"; rett[naa] = []  # seksjon vi ikke bruker (f.eks. IGNORE CSS URL)
        elif naa == "css":
            rett[naa].append(linje)
        elif naa and linje.strip():
            rett[naa].append(linje.strip())
    rett.pop("_ukjent", None)
    if "css" in rett:
        rett["css"] = "\n".join(rett["css"]).strip()
    rett = {k: v for k, v in rett.items() if v}
    if not monstre or not rett:
        continue
    if monstre == ["*"]:
        felles = rett
    else:
        sider.append({"m": monstre, **rett})
assert felles and len(sider) > 1000, f"uventet format: {len(sider)} nettsteder"
(her / "rettelser.json").write_text(json.dumps({"felles": felles, "sider": sider}, ensure_ascii=False, separators=(",", ":")))
print("Dark Reader", versjon, "klar,", len(sider), "nettsteder med rettelser")
