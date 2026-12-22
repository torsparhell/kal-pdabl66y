"""Kobler søketjenesten til Brev gjennom Tailscale: kryptert adresse bare enhetene i Tors eget nett når, og en QR-kode i vinduet.

Bruker bare «tailscale serve», aldri «funnel». Tjenesten lytter fortsatt bare på maskinen selv.
Nøkkelen står bare i QR-koden, som skrives rett til skjermen: aldri som tekst, og aldri i utdata, en logg eller en fil.
"""
import json
import os
import re
import shutil
import subprocess
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

from .felles import WINDOWS, Feil

PORTER = (443, 8443, 10000)
# Samme regel som VisningSok.godkjent i Brev
ADRESSE = re.compile(r"https://[a-z0-9-]{1,63}\.[a-z0-9-]{1,63}\.ts\.net(:[0-9]{1,5})?")
DNS_SIDEN = "https://login.tailscale.com/admin/dns"


def program():
    """Den installerte utgaven først, så et program med samme navn i mappa man står i, aldri brukes."""
    if WINDOWS:
        fil = Path(os.environ.get("ProgramFiles", r"C:\Program Files")) / "Tailscale" / "tailscale.exe"
        return str(fil) if fil.exists() else None
    return shutil.which("tailscale", path="/usr/bin:/usr/sbin:/usr/local/bin")


def kjor(*valg, frist=30):
    p = program()
    if not p:
        raise Feil("feil", "Tailscale er ikke installert på denne maskinen.\n"
                           "Neste: hent det på https://tailscale.com/download, logg inn med samme konto som på iPhone, og lim inn linja på nytt")
    try:
        r = subprocess.run([p, *valg], stdin=subprocess.DEVNULL, capture_output=True, timeout=frist)
    except subprocess.TimeoutExpired as e:
        return None, (e.stdout or b"").decode("utf-8", "replace") + (e.stderr or b"").decode("utf-8", "replace")
    ut, feil = (b.decode("utf-8", "replace") for b in (r.stdout, r.stderr))
    return r.returncode, ut if r.returncode == 0 else ut + feil


def status():
    kode, ut = kjor("status", "--json")
    try:
        s = json.loads(ut)
        if isinstance(s, dict) and s.get("BackendState"):
            return s
    except ValueError:
        pass
    raise Feil("feil", "Tailscale svarer ikke på denne maskinen.\n"
                       "Neste: trykk Start, skriv Tailscale og trykk Enter. Vent til ikonet ved klokka er på, og lim inn linja på nytt")


def krev_tilkoblet(s):
    t = s["BackendState"]
    if t == "NeedsLogin":
        raise Feil("feil", "Tailscale er ikke logget inn på denne maskinen.\n"
                           "Neste: klikk på Tailscale-ikonet ved klokka, velg «Log in», bruk samme konto som på iPhone, og lim inn linja på nytt")
    if t == "NeedsMachineAuth":
        raise Feil("feil", "Denne maskinen venter på godkjenning i Tailscale.\n"
                           "Neste: åpne https://login.tailscale.com/admin/machines, trykk de tre prikkene ved maskinen, velg «Approve», og lim inn linja på nytt")
    if t != "Running":
        raise Feil("feil", "Tailscale er slått av på denne maskinen.\n"
                           "Neste: klikk på Tailscale-ikonet ved klokka, velg «Connect», og lim inn linja på nytt")


def vertsnavn(s):
    v = ((s.get("Self") or {}).get("DNSName") or "").rstrip(".").lower()
    return v if ADRESSE.fullmatch("https://" + v) else None


def har_https(s):
    """Navnet og sertifikatet kommer fra Tailscale, og må være slått på én gang for nettet."""
    return bool(vertsnavn(s)) and vertsnavn(s) in [d.lower() for d in s.get("CertDomains") or []]


def vent_paa_https(frist=900, pause=3):
    s = status()
    krev_tilkoblet(s)
    if har_https(s):
        return s
    print(f"""
Én ting må slås på i Tailscale, bare denne gangen: krypterte adresser (HTTPS).
  1. Siden åpnes nå i nettleseren: {DNS_SIDEN}
     Logg inn med samme konto som på iPhone hvis den spør.
  2. Finn «MagicDNS». Står det «Enable MagicDNS», trykk på den.
  3. Finn «HTTPS Certificates» nederst, trykk «Enable HTTPS» og bekreft.
     Tailscale sier fra om at navnet på maskinen blir synlig i en offentlig liste. Bare navnet, ikke innholdet.
Vent her. Det går videre av seg selv når det er slått på.""", flush=True)
    if WINDOWS and not os.environ.get("EPOSTKOPI_PROVE"):
        import webbrowser
        webbrowser.open(DNS_SIDEN)
    slutt = time.monotonic() + frist
    while time.monotonic() < slutt:
        time.sleep(pause)
        s = status()
        krev_tilkoblet(s)
        if har_https(s):
            print("HTTPS er slått på.", flush=True)
            return s
    raise Feil("feil", "HTTPS er fortsatt ikke slått på i Tailscale.\nNeste: gjør de tre punktene over, og lim inn linja på nytt")


def delinger():
    kode, ut = kjor("serve", "status", "--json")
    try:
        d = json.loads(ut)
        if kode == 0 and (d is None or isinstance(d, dict)):
            return d or {}
    except ValueError:
        pass
    raise Feil("feil", "Får ikke lest hva Tailscale deler fra denne maskinen.\nNeste: oppdater Tailscale på maskinen, og lim inn linja på nytt")


def _maal(port):
    return f"http://127.0.0.1:{port}"


def _er_vaar(d, vert, p, maal):
    h = ((d.get("Web") or {}).get(f"{vert}:{p}") or {}).get("Handlers") or {}
    return list(h) == ["/"] and (h["/"].get("Proxy") or "").rstrip("/") == maal


def del_tjenesten(vert, port):
    """Svarer med adressen. Rører aldri noe annet maskinen alt deler, og godtar aldri en adresse som er åpen mot internett."""
    maal, d = _maal(port), delinger()
    ny = next((p for p in PORTER if _er_vaar(d, vert, p, maal)), None)
    if ny is None:
        ny = next((p for p in PORTER if str(p) not in (d.get("TCP") or {}) and f"{vert}:{p}" not in (d.get("Web") or {})), None)
        if ny is None:
            raise Feil("feil", "Alle adressene i Tailscale er brukt til noe annet på denne maskinen. Ingenting er endret. Si fra til Claude")
        if (d.get("AllowFunnel") or {}).get(f"{vert}:{ny}"):
            raise Feil("feil", "Adressen er åpnet mot internett i Tailscale (Funnel). Stoppet. Si fra til Claude")
        kode, ut = kjor("serve", "--bg", "--yes", f"--https={ny}", maal, frist=60)
        d = delinger()
        if not _er_vaar(d, vert, ny, maal):
            if "denied" in ut.lower():
                raise Feil("feil", "Tailscale lot ikke brukeren din dele tjenesten.\n"
                                   "Neste: åpne Tailscale mens du er logget på Windows som deg selv, og lim inn linja på nytt")
            raise Feil("feil", f"Tailscale ville ikke dele tjenesten (svar {kode}). Si fra til Claude")
    if (d.get("AllowFunnel") or {}).get(f"{vert}:{ny}"):
        raise Feil("feil", "Adressen er åpnet mot internett i Tailscale (Funnel). Stoppet. Si fra til Claude")
    return f"https://{vert}" + ("" if ny == 443 else f":{ny}")


def slutt_aa_dele(port):
    """Ved avinstallering: tar bare bort vår egen deling."""
    vert, d = vertsnavn(status()), delinger()
    for p in PORTER:
        if vert and _er_vaar(d, vert, p, _maal(port)):
            kjor("serve", f"--https={p}", "off")


def vent_paa_tjenesten(port, nokkel, frist=30):
    """Spør tjenesten på maskinen selv. Her brukes nøkkelen, og den forlater aldri maskinen."""
    apner = urllib.request.build_opener(urllib.request.ProxyHandler({}))
    r = urllib.request.Request(_maal(port) + "/helse", headers={"Authorization": "Bearer " + nokkel})
    slutt = time.monotonic() + frist
    while True:
        try:
            with apner.open(r, timeout=5) as s:
                return json.loads(s.read())
        except urllib.error.HTTPError as e:
            if e.code == 503:
                return None         # går, men indeksen er ikke laget ennå
            if e.code == 401:
                raise Feil("feil", "Noe annet enn søketjenesten svarer på maskinen. Start maskinen på nytt, og lim inn linja igjen")
        except (OSError, ValueError):
            pass
        if time.monotonic() > slutt:
            raise Feil("feil", "Søketjenesten startet ikke. Start maskinen på nytt, og lim inn linja igjen")
        time.sleep(1)


def prov_adressen(adresse, frist=150):
    """Prøver hele veien gjennom Tailscale UTEN nøkkelen: søketjenesten skal svare 401. Den første gangen lages sertifikatet,
    og det kan ta et minutt. curl følger med Windows og bruker Windows sine egne sertifikater."""
    curl = str(Path(os.environ.get("SystemRoot", r"C:\Windows")) / "System32" / "curl.exe") if WINDOWS else shutil.which("curl")
    if not curl:
        raise Feil("feil", "Mangler programmet curl")
    slutt, sa_fra = time.monotonic() + frist, False
    while True:
        r = subprocess.run([curl, "-q", "-s", "--noproxy", "*", "--max-time", "40", "-w", "\n%{http_code}", adresse + "/helse"],
                           stdin=subprocess.DEVNULL, capture_output=True)
        svar, _, kode = r.stdout.decode("utf-8", "replace").rpartition("\n")
        if kode == "401" and "Mangler gyldig" in svar:
            return
        if time.monotonic() > slutt:
            raise Feil("feil", f"Adressen i Tailscale svarer ikke ennå (kode {r.returncode}/{kode}). Vent fem minutter, og lim inn linja på nytt")
        if not sa_fra:
            print("Venter på at adressen blir klar. Første gang kan det ta et par minutter.", flush=True)
            sa_fra = True
        time.sleep(3)


# ---- QR-koden ----

def innhold(adresse, nokkel):
    if not ADRESSE.fullmatch(adresse) or not re.fullmatch(r"[A-Za-z0-9_-]{32,100}", nokkel or ""):
        raise Feil("feil", "Adressen eller nøkkelen har feil form. Si fra til Claude")
    return json.dumps({"epostkopi": 1, "adresse": adresse, "nokkel": nokkel}, separators=(",", ":"))


def tegn(tekst):
    """QR-koden som linjer med halve blokker, to rader per linje. Mørkt skal vises svart på hvit bunn."""
    import segno
    rader = [list(r) for r in segno.make(tekst, error="l", micro=False, boost_error=False).matrix_iter(border=3)]
    if len(rader) % 2:
        rader.append([0] * len(rader[0]))
    return ["".join(" ▄▀█"[2 * bool(a) + bool(b)] for a, b in zip(o, n)) for o, n in zip(rader[::2], rader[1::2])]


def _fargekoder(skjerm):
    """Slår på farger i det gamle konsollvinduet i Windows."""
    if WINDOWS:
        import ctypes
        import msvcrt
        k, modus = ctypes.windll.kernel32, ctypes.c_ulong()
        h = ctypes.c_void_p(msvcrt.get_osfhandle(skjerm.fileno()))
        if k.GetConsoleMode(h, ctypes.byref(modus)):
            k.SetConsoleMode(h, modus.value | 4)


def vis(tekst):
    """Rett til skjermen, utenom det som kan sendes videre til en fil. Borte igjen når Tor trykker Enter."""
    linjer = tegn(tekst)
    prove = os.environ.get("EPOSTKOPI_PROVE_SKJERM")      # bare testene, med oppdiktet nøkkel
    if prove:
        Path(prove).write_text("\n".join(linjer), "utf-8")
        return
    try:
        skjerm = open("CONOUT$" if WINDOWS else "/dev/tty", "w", encoding="utf-8")
        tastatur = open("CONIN$" if WINDOWS else "/dev/tty", encoding="utf-8")
    except OSError:
        raise Feil("feil", "Koden kan bare vises i et vanlig vindu. Åpne Windows PowerShell fra Start, og lim inn linja der")
    with skjerm, tastatur:
        _fargekoder(skjerm)
        try:
            storrelse = os.get_terminal_size(skjerm.fileno())
            if storrelse.columns < len(linjer[0]) or storrelse.lines < len(linjer) + 4:
                skjerm.write("Vinduet er for lite til koden. Gjør det så stort du kan, og trykk Enter.")
                skjerm.flush()
                tastatur.readline()
        except OSError:
            pass
        skjerm.write("\n" + "".join(f"\x1b[38;2;0;0;0;48;2;255;255;255m{l}\x1b[0m\n" for l in linjer))
        skjerm.write("I Brev på iPhone: Innstillinger, «Søk i e-postkopien», «Skann kode». Ikke ta bilde av koden.\n"
                     "Trykk Enter her når Brev sier «Koblet til Visning». Da tas koden bort.")
        skjerm.flush()
        try:
            tastatur.readline()
        finally:
            skjerm.write("\x1b[2J\x1b[3J\x1b[H")
            skjerm.flush()


def koble(o, nokkel):
    port = int(o.tjeneste.get("port", 8765))
    if not nokkel:
        raise Feil("feil", "Søket er ikke slått på. Bruk linja med valget «sok» i README")
    krev_tilkoblet(status())
    svar = vent_paa_tjenesten(port, nokkel)
    s = vent_paa_https()
    adresse = del_tjenesten(vertsnavn(s), port)
    prov_adressen(adresse)
    print("Søketjenesten svarer gjennom Tailscale. Bare enhetene i nettet ditt når den.", flush=True)
    if not svar or svar["antall"] < svar.get("skal", 0):
        print("Søkeindeksen lages i bakgrunnen nå. Søket finner mer og mer til den er ferdig.", flush=True)
    vis(innhold(adresse, nokkel))
