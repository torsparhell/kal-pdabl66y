#!/usr/bin/env python3
"""Skallet får navnet hun valgte, med en gang hun bestiller (Tor 31.12.2026).   NAVN="…" python3 trening/ny-app/sett_navn.py e5

Skriver app_navn i verdier.xml, det ene stedet navnet står. play_navn.py setter det samme i Google Play etterpå. Startes av .github/workflows/skall-navn.yml.
Skriver «endret» og «tom» til GITHUB_OUTPUT: er appen fortsatt det tomme skallet, sendes det på nytt, så navnet også står riktig på telefonen."""
import os, pathlib, re, sys
from xml.sax.saxutils import escape
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from play_navn import ROT, appnavn  # noqa: E402


def sett(app, navn, rot=ROT):
    navn = navn.strip()
    if not re.fullmatch(r"e[1-9][0-9]{0,2}", app) or not 1 <= len(navn) <= 30 or re.search(r"[\x00-\x1f\x7f]", navn):
        raise ValueError("ugyldig nøkkel eller navn")
    f = rot / f"{app}-android/app/src/main/res/values/verdier.xml"; t = f.read_text(encoding="utf-8")
    ny, n = re.subn(r'(<string name="app_navn">)[^<]*(</string>)', lambda m: m[1] + escape(re.sub(r"(['\"@?\\])", r"\\\1", navn)) + m[2], t)
    if n != 1:
        raise ValueError("fant ikke app_navn nøyaktig én gang")
    f.write_text(ny, encoding="utf-8")
    if appnavn(app, rot) != navn:
        f.write_text(t, encoding="utf-8"); raise ValueError("navnet lot seg ikke skrive")
    return ny != t


def tom(app, rot=ROT):
    return bool(re.search(r"\btomApp\s*=\s*true", (rot / f"{app}-android/app/src/main/java/no/sparhell/{app}/MainActivity.kt").read_text(encoding="utf-8")))


if __name__ == "__main__":
    endret = sett(sys.argv[1], os.environ["NAVN"])
    with open(os.environ.get("GITHUB_OUTPUT", os.devnull), "a", encoding="utf-8") as ut:
        ut.write(f"endret={'ja' if endret else 'nei'}\ntom={'ja' if tom(sys.argv[1]) else 'nei'}\n")
    print("Navnet er skrevet i appen." if endret else "Navnet sto der fra før.")
