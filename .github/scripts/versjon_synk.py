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


# Hvert bygg får nytt versjonsnummer (Tor 27.12.2026): send.py øker tallet for alle appene pushen bygger.
FELT = [  # (filer i appmappa, mønster der gruppe 2 er versjonen)
    ("*.xcodeproj/project.pbxproj", MONSTER),
    ("app/build.gradle.kts", re.compile(r'(versionName = ")([0-9]+(?:\.[0-9]+)*)(")')),
    ("*/*.csproj", re.compile(r"(<Version>)([0-9]+(?:\.[0-9]+)*)(</Version>)")),
    ("manifest.json", re.compile(r'("version": ")([0-9]+(?:\.[0-9]+)*)(")')),
]


def neste(v, stor=False):
    """Liten økning: siste tall. Stor: midterste, og siste til null."""
    t = list(_nokkel(v))
    if stor and len(t) == 3:
        t[1] += 1
        t[2] = 0
    else:
        t[-1] += 1
    return ".".join(map(str, t))


def ok(rot, apper, gammel_tekst, stor=False):
    """Øker versjonen i appene som ikke alt har fått nytt tall. gammel_tekst(sti) gir fila slik den er på main.
    Returnerer (endrede filer, «app gammel -> ny»-linjer)."""
    filer, linjer = [], []
    for app in apper:
        for glob, m in FELT:
            for f in sorted((Path(rot) / app).glob(glob)):
                tekst = f.read_text(encoding="utf-8")
                nå = [x.group(2) for x in m.finditer(tekst)]
                if not nå:
                    continue
                høyest = max(nå, key=_nokkel)
                før = [x.group(2) for x in m.finditer(gammel_tekst(f.relative_to(rot).as_posix()))]
                if not før or _nokkel(høyest) > _nokkel(max(før, key=_nokkel)):
                    continue   # ny app, eller alt økt for hånd
                ny = neste(høyest, stor)
                f.write_text(m.sub(lambda x: x.group(1) + ny + x.group(3), tekst), encoding="utf-8")
                filer.append(f.relative_to(rot).as_posix())
                linjer.append(f"{app} {høyest} -> {ny}")
    return filer, linjer


if __name__ == "__main__":
    for f in sys.argv[1:]:
        r = synk(f)
        print(f"{f}: {'like' if not r else ', '.join(r[0]) + ' -> ' + r[1]}")
