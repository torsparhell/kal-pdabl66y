#!/usr/bin/env python3
"""Lager Android-ikonet av tegningen Elisabeth valgte i chatten (23.12.2026).

  trening/agent/trening.sh ikon '{"app":"e1"}' | python3 trening/ny-app/ikon.py e1        lager filene
  python3 trening/ny-app/ikon.py e1 --sjekk <fil>                                         ser at appen har nettopp det ikonet (exit 1 ellers)

Filene lages alltid likt av den samme tegningen: fargeikonet, den ensfargede silhuetten, bakgrunnsfargen og ikonet i varslene. Rett dem aldri
for hånd. Svarer databasen «null» (ingen tegning, eller appen er alt hos henne), gjøres ingenting."""
import json, pathlib, re, sys

ROT = pathlib.Path(__file__).resolve().parents[2]
RES = "app/src/main/res"
XML = '<?xml version="1.0" encoding="utf-8"?>\n'
OM = "<!-- Laget av trening/ny-app/ikon.py av tegningen hun valgte. Endres ikke for hånd. -->\n"
NS = 'xmlns:android="http://schemas.android.com/apk/res/android"'
FARGE, STI, MONO = r"#[0-9A-F]{6}", r"[MLCZ0-9 .,-]+", r"[MLZ0-9.,-]+"


def filer(ikon):
    """Filene (sti → innhold). Alt sjekkes en gang til her, så bare tall og farger kan havne i koden."""
    ok = isinstance(ikon, dict) and re.fullmatch(FARGE, str(ikon.get("bakgrunn"))) and re.fullmatch(MONO, str(ikon.get("mono"))) \
        and isinstance(ikon.get("lag"), list) and 1 <= len(ikon["lag"]) <= 24 \
        and all(re.fullmatch(FARGE, str(x.get("farge"))) and re.fullmatch(STI, str(x.get("d"))) for x in ikon["lag"])
    if not ok:
        raise ValueError("tegningen er ugyldig")
    sti = lambda d, f, ekstra="": f'    <path android:fillColor="{f}"{ekstra} android:pathData="{d}" />\n'
    vektor = lambda mal, inni: f"{XML}{OM}<vector {NS}\n    {mal}>\n{inni}</vector>\n"
    m108 = 'android:width="108dp" android:height="108dp" android:viewportWidth="108" android:viewportHeight="108"'
    hvit = sti(ikon["mono"], "#FFFFFFFF", ' android:fillType="evenOdd"')
    return {
        f"{RES}/drawable/ikon_forgrunn.xml": vektor(m108, "".join(sti(x["d"], x["farge"]) for x in ikon["lag"])),
        f"{RES}/drawable/ikon_monokrom.xml": vektor(m108, hvit),
        # Varselikonet: den samme silhuetten, bare tettere beskåret (motivet ligger innenfor 21 til 87)
        f"{RES}/drawable/ic_varsel.xml": vektor('android:width="24dp" android:height="24dp" android:viewportWidth="66" android:viewportHeight="66"',
                                                f'    <group android:translateX="-21" android:translateY="-21">\n    {hvit}    </group>\n'),
        f"{RES}/values/ikon.xml": f'{XML}{OM}<resources>\n    <color name="ikon_bakgrunn">{ikon["bakgrunn"]}</color>\n</resources>\n',
        f"{RES}/mipmap-anydpi-v26/ikon.xml": f"{XML}<adaptive-icon {NS}>\n" + "".join(f'    <{a} android:drawable="@{b}" />\n' for a, b in (
            ("background", "color/ikon_bakgrunn"), ("foreground", "drawable/ikon_forgrunn"), ("monochrome", "drawable/ikon_monokrom"))) + "</adaptive-icon>\n",
    }


def lag(app, ikon, rot=ROT):
    for f, t in filer(ikon).items():
        p = rot / f"{app}-android" / f
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(t, encoding="utf-8")


def avvik(app, ikon, rot=ROT):
    """Det som gjør at appen ikke har ikonet hun valgte. Tom liste = alt stemmer."""
    mappe, ut, riktig = rot / f"{app}-android", [], filer(ikon)
    for f, t in riktig.items():
        if not (mappe / f).is_file() or (mappe / f).read_text(encoding="utf-8") != t:
            ut.append(f"{f} er ikke laget av tegningen hun valgte")
    # En fil med samme navn i en annen ressursmappe (natt, annen oppløsning), eller i en annen byggvariant, ville vunnet på telefonen
    for p in mappe.glob("app/src/*/res/*/*"):
        f = p.relative_to(mappe).as_posix()
        if "/test/" in f or f in riktig:
            continue
        if p.stem in ("ikon", "ikon_forgrunn", "ikon_monokrom", "ic_varsel") or (p.suffix == ".xml" and "/values" in f and 'name="ikon_bakgrunn"' in p.read_text(encoding="utf-8")):
            ut.append(f"{f} overstyrer ikonet")
    m = mappe / "app/src/main/AndroidManifest.xml"
    t = m.read_text(encoding="utf-8") if m.is_file() else ""
    if set(re.findall(r'android:(?:icon|roundIcon)="([^"]*)"', t)) != {"@mipmap/ikon"}:
        ut.append("AndroidManifest.xml bruker ikke @mipmap/ikon")
    return ut


def les(tekst):
    j = json.loads(tekst)
    if not isinstance(j, dict) or "ikon" not in j:
        raise ValueError("fikk ikke svar om ikonet")
    return j["ikon"]


if __name__ == "__main__":
    a = sys.argv[1:]
    if not a or not re.fullmatch(r"e[1-9][0-9]{0,2}", a[0]) or a[1:2] not in ([], ["--sjekk"]):
        sys.exit(__doc__)
    ikon = les(pathlib.Path(a[2]).read_text(encoding="utf-8") if a[1:] else sys.stdin.read())
    if ikon is None:
        print("Hun har ikke valgt en tegning for denne utgaven.")
    elif a[1:]:
        feil = avvik(a[0], ikon)
        print("\n".join(feil) or "Appen har ikonet hun valgte.")
        sys.exit(1 if feil else 0)
    else:
        lag(a[0], ikon)
        print(f"Ikonet er lagt inn. Bakgrunn {ikon['bakgrunn']}, farger {', '.join(dict.fromkeys(x['farge'] for x in ikon['lag']))}, tema som kler det: {ikon.get('tema') or 'ikke foreslått'}")
