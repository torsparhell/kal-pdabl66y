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
import io, re, sys, tarfile, urllib.request, pathlib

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
print("Dark Reader", versjon, "klar")
