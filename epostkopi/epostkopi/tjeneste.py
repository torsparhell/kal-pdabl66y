"""Søketjenesten: et lite API som bare leser. Lytter bare på maskinen selv, eller på en Tailscale-adresse.

GET /helse                                  {"ok": true, "sist": <tid>, "antall": n i indeksen, "skal": n i kopien}
GET /sok?q=…&maks=50[&konto=…][&for=<neste>]  {"treff": [...], "neste": …, "ms": n}
Begge krever «Authorization: Bearer <nøkkel>». Søkeord og treff logges aldri.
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


def lov_adresse(a):
    """Aldri 0.0.0.0 eller en vanlig nettadresse: tjenesten skal ikke kunne nås fra internett ved et uhell."""
    ip = ipaddress.ip_address(a)
    return ip.is_loopback or ip in ipaddress.ip_network("100.64.0.0/10" if ip.version == 4 else "fd7a:115c:a1e0::/48")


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
            if not hmac.compare_digest(self.headers.get("Authorization", "").encode("latin-1", "replace"), fasit):
                time.sleep(0.2)
                return self.svar(401, {"feil": "Mangler gyldig nøkkel"})
            u = urlsplit(self.path)
            q = {k: v[0] for k, v in parse_qs(u.query).items()}
            sok = None
            try:
                if u.path == "/helse":
                    sok = Sok(oppsett.datamappe)
                    antall, = sok.db.execute("select count(*) from post").fetchone()
                    skal, sist = sok.db.execute("select count(*), max(hentet) from kopi.melding").fetchone()
                    return self.svar(200, {"ok": True, "antall": antall, "skal": skal, "sist": sist})
                if u.path == "/sok":
                    sok = Sok(oppsett.datamappe)
                    return self.svar(200, sok.finn(q.get("q", ""), int(q.get("maks", 50)), q.get("for"), q.get("konto")))
                return self.svar(404, {"feil": "Finnes ikke"})
            except ValueError:
                return self.svar(400, {"feil": "Ugyldig forespørsel"})
            except sqlite3.Error as e:
                return self.svar(503, {"feil": "Søket er ikke klart", "type": type(e).__name__})
            finally:
                if sok:
                    sok.lukk()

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
