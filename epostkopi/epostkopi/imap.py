"""Vanlig IMAP (sparhell.no), med IMAPClient. Bare lesing, låst på to måter:
mappene åpnes med EXAMINE (serveren nekter endringer), og Laas slipper bare gjennom de få kommandoene som leser."""
import re
import ssl
import time

from imapclient import IMAPClient
from imapclient.exceptions import LoginError

from .felles import Feil

LOV = re.compile(
    rb"[A-Z0-9]+ (?:CAPABILITY|NOOP|LOGOUT|NAMESPACE|EXAMINE .+|LIST .+|UID SEARCH ALL ?"
    rb"|UID FETCH [0-9,:*]+ \((?:RFC822\.SIZE INTERNALDATE|BODY\.PEEK\[\])\))\r\n", re.S)


class Laas:
    """Står mellom programmet og serveren etter innloggingen. Alt som ikke er lesing, stopper her."""

    def __init__(self, imap):
        self._send, self._rest = imap.send, b""
        imap.send = self.send

    def send(self, data):
        self._rest += bytes(data)
        if self._rest.endswith(b"\r\n"):
            linje, self._rest = self._rest, b""
            if not LOV.fullmatch(linje):
                raise RuntimeError("Stoppet en IMAP-kommando som ikke bare leser")
            self._send(linje)


def koble_til(konto, passord):
    tls = konto.get("tls", True)
    if not tls and konto["tjener"] not in ("127.0.0.1", "localhost"):
        raise Feil("feil", "IMAP uten kryptering er bare lov mot prøveserveren på samme maskin")
    try:
        k = IMAPClient(konto["tjener"], port=int(konto.get("port", 993)), ssl=tls,
                       ssl_context=ssl.create_default_context() if tls else None, timeout=120)
    except (OSError, ssl.SSLError) as e:
        raise Feil("nett", f"Fikk ikke kontakt med e-postserveren ({type(e).__name__})")
    try:
        k.login(konto["bruker"], passord)
    except LoginError:
        try:
            k.shutdown()
        except Exception:
            pass
        raise Feil("logg-inn", "E-postserveren godtok ikke brukernavnet eller passordet")
    Laas(k._imap)
    return k


def hent(konto, passord, lager, logg, brems):
    """Henter alt som mangler. Gir (antall på serveren, antall som mangler, nye)."""
    navn = konto["navn"]
    if not passord:
        raise Feil("logg-inn", "Kontoen er ikke logget inn")
    k = koble_til(konto, passord)
    paa_serveren = mangler = nye = 0
    try:
        mapper = [m for flagg, _, m in k.list_folders() if not {b"\\noselect", b"\\nonexistent"} & {f.lower() for f in flagg}]
        for mappe in mapper:
            info = k.select_folder(mappe, readonly=True)
            gyldig = info[b"UIDVALIDITY"]
            uider = k.search("ALL")
            if len(uider) < info[b"EXISTS"]:
                raise Feil("server", "Serveren ga en ufullstendig liste over e-poster")
            nr = {f"{gyldig}:{u}": u for u in uider}
            har = lager.har(navn, mappe)
            vil = [u for n, u in nr.items() if n not in har]
            for i in range(0, len(vil), 500):
                hode = k.fetch(vil[i:i + 500], ["RFC822.SIZE", "INTERNALDATE"])
                bunt, vekt = [], 0
                for u in sorted(hode) + [None]:
                    st = hode[u].get(b"RFC822.SIZE", 0) if u is not None else 0
                    if bunt and (u is None or vekt + st > 10_000_000 or len(bunt) >= 50):
                        lager.sjekk_plass()
                        svar = k.fetch(bunt, ["BODY.PEEK[]"])
                        for b in bunt:
                            raa = svar.get(b, {}).get(b"BODY[]")
                            if raa:
                                d = hode[b].get(b"INTERNALDATE")
                                nye += lager.legg_inn(navn, raa, d.timestamp() if d else None, [(mappe, f"{gyldig}:{b}")])
                        lager.db.commit()
                        brems.brukt(vekt)
                        bunt, vekt = [], 0
                    if u is not None:
                        bunt.append(u)
                        vekt += st
            # Kontroll mot serveren på nytt: det som ble slettet underveis, mangler ikke
            naa = {f"{gyldig}:{u}" for u in k.search("ALL")} & set(nr) if vil else set(nr)
            paa_serveren += len(naa)
            mangler += len(naa - lager.har(navn, mappe))
            lager.oppdater_borte(navn, mappe, set(nr))
        for borte in set(lager.mapper(navn)) - set(mapper):
            lager.oppdater_borte(navn, borte, set())
    except (OSError, ssl.SSLError, IMAPClient.AbortError) as e:
        raise Feil("nett", f"Mistet kontakten med e-postserveren ({type(e).__name__}). Fortsetter der den slapp neste gang")
    except IMAPClient.Error as e:
        raise Feil("server", f"E-postserveren svarte med feil ({type(e).__name__})")
    finally:
        lager.db.commit()
        try:
            k.logout()
        except Exception:
            pass
    return paa_serveren, mangler, nye
