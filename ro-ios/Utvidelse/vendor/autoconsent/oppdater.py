#!/usr/bin/env python3
"""Henter DuckDuckGo autoconsent fra npm og gjør den klar for Tors verktøy.

Bruk:  python3 ro-ios/Utvidelse/vendor/autoconsent/oppdater.py 18.23.0

Autoconsent klikker bort kapselspørsmål og velger «avvis». Lisens MPL-2.0 (LICENSE i denne mappa).
Vi bruker pakkens ferdige filer for utvidelser (dist/addon-mv3):
  innhold.js          = content.bundle.js, uendret (bare en merkelinje øverst)
  compact-rules.json  = reglene, uendret
  bakgrunn-deler.js   = background.bundle.js der pakkens eget bakgrunnsskript (ikoner, utviklerpanel,
                        logging) er klippet bort. Igjen står hjelpefunksjonene, som legges i TV_AC.
                        Vårt eget bakgrunn.js gjør resten.
"""
import io, sys, tarfile, urllib.request, pathlib

versjon = sys.argv[1]
her = pathlib.Path(__file__).parent
data = urllib.request.urlopen(
    f"https://registry.npmjs.org/@duckduckgo/autoconsent/-/autoconsent-{versjon}.tgz").read()
tar = tarfile.open(fileobj=io.BytesIO(data))
les = lambda navn: tar.extractfile("package/" + navn).read().decode()

bak = les("dist/addon-mv3/background.bundle.js")
merke = "  // addon/background.ts\n"
assert bak.count(merke) == 1, "fant ikke bakgrunnsdelen"
for navn in ("snippets", "filterCompactRules", "extensionDefaultConfig"):
    assert navn in bak, navn + " mangler i ny versjon"
bak = bak[:bak.index(merke)] + (
    "  // Tors verktøy: pakkens eget bakgrunnsskript er klippet bort her (se oppdater.py).\n"
    "  globalThis.TV_AC = { snippets, filterCompactRules, extensionDefaultConfig };\n})();\n")

(her / "bakgrunn-deler.js").write_text(
    f"// DuckDuckGo autoconsent v{versjon}, endret av oppdater.py. MPL-2.0, se LICENSE. // balanse-ok\n" + bak)
(her / "innhold.js").write_text(
    f"// DuckDuckGo autoconsent v{versjon}, content.bundle.js uendret bortsett fra denne linja. MPL-2.0. // balanse-ok\n"
    + les("dist/addon-mv3/content.bundle.js"))
(her / "compact-rules.json").write_text(les("dist/addon-mv3/compact-rules.json"))
(her / "LICENSE").write_text(les("LICENSE"))
print("autoconsent", versjon, "klar")
