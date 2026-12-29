#!/usr/bin/env python3
import json,sys
from http.server import *
p=int(sys.argv[sys.argv.index("--port")+1]); T="whisper" in sys.argv[0]
class H(BaseHTTPRequestHandler):
    def log_message(s,*a): pass
    def ut(s,d): b=json.dumps(d).encode(); s.send_response(200); s.send_header("Content-Length",str(len(b))); s.end_headers(); s.wfile.write(b)
    def do_GET(s): s.ut({})
    def do_POST(s):
        k=s.rfile.read(int(s.headers["Content-Length"]))
        if T: assert b'name="file"' in k and b"RIFF" in k; s.ut({"text":" Hei\n på deg "})
        elif json.loads(k)["stream"]: s.send_response(200); s.end_headers(); s.wfile.write(b'data: {"choices":[{"delta":{"content":"Hei"}}]}\n\ndata: [DONE]\n\n')
        else: d=json.loads(k); s.ut({"choices":[{"message":{"content":"En katt. "+str(len(d["messages"][0]["content"]))}}]})
ThreadingHTTPServer(("127.0.0.1",p),H).serve_forever()
