#!/usr/bin/env python3
"""Legger en ny iPhone-app fra Lokal KI (Muse) over i den tomme appen som ligger klar (Tor 30.12.2026).

  python3 lokal-ki/ny-app.py <kode.json> --navn "Kopper" [--farge 0F6E56] [--nummer 2]

kode.json er feltet «kode» fra public.lokal_ki_forslag: {"Abo/Forside.swift": "...", "AboTester/...": "..."}.
Bare filene i Abo/ blir med. Mac-utgaven røres ikke. Etterpå: les gjennom, tegn et ordentlig ikon, fyll ut DESIGN.md og send med send.py.
"""
import argparse, colorsys, json, pathlib, re, subprocess, sys
ROT = pathlib.Path(__file__).resolve().parents[1]
p = argparse.ArgumentParser(); p.add_argument("kode"); p.add_argument("--navn", required=True); p.add_argument("--farge", default="0F6E56"); p.add_argument("--nummer", type=int)
a = p.parse_args()
if not re.fullmatch(r"[\wæøåÆØÅ -]{2,30}", a.navn) or not re.fullmatch(r"[0-9A-Fa-f]{6}", a.farge): sys.exit("Ugyldig navn eller farge.")
n = a.nummer
if n is None:
    ledig = re.findall(r"^ny(\d+) .*ledig", subprocess.run([sys.executable, str(ROT / ".github/scripts/reserve.py"), "status"], capture_output=True, text=True).stdout, re.M)
    if not ledig: sys.exit("Ingen tom app ligger klar. Kjør: python3 .github/scripts/reserve.py lag")
    n = int(ledig[0])
app, kode = ROT / f"ny{n}-ios", json.loads(pathlib.Path(a.kode).read_text(encoding="utf-8"))
if "Abo/Forside.swift" not in kode: sys.exit("Koden mangler Abo/Forside.swift.")
mal = app / f"Ny{n}"
for navn, tekst in kode.items():
    if not re.fullmatch(r"(Abo|AboTester|AboUITester)/[\w-]{1,60}\.swift", navn): sys.exit(f"Ulovlig filnavn: {navn}")
    if navn.startswith("Abo/") and navn != "Abo/AboApp.swift": (mal / navn[4:]).write_text(tekst, encoding="utf-8"); print("La inn", (mal / navn[4:]).relative_to(ROT))
start = mal / f"Ny{n}App.swift"; t = start.read_text(encoding="utf-8")
if "Start()" not in t: sys.exit(f"{start.name} er alt endret. Er appen tatt i bruk?")
start.write_text(t.replace("Start()", "Forside()"), encoding="utf-8")
x = app / "App.xcconfig"; x.write_text(re.sub(r"^APP_NAVN = .*$", f"APP_NAVN = {a.navn}", x.read_text(encoding="utf-8"), flags=re.M), encoding="utf-8")
r, g, b = (int(a.farge[i:i + 2], 16) / 255 for i in (0, 2, 4)); h, l, s = colorsys.rgb_to_hls(r, g, b); m = colorsys.hls_to_rgb(h, min(.68, l + .18), s)
komp = lambda c: {"color-space": "srgb", "components": {"alpha": "1.000", **{k: f"{v:.3f}" for k, v in zip(("red", "green", "blue"), c)}}}
(mal / "Assets.xcassets/AccentColor.colorset/Contents.json").write_text(json.dumps({"colors": [{"color": komp((r, g, b)), "idiom": "universal"}, {"appearances": [{"appearance": "luminosity", "value": "dark"}], "color": komp(m), "idiom": "universal"}], "info": {"author": "xcode", "version": 1}}, indent=2) + "\n", encoding="utf-8")
print(f"\nny{n}-ios er nå «{a.navn}». Gjenstår: ikon, ny{n}-ios/DESIGN.md, README.md, send.py, og reserve.py lag.")
