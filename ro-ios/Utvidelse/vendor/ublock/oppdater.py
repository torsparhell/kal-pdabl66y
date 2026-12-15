#!/usr/bin/env python3
"""Henter filterlistene mot mas fra uBlock Origin (uAssets) og gjør dem om til regler.json.

Bruk:  python3 ro-ios/Utvidelse/vendor/ublock/oppdater.py

Listene er de samme som uBlock Origin Lite bruker mot nyhetsbrev-bokser, varselspørsmål og annet mas.
Lisens GPL-3.0 (EasyList-listene også CC BY-SA 3.0) – derfor er hele Tors verktøy GPL-3.0 (chrome/LICENSE).

Vi tar bare med SKJULEREGLENE (linjer med ##): de sier hvilke elementer på en side som skal skjules.
Ikke med: nettverksregler (stopper nedlastinger), skriptregler (+js) og uBlocks egne spesialvelgere
(:has-text, :upward, :style …). Det krever uBlocks egen motor. moduler/mas.js bruker reglene.
"""
import json, re, urllib.request, pathlib

her = pathlib.Path(__file__).parent
ROT = "https://raw.githubusercontent.com/uBlockOrigin/uAssets/master/"
LISTER = [
    "thirdparties/easylist/easylist-newsletters.txt",    # nyhetsbrev-bokser
    "thirdparties/easylist/easylist-notifications.txt",  # «vil du ha varsler?»
    "thirdparties/easylist/easylist-annoyances.txt",     # annet mas
    "filters/annoyances-others.txt",                     # uBlocks egne tillegg
]
SPESIAL = re.compile(r":(has-text|contains|upward|matches-|xpath|remove|style|watch-attr|min-text-length|others|"
                     r"-abp-|matches-path|remove-attr|remove-class|if|if-not|nth-ancestor|spath)\b|\{|\}")
ENKEL = re.compile(r"^[.#][A-Za-z_][\w-]*$")

klasser, ider, andre = set(), set(), set()
steder, unntak, ikke_paa = {}, {}, {}
antall = 0
for sti in LISTER:
    tekst = urllib.request.urlopen(ROT + sti).read().decode("utf-8", "replace")
    for linje in tekst.splitlines():
        linje = linje.strip()
        if not linje or linje[0] in "![" or "+js(" in linje or "#?#" in linje or "#$#" in linje or "#%#" in linje:
            continue
        m = re.match(r"^([^#\s]*?)(#@?#)(.+)$", linje)
        if not m:
            continue  # nettverksregel
        domener, tegn, velger = m.group(1), m.group(2), m.group(3).strip()
        if SPESIAL.search(velger) or len(velger) > 300:
            continue
        dom = [d for d in domener.split(",") if d]
        if any("*" in d or "/" in d for d in dom):
            continue
        ja = [d for d in dom if not d.startswith("~")]
        nei = [d[1:] for d in dom if d.startswith("~")]
        antall += 1
        if tegn == "#@#":
            for d in ja or ["*"]:
                unntak.setdefault(d, []).append(velger)
        elif ja:
            for d in ja:
                steder.setdefault(d, []).append(velger)
        else:
            if nei:
                ikke_paa[velger] = nei
            if ENKEL.match(velger):
                (klasser if velger[0] == "." else ider).add(velger[1:])
            else:
                andre.add(velger)

assert antall > 5000 and len(klasser) + len(ider) + len(andre) > 2000, f"uventet lite: {antall} regler"
(her / "regler.json").write_text(json.dumps({
    "klasser": sorted(klasser), "ider": sorted(ider), "andre": sorted(andre),
    "steder": steder, "unntak": unntak, "ikkePaa": ikke_paa,
}, ensure_ascii=False, separators=(",", ":")))
lisens = urllib.request.urlopen(ROT + "LICENSE").read().decode()
(her / "LICENSE").write_text(lisens)
(her.parent.parent / "LICENSE").write_text(lisens)
print(f"uBlock-lister klare: {antall} skjuleregler ({len(klasser)} klasser, {len(ider)} id-er, "
      f"{len(andre)} andre generelle, {len(steder)} nettsteder)")
