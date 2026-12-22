"""Oppdiktede e-postservere til testene: en liten IMAP-server og en liten Gmail. Begge skriver ned alt de blir bedt om,
så testene kan vise at programmet bare leser. Kjøres også alene:  python -m tester.proveserver <imap-port> <gmail-port>"""
import base64
import http.server
import json
import re
import socketserver
import sys
import threading
import time
from email.message import EmailMessage
from urllib.parse import parse_qs, urlsplit


def epost(nr, emne=None, tekst="Hei, dette er en prøve.", mid=None, vedlegg=(), fra="Kari Prøve <kari@example.com>", dag=None):
    m = EmailMessage()
    m["From"], m["To"], m["Subject"] = fra, "ola@example.com", emne or f"Prøve nr. {nr} æøå"
    m["Date"] = time.strftime("%a, %d %b %Y %H:%M:%S +0000", time.gmtime(1_700_000_000 + (dag if dag is not None else nr) * 86400))
    m["Message-ID"] = mid or f"<prove-{nr}@example.com>"
    m.set_content(tekst)
    for navn, type_, data in vedlegg:
        m.add_attachment(data, maintype=type_.split("/")[0], subtype=type_.split("/")[1], filename=navn)
    return m.as_bytes().replace(b"\r\n", b"\n").replace(b"\n", b"\r\n")


class Imap(socketserver.ThreadingTCPServer):
    allow_reuse_address = daemon_threads = True

    def __init__(self, mapper, port=0, passord="hemmelig"):
        self.mapper, self.passord, self.logg, self.gyldig, self.kutt_etter = mapper, passord, [], 7, None
        super().__init__(("127.0.0.1", port), ImapSvar)


class ImapSvar(socketserver.StreamRequestHandler):
    def ut(self, b):
        self.wfile.write(b + b"\r\n")

    def handle(self):
        s, mappe = self.server, None
        self.ut(b"* OK [CAPABILITY IMAP4rev1] prove")
        while linje := self.rfile.readline():
            tag, _, k = linje.rstrip(b"\r\n").partition(b" ")
            s.logg.append(re.sub(rb"^(LOGIN \S+).*", rb"\1 ***", k).decode())
            o = k.upper()
            if o == b"CAPABILITY":
                self.ut(b"* CAPABILITY IMAP4rev1")
            elif o.startswith(b"LOGIN"):
                if s.passord.encode() not in k:
                    self.ut(tag + b" NO [AUTHENTICATIONFAILED] feil")
                    continue
            elif o.startswith(b"LIST"):
                self.ut(b'* LIST (\\Noselect) "." "Rot"')
                for m in s.mapper:
                    self.ut(b'* LIST (\\HasNoChildren) "." "%s"' % m.encode())
            elif o.startswith(b"EXAMINE"):
                mappe = s.mapper[k.split(b" ", 1)[1].strip(b'"').decode()]
                self.ut(b"* %d EXISTS" % len(mappe))
                self.ut(b"* OK [UIDVALIDITY %d] ok" % s.gyldig)
                self.ut(tag + b" OK [READ-ONLY] ok")
                continue
            elif o.startswith(b"UID SEARCH ALL"):
                self.ut(b"* SEARCH " + b" ".join(b"%d" % u for u in mappe))
            elif o.startswith(b"UID FETCH"):
                _, _, uider, hva = k.split(b" ", 3)
                for n, u in enumerate(mappe, 1):
                    if str(u).encode() in uider.split(b","):
                        if b"BODY" in hva:
                            if s.kutt_etter is not None:
                                s.kutt_etter -= 1
                                if s.kutt_etter < 0:
                                    self.connection.close()
                                    return
                            self.wfile.write(b"* %d FETCH (UID %d BODY[] {%d}\r\n%s)\r\n" % (n, u, len(mappe[u]), mappe[u]))
                        else:
                            self.ut(b'* %d FETCH (UID %d RFC822.SIZE %d INTERNALDATE "05-Jan-2024 10:00:00 +0100")' % (n, u, len(mappe[u])))
            elif o == b"LOGOUT":
                self.ut(b"* BYE")
                self.ut(tag + b" OK")
                return
            elif o != b"NOOP":
                self.ut(tag + b" BAD ukjent")
                continue
            self.ut(tag + b" OK ferdig")


class Gmail(http.server.ThreadingHTTPServer):
    daemon_threads = True

    def __init__(self, poster, port=0, konto="ola@gmail.example"):
        # poster = {id: (raa, [etiketter])}
        self.poster, self.konto, self.logg, self.feil, self.scope = poster, konto, [], [], "https://www.googleapis.com/auth/gmail.readonly"
        self.fornyer, self.felt = "fornyer-1", {}
        self.etiketter = {"INBOX": "INBOX", "SENT": "SENT", "SPAM": "SPAM", "UNREAD": "UNREAD", "Label_1": "Forening/Årsmøte"}
        super().__init__(("127.0.0.1", port), GmailSvar)


class GmailSvar(http.server.BaseHTTPRequestHandler):
    def svar(self, data, kode=200):
        b = json.dumps(data).encode()
        self.send_response(kode)
        self.send_header("Content-Length", str(len(b)))
        self.end_headers()
        self.wfile.write(b)

    def do_POST(self):
        s = self.server
        f = {k: v[0] for k, v in parse_qs(self.rfile.read(int(self.headers["Content-Length"])).decode()).items()}
        s.logg.append("POST " + self.path)
        s.felt = f
        if self.path != "/token" or f.get("refresh_token", s.fornyer) != s.fornyer:
            return self.svar({"error": "invalid_grant"}, 400)
        self.svar({"access_token": "tilgang", "expires_in": 3600, "scope": s.scope, "refresh_token": s.fornyer})

    def do_GET(self):
        s, u = self.server, urlsplit(self.path)
        q = {k: v[0] for k, v in parse_qs(u.query).items()}
        s.logg.append("GET " + u.path)
        if s.feil and u.path.startswith("/messages/"):
            return self.svar({"error": "rateLimitExceeded"}, s.feil.pop())
        if self.headers.get("Authorization") != "Bearer tilgang":
            return self.svar({}, 401)
        if u.path == "/profile":
            return self.svar({"emailAddress": s.konto})
        if u.path == "/labels":
            return self.svar({"labels": [{"id": i, "name": n} for i, n in s.etiketter.items()]})
        if u.path == "/messages":
            alle = [i for i, (_, e) in s.poster.items() if q.get("labelIds", "") in ("", *e)]
            fra = int(q.get("pageToken", 0))
            d = {"messages": [{"id": i} for i in alle[fra:fra + 7]]} if alle else {}
            if fra + 7 < len(alle):
                d["nextPageToken"] = str(fra + 7)
            return self.svar(d)
        p = s.poster.get(u.path.rpartition("/")[2])
        if not p:
            return self.svar({}, 404)
        self.svar({"raw": base64.urlsafe_b64encode(p[0]).decode().rstrip("="), "internalDate": "1704445200000"})

    def log_message(self, *_):
        pass


def start(server):
    threading.Thread(target=server.serve_forever, daemon=True).start()
    return server


def standard():
    """Samme e-post nr. 3 ligger i begge kontoene (samme Message-ID, ulike hoder), slik videresendingen gir."""
    imap = {"INBOX": {1: epost(1), 2: epost(2), 3: epost(3)}, "Sendt": {1: epost(4)}, "INBOX.Arkiv": {5: epost(1), 9: epost(5)}}
    gmail = {f"g{n}": (epost(n), ["SENT"] if n % 5 == 0 else ["INBOX", "UNREAD"]) for n in range(6, 26)}
    gmail["g3"] = (b"X-Forwarded-For: prove\r\n" + epost(3), ["INBOX", "Label_1"])
    gmail["gspam"] = (epost(99, "Vinn en bil"), ["SPAM"])
    return imap, gmail


if __name__ == "__main__":
    i, g = standard()
    start(Imap(i, int(sys.argv[1])))
    start(Gmail(g, int(sys.argv[2])))
    print("klar", flush=True)
    threading.Event().wait()
