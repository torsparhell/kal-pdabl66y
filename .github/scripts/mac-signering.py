#!/usr/bin/env python3
"""Byggets eget utviklersertifikat (Gjøreliste iOS, som signeres lokalt), 2.12.2026, merket fra 12.12.2026.

xcodebuild lager et ferskt utviklersertifikat i byggets egen nøkkelring (MacBooken: en midlertidig
bygg-nøkkelring; GitHub: den ferske maskinen). Det trekkes tilbake når bygget er ferdig.
Tor 12.12.2026: bare sertifikater byggene selv har laget trekkes tilbake – aldri Tors egne fra Xcode.
Et sertifikat er byggets eget når det ligger i byggets nøkkelring, eller har byggemerke (sertifikatmerke.py).

  mac-signering.py merk [<nøkkelring>]                 – merker sertifikatene i byggets nøkkelring (tom = søkelisten,
                                                         bare på GitHub-maskinene). Skriver «nokkel» til $GITHUB_OUTPUT
                                                         for actions/cache/save, og på Macen også til den lokale fila.
  mac-signering.py merk-lokalt <nøkkelring>            – bare den lokale fila (kjøres i bakgrunnen mens arkivet bygges,
                                                         så merket finnes selv om Macen sovner midt i bygget)
  mac-signering.py rydd-lokale [<nøkkelring>]          – trekker tilbake merkede sertifikater fra tidligere bygg på Macen
                                                         (i den lokale fila, men ikke i denne nøkkelringen)
  mac-signering.py trekk-tilbake-nokkelring [<fil>]    – trekker tilbake sertifikatene i byggets egen nøkkelring
  mac-signering.py trekk-tilbake <serienummer> ...     – trekker tilbake disse, men bare de som har byggemerke
  mac-signering.py trekk-tilbake-eldre <minutter>      – trekker tilbake merkede sertifikater eldre enn så mange minutter
                                                         (når Xcode sier at Macen har et sertifikat uten nøkkel)

Bare utviklersertifikater røres, aldri distribusjon. Skriptet feiler aldri bygget.
"""
import datetime as dt, os, sys
import sertifikatmerke as sm


def merkede():
    """{serie: [cache-id …]} – merker i mellomlageret og (på Macen) i den lokale fila."""
    m = sm.merker_github()
    for s in sm.merker_lokalt():
        m.setdefault(s, [])
    return m


def trekk(sertifikater, tok, merker, grunn):
    for c in sertifikater:
        a = c["attributes"]
        serie = sm.norm(a.get("serialNumber"))
        sm.asc("DELETE", f"/certificates/{c['id']}", tok)
        print(f"Trakk tilbake ({grunn}): {a.get('name')} ({a.get('serialNumber')})")
        sm.slett_merke_github(merker.get(serie))
        sm.fjern_lokalt([serie])


def trekk_tilbake(serier, bare_merkede=True):
    serier = {sm.norm(s) for s in serier if s.strip()}
    if not serier:
        print("Ingen serienumre å trekke tilbake.")
        return
    merker = merkede()
    if bare_merkede:
        uten = serier - set(merker)
        for s in sorted(uten):
            print(f"::warning::Lar stå sertifikat {s}: det har ikke byggemerke og kan være Tors eget fra Xcode.")
        serier -= uten
    tok = sm.asc_token()
    valgt = [c for c in sm.utviklersertifikater(tok) if sm.norm(c["attributes"].get("serialNumber")) in serier]
    trekk(valgt, tok, merker, "byggets eget")


def trekk_tilbake_eldre(minutter):
    merker = merkede()
    tok = sm.asc_token()
    # Sertifikater varer ett år, så laget-tidspunktet er utløpsdato minus ett år (som i rydd-sertifikater.py).
    grense = dt.datetime.now(dt.timezone.utc) + dt.timedelta(days=365) - dt.timedelta(minutes=minutter)
    valgt = []
    for c in sm.utviklersertifikater(tok):
        a = c["attributes"]
        if sm.norm(a.get("serialNumber")) not in merker:
            continue
        if dt.datetime.fromisoformat(a["expirationDate"].replace("Z", "+00:00")) <= grense:
            valgt.append(c)
    trekk(valgt, tok, merker, f"merket, eldre enn {minutter} min")


def merk(kc):
    serier = sm.serier_i_nokkelring(kc)
    if kc:
        sm.legg_til_lokalt(serier)
    if not serier:
        print("Ingen utviklersertifikater i byggets nøkkelring å merke.")
        return
    tmp = os.environ.get("RUNNER_TEMP", "/tmp")
    with open(os.path.join(tmp, "byggesertifikat.txt"), "w") as f:
        f.write("\n".join(serier) + "\n")
    nokkel = sm.PREFIKS + "-".join(serier)
    with open(os.environ.get("GITHUB_OUTPUT", "/dev/null"), "a") as f:
        f.write(f"nokkel={nokkel}\n")
    print(f"Merket som byggesertifikat: {', '.join(serier)}")


def rydd_lokale(kc):
    gamle = sm.merker_lokalt() - set(sm.serier_i_nokkelring(kc) if kc else [])
    if not gamle:
        print("Ingen gjenglemte byggesertifikater fra tidligere bygg på Macen.")
        return
    tok = sm.asc_token()
    merker = merkede()
    valgt = [c for c in sm.utviklersertifikater(tok) if sm.norm(c["attributes"].get("serialNumber")) in gamle]
    trekk(valgt, tok, merker, "gjenglemt fra et tidligere bygg på Macen")
    sm.fjern_lokalt(gamle)  # også de som alt var borte hos Apple


try:
    kmd, arg = (sys.argv[1] if len(sys.argv) > 1 else ""), sys.argv[2:]
    if kmd == "merk":
        merk(arg[0] if arg else "")
    elif kmd == "merk-lokalt" and arg and arg[0]:
        sm.legg_til_lokalt(sm.serier_i_nokkelring(arg[0]))
    elif kmd == "rydd-lokale":
        rydd_lokale(arg[0] if arg else "")
    elif kmd == "trekk-tilbake-nokkelring":
        # Sertifikatene i byggets egen nøkkelring kan bare bygget ha laget.
        trekk_tilbake(sm.serier_i_nokkelring(arg[0] if arg else ""), bare_merkede=False)
    elif kmd == "trekk-tilbake":
        trekk_tilbake(arg)
    elif kmd == "trekk-tilbake-eldre" and len(arg) == 1:
        trekk_tilbake_eldre(int(arg[0]))
    else:
        print(__doc__)
except Exception as e:
    print(f"::warning::mac-signering: {e}")
sys.exit(0)
