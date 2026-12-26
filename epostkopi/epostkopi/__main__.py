"""python -m epostkopi --oppsett <fil> <kommando>

  lag-oppsett        lager oppsett.json fra malen, eller legger kontoer som er nye i malen, til i den som finnes
  logg-inn <konto>   Google i nettleseren, eller passordet til en IMAP-konto
  google-klient <fil>  bruk en egen skrivebordsklient fra Google Cloud (fila derfra)
  hent               henter alt nytt fra alle kontoene, kontrollerer og melder fra (den daglige jobben)
  status             hva kopien inneholder
  indeks             bygger søkeindeksen (går også av seg selv etter «hent» når "indeks" er true)
  sok <ord>          prøv søket
  tjeneste           start søketjenesten
  tjeneste-nokkel    lag nøkkelen til søketjenesten og vis den (til Brev)
  koble-brev         del tjenesten i Tailscale (bare Tors egne enheter) og vis QR-koden til Brev
  koble-fra          slutt å dele den
  slaa-paa-indeks    søkeindeksen bygges etter hver henting
  koble-vakt         koble til vakta i databasen
  meldinger          henter meldingene fra Beeper (går hvert kvarter; bare lesing)
  meldinger-status   hvor mye av dem som er med, og hvor langt tilbake
  meldinger-sok <ord>
  meldinger-fortsett  etter at den stoppet fordi samtaler ble merket som lest (bare når Claude har funnet ut hvorfor)
  beeper-nokkel <kilde>  lagre nøkkelen til Beeper kryptert (den vises ikke)
  legg-til-mac <adresse>  les iMessage fra Beeper på Mac-en også
"""
import argparse
import getpass
import importlib.resources
import json
import secrets
import sqlite3
import sys
import time
from pathlib import Path

from . import VERSJON, felles, google, imap, indeks, lenke, vakt
from .felles import Feil
from .hemmelig import Nokler
from .lager import Lager


def hent(o, logg):
    felles.lav_prioritet()
    nokler, resultater = Nokler(o.nokkelmappe), []
    with felles.EnOmGangen(o.loggmappe / "henting.las"):
        try:
            _hent(o, logg, nokler, resultater)
        except Exception as e:      # det går uten skjerm: ellers ville ingen fått vite at den stoppet
            logg(str(e) if isinstance(e, Feil) else f"Uventet feil ({type(e).__name__}, {felles.sted(e)})")
            sett = {r["konto"] for r in resultater}
            resultater += [{"konto": k["navn"], "kode": e.kode if isinstance(e, Feil) else "feil"} for k in o.kontoer if k["navn"] not in sett]
        if o.indeks:        # før meldingen til vakta, så den får vite om søket står stille
            sokfeil = int(not _bygg_indeks(o, logg))
            for r in resultater:
                r["sokfeil"] = sokfeil
        if o.vakt and not vakt.meld(o, nokler, resultater):
            logg("Fikk ikke meldt fra til vakta")
    return 0 if all(r["kode"] == "ok" for r in resultater) else 1


def _hent(o, logg, nokler, resultater):
    lager = Lager(o.datamappe, o.minste_ledig_gb, redd=True)
    try:
        if lager.reddet:
            logg("Oversikten over kopien var ødelagt eller borte. Den er laget på nytt av reserven og e-postfilene")
        skadde = lager.kontroller_filer()
        if skadde:
            logg(f"{len(skadde)} filer i kopien var borte eller skadet. Prøver å hente dem på nytt")
        brems = felles.Brems(o.maks_mbit)
        for k in o.kontoer:
            r = {"konto": k["navn"], "kode": "feil", "mangler": None}
            start = time.monotonic()
            if o.indeks and _logget_inn(nokler, k["navn"]) and not lager.antall(k["navn"])[0]:
                _bygg_indeks(o, logg)       # en ny konto kan ta timer: det som alt er hentet, skal kunne søkes i så lenge
            try:
                if k["type"] == "gmail":
                    r["server"], r["mangler"], r["nye"] = google.hent(k, nokler.les(k["navn"]), lager, logg, brems, google.klient(o, nokler), o.samtidige)
                else:
                    r["server"], r["mangler"], r["nye"] = imap.hent(k, nokler.les(k["navn"]), lager, logg, brems)
                r["kode"] = "ok" if r["mangler"] == 0 else "delvis"
            except Feil as e:
                r["kode"] = e.kode
                logg(f"{k['navn']}: {e}")
            except Exception as e:      # én konto skal aldri stoppe den andre
                logg(f"{k['navn']}: uventet feil ({type(e).__name__}, {felles.sted(e)})")
                lager.db.rollback()
            r["kopi"] = lager.antall(k["navn"])[0]
            try:
                lager.skriv_oversikt(k["navn"])
            except OSError as e:
                logg(f"{k['navn']}: fikk ikke skrevet oversikt.csv ({type(e).__name__})")
            logg(f"{k['navn']}: {r['kode']}. Hos leverandøren {r.get('server', '?')}, mangler {r['mangler'] if r['mangler'] is not None else '?'}, "
                 f"nye {r.get('nye', '?')}, i kopien {r['kopi']} ({time.monotonic() - start:.0f} s)")
            resultater.append(r)
        igjen = lager.fortsatt_skadet(skadde)
        for r in resultater:
            r["skadet"] = igjen
        try:
            lager.ta_reserve()
        except Feil as e:       # ellers får bare loggen vite at reserven er gammel den dagen den trengs
            logg(str(e))
            for r in resultater:
                if r["kode"] == "ok":
                    r["kode"] = e.kode
    finally:
        lager.lukk()


def _logget_inn(nokler, navn):
    try:
        return bool(nokler.les(navn))
    except Feil:
        return False


def _bygg_indeks(o, logg):
    """False når det ikke gikk. Kopien er hel uansett, og det prøves igjen ved neste kjøring."""
    try:
        indeks.bygg(o.datamappe, logg)
        return True
    except Exception as e:
        logg(f"Søk: indeksen ble ikke bygget nå ({type(e).__name__}, {felles.sted(e)})")
        return False


def logg_inn(o, navn, port):
    k = o.konto(navn)
    nokler = Nokler(o.nokkelmappe)
    if k["type"] == "gmail":
        def apne(adresse):
            import webbrowser
            print("\nNettleseren åpner seg. Logg inn med", k["bruker"], "og gi lesetilgang.")
            if port or not webbrowser.open(adresse):
                print("\nÅpne denne adressen i nettleseren:\n\n" + adresse + "\n")
        kl = google.klient(o, nokler)
        if kl.get("hemmelighet"):
            n = google.logg_inn(k["bruker"], apne, kl, port)
        elif felles.WINDOWS:
            print("Spør nettleseren om å åpne Python eller E-postkopi etterpå, svar ja (Open).")
            with lenke.Mottak(kl["id"], o.nokkelmappe / "venter", o.fil) as m:
                n = google.logg_inn(k["bruker"], apne, kl, mottak=m)
        else:
            raise Feil("logg-inn", "På Linux trenger Google-innloggingen en egen skrivebordsklient. Se README.md, «Egen Google-klient»")
        nokler.lagre(navn, n)
    else:
        for _ in range(3):
            passord = getpass.getpass(f"Passordet til {k['bruker']} (vises ikke mens du skriver): ")
            if not passord:
                continue
            try:
                imap.koble_til(k, passord).logout()
            except Feil as e:
                print(str(e) + ".")
                if e.kode != "logg-inn":
                    raise
                continue
            nokler.lagre(navn, passord)
            break
        else:
            raise Feil("logg-inn", "Tre forsøk uten riktig passord. Kjør på nytt når du har det")
    print(f"{k['bruker']} er logget inn.")


def _vis_meldinger(o, kommando, q):
    from .meldinger import MeldingsSok
    try:
        s = MeldingsSok(o.datamappe)
    except sqlite3.Error:
        raise Feil("feil", "Ingen meldinger er hentet ennå")
    try:
        if kommando == "meldinger-sok":
            r = s.finn(q, 20)
            for t in r["treff"]:
                print(f"{time.strftime('%d.%m.%Y', time.localtime(t['dato']))}  {t['fra']}  |  {t['samtale']['navn']} ({t['samtale']['nettverk']})\n    {t['utdrag']}")
            print(f"{len(r['treff'])} treff på {r['ms']} ms")
            return
        h = s.helse()
        print(f"{h['meldinger']} meldinger i {h['samtaler']} samtaler. {h['bunn']} er lest så langt Beeper går, {h['stoppet']} stoppet før det, "
              f"{h['venter']} gjenstår, {h['forsvinner']} er satt til å forsvinne og er ikke med.")
        for n in h["nettverk"]:
            print(f"  {n['nettverk']}: {n['meldinger']} meldinger i {n['samtaler']} samtaler, eldste "
                  + (time.strftime("%d.%m.%Y", time.localtime(n["eldste"])) if n["eldste"] else "–"))
    finally:
        s.lukk()


def _beeper_nokkel(o, navn):
    if navn not in [k["navn"] for k in o.meldinger.get("kilder") or []]:
        raise Feil("feil", f"Fant ingen Beeper som heter {navn} i oppsett.json")
    nokkel = getpass.getpass("Nøkkelen fra Beeper (vises ikke): ").strip()
    if not nokkel:
        raise Feil("feil", "Ingen nøkkel. Ingenting er endret")
    Nokler(o.nokkelmappe).lagre("beeper-" + navn, nokkel)
    for k in o.meldinger["kilder"]:
        if k["navn"] == navn and k.pop("nokkel", None):
            o.lagre()
    print("Lagret.")


def _legg_til_mac(o, adresse):
    """iMessage finnes bare på Mac. Beeper der deles i Tailscale (bare Tors enheter), og leses herfra. Se README.md."""
    from .beeper import Beeper
    nokkel = getpass.getpass("Nøkkelen fra Beeper på Mac-en (vises ikke): ").strip()
    b = Beeper(adresse, nokkel)
    b.krev_versjon()
    b.hent("/v1/chats")     # stopper her hvis nøkkelen ikke virker
    Nokler(o.nokkelmappe).lagre("beeper-mac", nokkel)
    m = o.data.setdefault("meldinger", {})
    m["kilder"] = [k for k in m.get("kilder") or [] if k["navn"] != "mac"] + [{"navn": "mac", "adresse": adresse, "bareNettverk": ["imessage"], "valgfri": True}]
    o.lagre()
    print("Mac-en er lagt til. iMessage kommer inn ved neste runde (innen et kvarter).")


def main(argv=None):
    a = argparse.ArgumentParser(prog="epostkopi", description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    a.add_argument("--oppsett", default="oppsett.json")
    a.add_argument("--port", type=int, default=0, help="fast port for Google-innlogging over SSH")
    a.add_argument("--versjon", action="version", version=VERSJON)
    a.add_argument("kommando")
    a.add_argument("resten", nargs="*")
    v = a.parse_args(argv)
    for s in (sys.stdout, sys.stderr):
        if s is not None:
            s.reconfigure(encoding="utf-8", errors="replace")
    try:
        if v.kommando == "lag-oppsett":
            fil, mal = Path(v.oppsett), importlib.resources.files(__package__).joinpath("mal.json").read_text("utf-8")
            if not fil.exists():
                fil.write_text(mal, "utf-8")
        o = felles.Oppsett(v.oppsett)
        if v.kommando == "lag-oppsett":
            if felles.ta_med_nye_kontoer(o.data, json.loads(mal)):
                o.lagre()
                o = felles.Oppsett(v.oppsett)
            for m in (o.datamappe, o.nokkelmappe, o.loggmappe):
                m.mkdir(parents=True, exist_ok=True)
            print("\n".join(k["navn"] for k in o.kontoer))
            return 0
        if v.kommando == "hent":
            return hent(o, felles.Logg(o.loggmappe))
        if v.kommando == "logg-inn":
            logg_inn(o, *(v.resten or [""])[:1], v.port)
        elif v.kommando == "google-svar":
            lenke.gi_videre(*v.resten[:1], o.nokkelmappe / "venter")
        elif v.kommando == "google-klient":
            d = json.loads(Path(v.resten[0]).read_text("utf-8"))["installed"]
            Nokler(o.nokkelmappe).lagre("google-klient", json.dumps({"id": d["client_id"], "hemmelighet": d["client_secret"]}))
            print("Klienten er lagret. Slett den nedlastede fila, og logg inn på nytt.")
        elif v.kommando == "er-logget-inn":
            return 0 if Nokler(o.nokkelmappe).les(*v.resten[:1]) else 1
        elif v.kommando == "slaa-paa-indeks":
            o.data["indeks"] = True
            o.lagre()
        elif v.kommando == "koble-vakt":
            vakt.registrer(o, Nokler(o.nokkelmappe))
            print("Vakta er koblet til.")
        elif v.kommando == "status":
            if not (o.datamappe / "kopi.sqlite").exists():      # Lager() ville laget en tom oversikt, og den skal reserven få lage
                raise Feil("feil", "Ingen oversikt over kopien. Den lages ved neste henting")
            lager = Lager(o.datamappe)
            for k in o.kontoer:
                n, st = lager.antall(k["navn"])
                print(f"{k['navn']}: {n} e-poster, {st / 1e9:.1f} GB")
            lager.lukk()
        elif v.kommando == "indeks":
            indeks.bygg(o.datamappe, felles.Logg(o.loggmappe))
        elif v.kommando == "sok":
            r = indeks.Sok(o.datamappe).finn(" ".join(v.resten), 20)
            for t in r["treff"]:
                print(f"{time.strftime('%d.%m.%Y', time.localtime(t['dato']))}  {t['fra']}  |  {t['emne']}\n    {t['utdrag']}")
            print(f"{len(r['treff'])} treff på {r['ms']} ms")
        elif v.kommando == "meldinger":
            from . import beeper
            return beeper.hent(o, felles.Logg(o.loggmappe))
        elif v.kommando in ("meldinger-status", "meldinger-sok"):
            _vis_meldinger(o, v.kommando, " ".join(v.resten))
        elif v.kommando == "meldinger-fortsett":
            from .meldinger import Meldinger
            lager = Meldinger(o.datamappe)
            lager.sett_info("ulest-feil", 0)
            lager.lukk()
        elif v.kommando == "beeper-nokkel":
            _beeper_nokkel(o, v.resten[0])
        elif v.kommando == "legg-til-mac":
            _legg_til_mac(o, v.resten[0])
        elif v.kommando == "tjeneste-nokkel":
            nokler = Nokler(o.nokkelmappe)
            if not nokler.les("tjeneste"):
                nokler.lagre("tjeneste", secrets.token_urlsafe(32))
            print(nokler.les("tjeneste"))
        elif v.kommando in ("koble-brev", "koble-fra"):
            from . import tailnett
            try:
                if v.kommando == "koble-brev":
                    tailnett.koble(o, Nokler(o.nokkelmappe).les("tjeneste"))
                else:
                    tailnett.slutt_aa_dele(int(o.tjeneste.get("port", 8765)))
            except Feil as e:
                print(f"\n{e}.")       # det neste trinnet til Tor: vanlig tekst, ikke rød feil i PowerShell
                return 3
        elif v.kommando == "tjeneste":
            from . import tjeneste
            tjeneste.lag(o, Nokler(o.nokkelmappe).les("tjeneste")).serve_forever()
        else:
            a.error("ukjent kommando: " + v.kommando)
    except Feil as e:
        print(str(e), file=sys.stderr)
        return 2
    except KeyboardInterrupt:
        return 130
    return 0


if __name__ == "__main__":
    sys.exit(main())
