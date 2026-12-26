"""Søketjenesten: et lite API som bare leser. Lytter bare på maskinen selv, eller på en Tailscale-adresse.

GET /helse                 {"ok": true, "utgave": 2, "sist": <tid>, "antall": n i indeksen, "skal": n i kopien}
POST /sok  {"q": …, …}      {"treff": [...], "neste": …, "ms": n, "ufullstendig": false}
POST /les {"nr": …}         hele e-posten og teksten i vedleggene. nr står i treffene. {"messageId": …} virker også
GET /sok?q=…&maks=50       det samme, for eldre utgaver av Brev
Felt til søket: q, maks, kontoer (e-postadresser med komma mellom: bare disse), for (= neste), vedlegg (0: ikke inne i vedleggene), ikke, etter, foer (sekunder), har (1: har vedlegg).

Meldingene fra Beeper har egne adresser og blandes aldri med e-posten:
GET /meldinger/helse       antall, hvor langt tilbake hvert nettverk går, og hvor mye som gjenstår
POST /meldinger/sok        {"q": …} og maks, for (= neste), nettverk (med komma), samtale (id), ikke, etter, foer, har
POST /meldinger/samtale    {"samtale": id} og rundt, for eller etterMelding (id på en melding), maks. Eldste først
Alt krever «Authorization: Bearer <nøkkel>». Søkeord og treff logges aldri.
"""
import hmac
import ipaddress
import json
import sqlite3
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlsplit

from .felles import Feil
from .indeks import Sok
from .meldinger import MeldingsSok

MAKS_KROPP = 8192
UTGAVE = 2      # Brev ser på denne om tjenesten tar imot POST og de nye feltene


def lov_adresse(a):
    """Aldri 0.0.0.0 eller en vanlig nettadresse: tjenesten skal ikke kunne nås fra internett ved et uhell."""
    ip = ipaddress.ip_address(a)
    return ip.is_loopback or ip in ipaddress.ip_network("100.64.0.0/10" if ip.version == 4 else "fd7a:115c:a1e0::/48")


def velg_kontoer(oppsett, adresser):
    """Navnene på kontoene Brev spør om. None = alle, også når Brev spør om en konto kopien ikke har: heller for mange treff enn
    at noe mangler."""
    navn = {k.get("bruker", "").lower(): k["navn"] for k in oppsett.kontoer}
    vil = {a.strip().lower() for a in adresser.split(",") if a.strip()}
    return {navn[a] for a in vil} if vil and vil <= navn.keys() else None


def lag(oppsett, nokkel):
    adresse, port = oppsett.tjeneste.get("adresse", "127.0.0.1"), int(oppsett.tjeneste.get("port", 8765))
    if not lov_adresse(adresse):
        raise Feil("feil", "Søketjenesten kan bare lytte på 127.0.0.1 eller en Tailscale-adresse")
    if not nokkel or len(nokkel) < 32:
        raise Feil("feil", "Søketjenesten mangler nøkkel")
    fasit = ("Bearer " + nokkel).encode()

    class Svar(BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"
        server_version, sys_version = "epostkopi", ""
        timeout = 30

        def do_GET(self):
            self.behandle()

        def do_POST(self):
            """Som GET, men søkeordene står i innholdet og ikke i adressen."""
            self.behandle(kropp=True)

        def behandle(self, kropp=False):
            if kropp:
                self.close_connection = True    # en avvist forespørsel skal ikke etterlate uleste data på forbindelsen
            if not hmac.compare_digest(self.headers.get("Authorization", "").encode("latin-1", "replace"), fasit):
                time.sleep(0.2)
                return self.svar(401, {"feil": "Mangler gyldig nøkkel"})
            u = urlsplit(self.path)
            sok = None
            try:
                if kropp:
                    lengde = int(self.headers.get("Content-Length", 0))
                    if not 0 < lengde <= MAKS_KROPP:
                        raise ValueError
                    q = json.loads(self.rfile.read(lengde))
                    if not isinstance(q, dict):
                        raise ValueError
                    q = {k: str(v) for k, v in q.items() if v is not None}
                    self.close_connection = False
                else:
                    q = {k: v[0] for k, v in parse_qs(u.query).items()}
                if u.path == "/helse" and not kropp:
                    sok = Sok(oppsett.datamappe)
                    antall, = sok.db.execute("select count(*) from post").fetchone()
                    skal, sist = sok.db.execute("select count(*), max(hentet) from kopi.melding").fetchone()
                    return self.svar(200, {"ok": True, "utgave": UTGAVE, "antall": antall, "skal": skal, "sist": sist})
                if u.path == "/sok":
                    sok = Sok(oppsett.datamappe)
                    return self.svar(200, sok.finn(q.get("q", ""), int(q.get("maks", 50)), q.get("for"), velg_kontoer(oppsett, q.get("kontoer", "")),
                                                   vedlegg=q.get("vedlegg") != "0", ikke=q.get("ikke", ""), etter=q.get("etter"),
                                                   foer=q.get("foer"), har=q.get("har") == "1"))
                if u.path == "/les" and kropp:
                    sok = Sok(oppsett.datamappe)
                    svar = sok.les(int(q["nr"]) if q.get("nr") else None, q.get("messageId"))
                    return self.svar(200, svar) if svar else self.svar(404, {"feil": "Finnes ikke"})
                if u.path.startswith("/meldinger/") and u.path[11:] in ("helse", "sok", "samtale"):
                    sok = MeldingsSok(oppsett.datamappe)
                    svar = self.meldinger(sok, u.path[11:], q)
                    return self.svar(200, svar) if svar else self.svar(404, {"feil": "Finnes ikke"})
                return self.svar(404, {"feil": "Finnes ikke"})
            except (ValueError, OverflowError):
                return self.svar(400, {"feil": "Ugyldig forespørsel"})
            except sqlite3.Error as e:
                return self.svar(503, {"feil": "Søket er ikke klart", "type": type(e).__name__})
            finally:
                if sok:
                    sok.lukk()

        def meldinger(self, sok, hva, q):
            if hva == "helse":
                return sok.helse()
            if hva == "samtale":
                return sok.les_samtale(int(q.get("samtale", 0)), q.get("rundt"), q.get("for"), q.get("etterMelding"), int(q.get("maks", 50)))
            return sok.finn(q.get("q", ""), int(q.get("maks", 50)), q.get("for"), q.get("nettverk"), int(q["samtale"]) if q.get("samtale") else None,
                            ikke=q.get("ikke", ""), etter=q.get("etter"), foer=q.get("foer"), har=q.get("har") == "1")

        def svar(self, kode, data):
            b = json.dumps(data, ensure_ascii=False).encode()
            self.send_response(kode)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(b)))
            self.send_header("Cache-Control", "no-store")
            self.end_headers()
            self.wfile.write(b)

        def log_message(self, *_):
            pass

    ThreadingHTTPServer.daemon_threads = True
    return ThreadingHTTPServer((adresse, port), Svar)
