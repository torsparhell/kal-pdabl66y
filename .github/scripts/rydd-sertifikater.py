#!/usr/bin/env python3
"""Rydder utviklersertifikater som byggene selv har laget og latt bli igjen. Kjøres før hvert Apple-bygg.

Tor 12.12.2026 («sertifikat: ja»): bare sertifikater med byggemerke (se sertifikatmerke.py) trekkes
tilbake – aldri Tors egne fra Xcode, og aldri et sertifikat uten merke. Distribusjon røres aldri.
Byggene trekker normalt tilbake sitt eget sertifikat når de er ferdige; dette skriptet tar de som ble
igjen (bygg som ble drept). Sertifikater fra den siste FERSKE_TIMER timen får stå, siden et bygg
kan bruke dem akkurat nå. (Den gamle terskelen «3 eller flere» trengs ikke lenger: merket avgjør.)

Miljø: KEY_PATH, ASC_KEY_ID, ASC_ISSUER_ID, og GH_TOKEN (github.token, actions: write) for merkene.
Skriptet feiler aldri bygget: går noe galt, skrives en advarsel og bygget fortsetter.
"""
import datetime as dt, sys
import sertifikatmerke as sm

FERSKE_TIMER = 1  # Tor 1.12.2026: 1 time (var 2)


def main():
    merker = sm.merker_github()
    tok = sm.asc_token()
    dev = sm.utviklersertifikater(tok)
    print(f"Utviklersertifikater: {len(dev)}, med byggemerke i mellomlageret: {len(merker)}")
    # Sertifikater varer ett år, så laget-tidspunktet er utløpsdato minus ett år.
    grense = dt.datetime.now(dt.timezone.utc) + dt.timedelta(days=365) - dt.timedelta(hours=FERSKE_TIMER)
    finnes = set()
    for c in dev:
        a = c["attributes"]
        serie = sm.norm(a.get("serialNumber"))
        finnes.add(serie)
        navn = f"{a.get('name')} / {a.get('displayName')} ({a.get('serialNumber')})"
        if serie not in merker:
            print(f"Lar stå (uten byggemerke – kan være Tors eget): {navn}")
            continue
        utl = dt.datetime.fromisoformat(a["expirationDate"].replace("Z", "+00:00"))
        if utl > grense:
            print(f"Lar stå (nytt, kan være i bruk): {navn}")
            continue
        sm.asc("DELETE", f"/certificates/{c['id']}", tok)
        print(f"Trakk tilbake byggesertifikat: {navn}")
        sm.slett_merke_github(merker[serie])
    # Merker for sertifikater som alt er borte, trengs ikke lenger.
    for serie, ider in merker.items():
        if serie not in finnes:
            sm.slett_merke_github(ider)


try:
    main()
except Exception as e:
    print(f"::warning::Fikk ikke ryddet sertifikater: {e}")
sys.exit(0)
