#!/usr/bin/env python3
"""Samme versjonsnummer i appen og utvidelsene (widget, deling) i ett Xcode-prosjekt.

Apple varsler (ITMS-90473) når en utvidelse har en annen CFBundleShortVersionString enn appen. for_push.py kaller
synk(fil) for hver endret project.pbxproj: står det flere ulike MARKETING_VERSION i fila, settes alle til den høyeste,
og funksjonen returnerer ([de gamle som ble endret], ny). Er alle like: None. (Skrevet 20.12.2026 – for_push.py har
importert denne siden 17.12, men fila fantes ikke, så sjekken kjørte aldri.)
"""
import re
import sys
from pathlib import Path

MONSTER = re.compile(r"(MARKETING_VERSION = )([0-9]+(?:\.[0-9]+)*)(;)")


def _nokkel(v):
    return tuple(int(x) for x in v.split("."))


def synk(fil):
    fil = Path(fil)
    tekst = fil.read_text(encoding="utf-8")
    versjoner = sorted({m.group(2) for m in MONSTER.finditer(tekst)}, key=_nokkel)
    if len(versjoner) < 2:
        return None
    ny = versjoner[-1]
    fil.write_text(MONSTER.sub(lambda m: m.group(1) + ny + m.group(3), tekst), encoding="utf-8")
    return versjoner[:-1], ny


if __name__ == "__main__":
    for f in sys.argv[1:]:
        r = synk(f)
        print(f"{f}: {'like' if not r else ', '.join(r[0]) + ' -> ' + r[1]}")
