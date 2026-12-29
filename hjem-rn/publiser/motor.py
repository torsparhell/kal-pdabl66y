#!/usr/bin/env python3
"""Motoren: det i React Native-delen av Hjemme som ikke kan endres over nett (Tor 28.12.2026). Skriver 12 tegn.
Regnes av pakkene med innebygd kode og versjonene deres, app.json og skript/. En ren JavaScript-pakke gir samme motor,
så den kan sendes over nett. Brukes av skript/bygg.sh (appen) og pakk.sh (koden over nett): de skal alltid gi det samme."""
import glob, hashlib, json, os, re

HER = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
# Navn som kan ha innebygd kode. Er en JavaScript-pakke med her, blir svaret bare strengere enn det må.
INNEBYGD = re.compile(r"^(expo($|-)|react$|react-native($|-)|@react-native|@shopify/|lottie|hermes)")


def pakker():
    lås = json.load(open(os.path.join(HER, "package-lock.json"), encoding="utf-8"))["packages"]
    ut = {}
    for sti, p in lås.items():
        navn = sti.rsplit("node_modules/", 1)[-1]
        if sti and not p.get("dev") and INNEBYGD.match(navn):
            ut[sti] = p.get("version", "")
    return ut


def motor():
    h = hashlib.sha256(json.dumps(pakker(), sort_keys=True).encode())
    for f in ["app.json", *sorted(os.path.relpath(x, HER).replace(os.sep, "/") for m in ("skript/*.sh", "skript/*.py") for x in glob.glob(os.path.join(HER, m)))]:
        h.update(f.encode()); h.update(open(os.path.join(HER, f), "rb").read())
    return h.hexdigest()[:12]


if __name__ == "__main__":
    print(motor())
