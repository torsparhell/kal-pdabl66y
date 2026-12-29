#!/usr/bin/env python3
"""Lokal KI-hjelper for Mac. Tar tale- og bildejobber fra Lokal KI på Visning.
Bare standardbiblioteket, Python 3.9. Lytter bare på 127.0.0.1; Tailscale Serve slipper inn Tors egen konto.
Innhold (lyd, bilder, tekst) skrives aldri til disk eller logg."""
import json, os, re, signal, subprocess, sys, threading, time, urllib.error, urllib.request, uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ROT = os.path.dirname(os.path.abspath(__file__))
PORT = int(os.environ.get("LKH_PORT", "9943"))
TAILSCALE = os.environ.get("LKH_TAILSCALE", "/Applications/Tailscale.app/Contents/MacOS/Tailscale")
GB = 1024 ** 3
MAKS_KROPP = 60 * 1024 * 1024
LUFT = 1.5            # GB som alltid skal være igjen til Mac-en selv
MIN_BATTERI = 30

def sti(*d): return os.path.join(ROT, *d)

MODELLER = {
    "tale": dict(navn="NB-Whisper", gb=1.8, port=PORT + 1, ledig_etter=600, helse="/",
                 filer=["modeller/nb-whisper-large-q5_0.bin"],
                 kommando=lambda p: [sti("motor/whisper-server"), "-m", sti("modeller/nb-whisper-large-q5_0.bin"),
                                     "--host", "127.0.0.1", "--port", str(p), "-l", "no", "-nt"]),
    "bilde": dict(navn="Gemma 4 E4B", gb=6.5, port=PORT + 2, ledig_etter=300, helse="/health",
                  filer=["modeller/gemma-4-E4B-it-Q4_K_M.gguf", "modeller/gemma-4-E4B-mmproj-F16.gguf"],
                  kommando=lambda p: [sti("motor/llama/llama-server"), "-m", sti("modeller/gemma-4-E4B-it-Q4_K_M.gguf"),
                                      "--mmproj", sti("modeller/gemma-4-E4B-mmproj-F16.gguf"), "--host", "127.0.0.1",
                                      "--port", str(p), "-c", "8192", "-np", "1", "-ngl", "99", "--reasoning-budget", "0"]),
}

class Feil(Exception):
    def __init__(self, kode, tekst, status=503): self.kode, self.tekst, self.status = kode, tekst, status

# Uten TAILSCALE_BE_CLI prøver Tailscale-programmet å åpne vinduet sitt når det startes i bakgrunnen, og svarer ikke
MILJO = {**os.environ, "TAILSCALE_BE_CLI": "1"}
def kjor(*a, frist=8):
    try: return subprocess.run(a, capture_output=True, text=True, timeout=frist, env=MILJO, stdin=subprocess.DEVNULL).stdout
    except (OSError, subprocess.SubprocessError): return ""

def logg(t): print(time.strftime("%d.%m %H.%M.%S"), t, flush=True)

# ---- hva Mac-en har råd til ----
def ledig_gb():
    """Apples eget mål (det samme som styrer «Minnebelastning»): regner med bufrede filer og det som kan komprimeres"""
    try:
        tot, prosent = (int(x) for x in kjor("sysctl", "-n", "hw.memsize", "kern.memorystatus_level").split())
        return tot / GB * prosent / 100
    except ValueError: return 0.0

def bygger():
    """En app kompileres. At en runner bare er i gang, teller ikke."""
    return bool(kjor("pgrep", "-x", "xcodebuild|swift-frontend").strip())

def batteri():
    t = kjor("pmset", "-g", "batt")
    m = re.search(r"(\d+)%", t)
    return "Battery Power" in t, int(m[1]) if m else 100

class Modell:
    def __init__(self, id, d):
        self.id, self.d = id, d
        self.pros, self.brukt, self.las, self.i_bruk = None, 0.0, threading.Lock(), 0
    def lever(self): return self.pros is not None and self.pros.poll() is None
    def installert(self): return all(os.path.exists(sti(f)) for f in self.d["filer"]) and os.path.exists(self.d["kommando"](0)[0])
    def stopp(self, hvorfor):
        p, self.pros = self.pros, None
        if p and p.poll() is None:
            logg(f"tar ut {self.d['navn']}: {hvorfor}")
            p.terminate()
            try: p.wait(8)
            except subprocess.TimeoutExpired: p.kill(); p.wait()

M = {k: Modell(k, v) for k, v in MODELLER.items()}
STYR = threading.Lock()     # inn- og utlasting, én om gangen

def hinder(m):
    """Hvorfor Mac-en ikke kan ta jobben nå, eller None"""
    if not m.installert(): return Feil("IKKE_INSTALLERT", f"{m.d['navn']} er ikke lastet ned på MacBooken.")
    if bygger(): return Feil("BYGGER", "MacBooken bygger en app.")
    paa_batteri, prosent = batteri()
    if paa_batteri and prosent < MIN_BATTERI: return Feil("BATTERI", f"MacBooken har {prosent} % strøm.")
    if m.lever(): return None
    andre = sum(x.d["gb"] for x in M.values() if x is not m and x.lever() and not x.i_bruk)
    if ledig_gb() + andre < m.d["gb"] + LUFT: return Feil("FULLT", "MacBooken har ikke nok ledig minne.")
    return None

def sorg_for(m):
    """Laster modellen om den ikke er inne. Holder STYR."""
    h = hinder(m)
    if h: raise h
    if m.lever(): return
    if ledig_gb() < m.d["gb"] + LUFT:
        for x in M.values():
            if x is not m and not x.i_bruk: x.stopp("trenger plassen")
    logg(f"laster {m.d['navn']}")
    start, port = time.time(), m.d["port"]
    m.pros = subprocess.Popen(m.d["kommando"](port), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, stdin=subprocess.DEVNULL)
    while time.time() - start < 120:
        if not m.lever(): m.pros = None; raise Feil("STARTET_IKKE", f"{m.d['navn']} startet ikke på MacBooken.")
        try:
            with urllib.request.urlopen(f"http://127.0.0.1:{port}{m.d['helse']}", timeout=2) as s:
                if s.status == 200: logg(f"{m.d['navn']} klar etter {time.time()-start:.1f} s"); return
        except (urllib.error.URLError, OSError): pass
        time.sleep(0.2)
    m.stopp("ble aldri klar"); raise Feil("STARTET_IKKE", f"{m.d['navn']} ble ikke klar i tide.")

class Bruk:
    """Holder modellen inne og Mac-en våken mens jobben går"""
    def __init__(self, id): self.m = M[id]
    def __enter__(self):
        with STYR:
            sorg_for(self.m); self.m.i_bruk += 1
        try: self.vaken = subprocess.Popen(["caffeinate", "-i", "-t", "600"])
        except OSError: self.vaken = None
        self.m.las.acquire()
        return self.m
    def __exit__(self, *a):
        self.m.las.release()
        with STYR: self.m.i_bruk -= 1; self.m.brukt = time.time()
        if self.vaken: self.vaken.terminate(); self.vaken.wait()

def rydd():
    fil = os.path.abspath(__file__); utgave = os.path.getmtime(fil)
    while True:
        time.sleep(5)
        try:
            # Ny utgave av denne fila: slutt når ingenting er i gang, så starter Mac-en den nye av seg selv
            if os.path.getmtime(fil) != utgave and time.time() - os.path.getmtime(fil) > 5 and not any(m.i_bruk for m in M.values()):
                logg("ny utgave, starter på nytt"); slutt()
            b = any(m.lever() for m in M.values()) and bygger()
            with STYR:
                for m in M.values():
                    if not m.lever() or m.i_bruk: continue
                    if b: m.stopp("MacBooken bygger en app")
                    elif time.time() - m.brukt > m.d["ledig_etter"]: m.stopp("ikke i bruk")
        except Exception as e: logg(f"rydding feilet: {type(e).__name__}")

def post(m, vei, kropp, type_, frist=600):
    r = urllib.request.Request(f"http://127.0.0.1:{m.d['port']}{vei}", data=kropp, headers={"Content-Type": type_})
    try:
        with urllib.request.urlopen(r, timeout=frist) as s: return json.load(s)
    except (urllib.error.URLError, OSError, ValueError) as e:
        logg(f"{m.d['navn']} feilet: {type(e).__name__} {getattr(e, 'code', '')}")
        raise Feil("MODELLFEIL", f"{m.d['navn']} klarte ikke jobben.", 502)

def tale(wav):
    if wav[:4] != b"RIFF": raise Feil("UGYLDIG", "Lyden må være wav.", 400)
    g = uuid.uuid4().hex
    felt = b"".join(f'--{g}\r\nContent-Disposition: form-data; name="{n}"\r\n\r\n{v}\r\n'.encode()
                    for n, v in (("response_format", "json"), ("language", "no"), ("temperature", "0.0")))
    kropp = felt + f'--{g}\r\nContent-Disposition: form-data; name="file"; filename="o.wav"\r\nContent-Type: audio/wav\r\n\r\n'.encode() + wav + f"\r\n--{g}--\r\n".encode()
    with Bruk("tale") as m: ut = post(m, "/inference", kropp, f"multipart/form-data; boundary={g}")
    if not isinstance(ut.get("text"), str): raise Feil("MODELLFEIL", "NB-Whisper svarte uten tekst.", 502)
    return {"tekst": " ".join(ut["text"].split()), "modell": "NB-Whisper"}

BILDE = re.compile(r"data:image/(png|jpeg|webp|gif);base64,[A-Za-z0-9+/=]+\Z")
def bilde(d):
    b, s = d.get("bilde"), d.get("sporsmal") or ""
    if not isinstance(b, str) or not BILDE.match(b) or not isinstance(s, str): raise Feil("UGYLDIG", "Bildet kunne ikke leses.", 400)
    be = ("Beskriv bildet nøyaktig på norsk for en annen språkmodell som ikke kan se det. Skriv av all synlig tekst og alle tall ordrett. "
          "Ta med ting, plassering, farger og det som skiller seg ut. Si fra om noe er uleselig, og gjett ikke. Svar bare med beskrivelsen.")
    if s.strip(): be += "\n\nBrukeren spurte om dette. Ta med det i bildet som trengs for å svare, men svar ikke selv:\n" + s.strip()[:2000]
    k = {"messages": [{"role": "user", "content": [{"type": "image_url", "image_url": {"url": b}}, {"type": "text", "text": be}]}],
         "temperature": 0.2, "max_tokens": 1500, "stream": False}
    with Bruk("bilde") as m: ut = post(m, "/v1/chat/completions", json.dumps(k).encode(), "application/json")
    try: t = ut["choices"][0]["message"]["content"].strip()
    except (KeyError, IndexError, AttributeError, TypeError): t = ""
    if not t: raise Feil("MODELLFEIL", "Gemma svarte uten tekst.", 502)
    return {"tekst": t, "modell": "Gemma 4 E4B"}

def chat(d, svarer):
    """Gemma svarer selv, når Visning ikke har plass. Strømmen går rett gjennom."""
    m_ = d.get("meldinger")
    if not isinstance(m_, list) or not m_ or not all(isinstance(x, dict) and x.get("role") in ("system", "user", "assistant") for x in m_): raise Feil("UGYLDIG", "Ugyldig samtale.", 400)
    k = json.dumps({"messages": [{"role": x["role"], "content": x.get("content", "")} for x in m_], "stream": True, "cache_prompt": True}).encode()
    with Bruk("bilde") as m:
        q = urllib.request.Request(f"http://127.0.0.1:{m.d['port']}/v1/chat/completions", data=k, headers={"Content-Type": "application/json"})
        try: s = urllib.request.urlopen(q, timeout=600)
        except (urllib.error.URLError, OSError) as e:
            logg(f"chat feilet: {getattr(e, 'code', type(e).__name__)}")
            raise Feil("FOR_LANG" if getattr(e, "code", 0) == 400 else "MODELLFEIL", "Samtalen er for lang for MacBooken." if getattr(e, "code", 0) == 400 else "Gemma klarte ikke jobben.", 502)
        with s:                       # brytes forbindelsen, lukkes denne, og Gemma stopper
            svarer.start_strom()
            for linje in s: svarer.wfile.write(linje); svarer.wfile.flush()

def helse():
    ut = {"lokalkiHjelper": 1, "kan": {}, "begge": ledig_gb() + sum(x.d["gb"] for x in M.values() if x.lever()) >= sum(x.d["gb"] for x in M.values()) + LUFT}
    for id, m in M.items():
        h = hinder(m)
        ut["kan"][id] = {"ja": h is None, "inne": m.lever(), "navn": m.d["navn"], **({"kode": h.kode, "hvorfor": h.tekst} if h else {})}
    return ut

# ---- hvem som slipper inn ----
_eier = [None, 0.0]
def eier():
    """Kontoen Mac-en selv er logget på med i Tailscale"""
    if os.environ.get("LKH_EIER"): return os.environ["LKH_EIER"]
    if _eier[0] is None or time.time() - _eier[1] > 600:
        try:
            s = json.loads(kjor(TAILSCALE, "status", "--json"))
            _eier[:] = [s["User"][str(s["Self"]["UserID"])]["LoginName"], time.time()]
        except (ValueError, KeyError, TypeError):
            if _eier[0] is None: logg("Tailscale sier ikke hvem som eier Mac-en. Ingen slipper inn.")
    return _eier[0]

class H(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    timeout = 60
    def log_message(self, *a): pass
    def svar(self, kode, d):
        b = json.dumps(d, ensure_ascii=False).encode()
        self.send_response(kode)
        for n, v in (("Content-Type", "application/json; charset=utf-8"), ("Content-Length", str(len(b))), ("Cache-Control", "no-store"), ("Connection", "close")): self.send_header(n, v)
        self.end_headers(); self.wfile.write(b); self.close_connection = True
    def start_strom(self):
        self.strommer = True; self.close_connection = True
        self.send_response(200)
        for n, v in (("Content-Type", "text/event-stream; charset=utf-8"), ("Cache-Control", "no-store"), ("Connection", "close")): self.send_header(n, v)
        self.end_headers()
    def gjor(self, f):
        self.strommer = False
        try:
            e = eier()
            # X-LokalKI kan ikke settes av en nettside uten forhåndssjekk, og den svarer vi aldri ja på
            if not e or self.headers.get("Tailscale-User-Login") != e or self.headers.get("X-LokalKI") != "1" or self.headers.get("Origin"):
                raise Feil("INGEN_TILGANG", "Bare Tors egen konto slipper inn.", 403)
            ut = f()
            if not self.strommer: self.svar(200, ut)
        except Feil as x: self.svar(x.status, {"feil": {"kode": x.kode, "tekst": x.tekst}})
        except (BrokenPipeError, ConnectionResetError): pass
        except Exception as x:
            logg(f"uventet feil: {type(x).__name__}")
            if self.strommer: return
            self.svar(500, {"feil": {"kode": "FEIL", "tekst": "Noe gikk galt på MacBooken."}})
    def kropp(self):
        try: n = int(self.headers.get("Content-Length", ""))
        except ValueError: raise Feil("UGYLDIG", "Mangler lengde.", 411)
        if not 0 < n <= MAKS_KROPP: raise Feil("FOR_STOR", "Filen er for stor.", 413)
        return self.rfile.read(n)
    def do_GET(self): self.gjor(lambda: helse() if self.path == "/helse" else self.finnes_ikke())
    def do_POST(self):
        def f():
            if self.path == "/tale": return tale(self.kropp())
            if self.path in ("/bilde", "/chat"):
                try: d = json.loads(self.kropp())
                except ValueError: d = None
                if not isinstance(d, dict): raise Feil("UGYLDIG", "Ugyldig forespørsel.", 400)
                return bilde(d) if self.path == "/bilde" else chat(d, self)
            self.finnes_ikke()
        self.gjor(f)
    def finnes_ikke(self): raise Feil("FINNES_IKKE", "Finnes ikke.", 404)

def slutt(*a):
    for m in M.values(): m.stopp("hjelperen stopper")
    os._exit(0)

def main():
    signal.signal(signal.SIGTERM, slutt); signal.signal(signal.SIGINT, slutt)
    threading.Thread(target=rydd, daemon=True).start()
    s = ThreadingHTTPServer(("127.0.0.1", PORT), H); s.daemon_threads = True
    logg(f"klar på port {PORT}"); s.serve_forever()

if __name__ == "__main__": main()
