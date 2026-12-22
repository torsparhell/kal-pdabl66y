"""Står der «tailscale serve» ville stått i prøven på Windows: https på 443, videre til søketjenesten på maskinen.
python -m tester.tlsfront <sertifikat.pem> <port>"""
import http.client
import ssl
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


class Videre(BaseHTTPRequestHandler):
    def do_GET(self):
        c = http.client.HTTPConnection("127.0.0.1", int(sys.argv[2]), timeout=10)
        try:
            c.request("GET", self.path, headers={h: v for h, v in self.headers.items() if h.lower() == "authorization"})
            r = c.getresponse()
            kode, b = r.status, r.read()
        except OSError:
            kode, b = 502, b""
        self.send_response(kode)
        self.send_header("Content-Length", str(len(b)))
        self.end_headers()
        self.wfile.write(b)

    def log_message(self, *_):
        pass


s = ThreadingHTTPServer(("127.0.0.1", 443), Videre)
k = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
k.load_cert_chain(sys.argv[1])
s.socket = k.wrap_socket(s.socket, server_side=True)
s.serve_forever()
