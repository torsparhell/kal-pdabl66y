"""En liten, falsk Beeper Desktop med oppdiktede samtaler. Skriver ned alt den blir bedt om, så testene kan vise at kopien bare leser.
Kjøres også alene:  python -m tester.falskbeeper <port>"""
import http.server
import json
import sys
import threading
import time
from datetime import datetime, timezone
from urllib.parse import parse_qs, unquote, urlsplit

NAA = int(time.time())
DAG = 86400


def iso(t):
    return datetime.fromtimestamp(t, timezone.utc).isoformat(timespec="milliseconds").replace("+00:00", "Z")


def m(nr, tekst, t, fra="Kari Prøve", **ekstra):
    return {"id": str(nr), "senderID": "@" + fra, "senderName": fra, "timestamp": iso(t), "sortKey": str(nr), "text": tekst, "type": "TEXT", **ekstra}


class Beeper(http.server.ThreadingHTTPServer):
    daemon_threads = True

    def __init__(self, port=0, versjon="4.2.900", token="lesenokkel"):
        self.versjon, self.token, self.logg, self.feil, self.side = versjon, token, [], [], 5
        self.samtaler, self.poster = {}, {}
        self.stopp_ved = {}         # {samtale: antall sider før Beeper sier «mer», men ikke gir det}
        self.feil_i = {}            # {samtale: svarkoden meldingene i den alltid gir}
        self.merker_lest, self.ukjent_plass = False, False
        super().__init__(("127.0.0.1", port), Svar)

    def ny(self, id_, navn, nettverk, poster, **ekstra):
        self.samtaler[id_] = {"id": id_, "accountID": "konto-" + nettverk, "network": nettverk, "title": navn, "type": "single", "unreadCount": 0,
                              "participants": {"items": [], "hasMore": False, "total": 2}, **ekstra}
        self.poster[id_] = poster
        self.aktiv(id_)

    def aktiv(self, id_, t=None):
        self.samtaler[id_]["lastActivity"] = iso(t or max((datetime.fromisoformat(p["timestamp"]).timestamp() for p in self.poster[id_]), default=NAA))


class Svar(http.server.BaseHTTPRequestHandler):
    def alt(self):
        s, u = self.server, urlsplit(self.path)
        q = {k: v[0] for k, v in parse_qs(u.query).items()}
        s.logg.append(self.command + " " + self.path)
        if self.command != "GET":
            return self.svar({}, 500)
        if u.path == "/v1/info":
            return self.svar({"app": {"version": s.versjon}})
        if self.headers.get("Authorization") != "Bearer " + s.token:
            return self.svar({}, 401)
        if s.feil:
            return self.svar({}, s.feil.pop())
        d = [unquote(x) for x in u.path.split("/")[3:]]
        if d in ([], ["search"]):
            alle = sorted(s.samtaler.values(), key=lambda c: c["lastActivity"], reverse=True)
            alle = [c for c in alle if bool(c.get("isArchived")) == (q.get("inbox") == "archive") and q.get("inbox") != "low-priority"]
            return self.svar(self.bla(alle, q, 3))
        if d[0] not in s.samtaler:
            return self.svar({}, 404)
        if len(d) == 1:
            return self.svar(s.samtaler[d[0]])
        poster = s.poster[d[0]]
        if len(d) == 3:
            p = [p for p in poster if p["id"] == d[2]]
            return self.svar(p[0] if p else {}, 200 if p else 404)
        if d[0] in s.feil_i:
            return self.svar({}, s.feil_i[d[0]])
        if s.merker_lest and s.samtaler[d[0]]["unreadCount"]:
            s.samtaler[d[0]] |= {"unreadCount": 0, "lastReadMessageSortKey": "ny"}
        if q.get("cursor") and s.ukjent_plass:
            s.ukjent_plass = False
            return self.svar({}, 400)
        side = self.bla(sorted(poster, key=lambda p: p["timestamp"], reverse=True), q, s.side)
        if int(q.get("cursor") or 0) >= s.stopp_ved.get(d[0], 10 ** 9) * s.side:
            side = {"items": [], "hasMore": True, "oldestCursor": q["cursor"], "newestCursor": None}
        self.svar(side)

    do_GET = do_POST = do_PUT = do_PATCH = do_DELETE = alt

    @staticmethod
    def bla(alle, q, n):
        fra = int(q.get("cursor") or 0)
        biter = alle[fra:fra + n]
        return {"items": biter, "hasMore": fra + n < len(alle), "oldestCursor": str(fra + n) if biter else None, "newestCursor": str(fra)}

    def svar(self, data, kode=200):
        b = json.dumps(data).encode()
        self.send_response(kode)
        self.send_header("Content-Length", str(len(b)))
        self.end_headers()
        self.wfile.write(b)

    def log_message(self, *_):
        pass


def standard(port=0):
    b = Beeper(port)
    b.ny("!a:beeper.local", "Kari Prøve", "Signal", [m(i, f"Prøvemelding nummer {i}", NAA - (40 - i) * DAG) for i in range(1, 24)]
         + [m(30, "Skal vi spise middag på tirsdag?", NAA - 3600), m(31, "Ja, gjerne", NAA - 1800, "Ola Prøve", isSender=True)], unreadCount=2)
    b.ny("!b:beeper.local", "Turgruppa", "WhatsApp", [m(i, f"Tur nummer {i} til Åsen", NAA - (400 - i) * DAG, "Per Prøve") for i in range(1, 13)]
         + [m(20, None, NAA - 2 * DAG, "Per Prøve", type="FILE", attachments=[{"type": "unknown", "fileName": "kjøreplan.pdf"}]),
            m(21, "Se her", NAA - DAG, "Kari Prøve", links=[{"title": "Hyttetur på fjellet", "url": "https://example.com/hytte"}])], type="group")
    b.ny("!c:beeper.local", "Hemmelig Prøve", "Signal", [m(i, f"forsvinnende ord {i}", NAA - i * 60) for i in range(1, 9)], messageExpirySeconds=604800)
    b.ny("!d:beeper.local", "Gammel Prøve", "Facebook", [m(i, f"Gammel hilsen {i}", NAA - (900 - i) * DAG, "Gammel Prøve") for i in range(1, 31)], isArchived=True)
    b.stopp_ved["!d:beeper.local"] = 2
    b.ny("!e:beeper.local", "Kari Prøve", "Signal", [], merge={"chatIDs": ["!a:beeper.local"]})
    return b


if __name__ == "__main__":
    b = standard(int(sys.argv[1]))
    threading.Thread(target=b.serve_forever, daemon=True).start()
    print("klar", flush=True)
    threading.Event().wait()
