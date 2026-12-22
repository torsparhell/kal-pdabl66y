"""Gmail gjennom Googles eget API, med tilgangen gmail.readonly: Google selv nekter programmet å endre, merke,
sende eller slette. (IMAP hos Google finnes bare med full tilgang, derfor ikke IMAP her.)"""
import base64
import hashlib
import http.client
import http.server
import json
import random
import secrets
import time
import urllib.error
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor

from . import lenke
from .felles import Feil

LESE = "https://www.googleapis.com/auth/gmail.readonly"
API = "https://gmail.googleapis.com/gmail/v1/users/me/"
INNLOGGING = "https://accounts.google.com/o/oauth2/v2/auth"
NOKKEL = "https://oauth2.googleapis.com/token"
# Etiketter som bare er Gmails egen sortering
HOPP_OVER = ("UNREAD", "CHAT", "IMPORTANT")


def klient(oppsett, nokler):
    """Google-klienten. Standard er den Apple-appene bruker: den har ingen hemmelighet. Er en egen skrivebordsklient lagt inn
    (kommandoen «google-klient»), brukes den."""
    egen = nokler.les("google-klient")
    return json.loads(egen) if egen else {"id": oppsett.data["googleKlient"]}


class IngenOmvei(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *_):
        return None


_apner = urllib.request.build_opener(IngenOmvei)


def _json(adresse, felter=None, hode=None):
    data = urllib.parse.urlencode(felter).encode() if felter is not None else None
    with _apner.open(urllib.request.Request(adresse, data=data, headers=hode or {}), timeout=120) as r:
        return json.loads(r.read())


def _med_klient(kl, **felt):
    return felt | {"client_id": kl["id"]} | ({"client_secret": kl["hemmelighet"]} if kl.get("hemmelighet") else {})


class Gmail:
    """GET mot Gmail. Klassen har med vilje ingen måte å sende noe annet enn GET på."""

    def __init__(self, fornyer, kl, api=API, nokkel=NOKKEL):
        self.fornyer, self.kl, self.api, self.nokkel = fornyer, kl, api, nokkel
        self.tilgang, self.utloper = None, 0

    def forny(self):
        try:
            s = _json(self.nokkel, _med_klient(self.kl, refresh_token=self.fornyer, grant_type="refresh_token"))
        except urllib.error.HTTPError as e:
            if e.code in (400, 401):
                raise Feil("logg-inn", "Google-innloggingen gjelder ikke lenger")
            raise Feil("server", f"Google svarte {e.code} på innloggingen")
        except (OSError, http.client.HTTPException) as e:
            raise Feil("nett", f"Fikk ikke kontakt med Google ({type(e).__name__})")
        self.tilgang, self.utloper = s["access_token"], time.time() + int(s.get("expires_in", 3600)) - 120

    def hent(self, sti, **felt):
        adresse = self.api + sti + ("?" + urllib.parse.urlencode(felt, doseq=True) if felt else "")
        for forsok in range(8):
            try:
                return _json(adresse, hode={"Authorization": "Bearer " + self.tilgang})
            except urllib.error.HTTPError as e:
                kropp = e.read(5000).decode("utf-8", "replace")
                if e.code == 404:
                    return None
                if e.code == 401 and forsok < 2:
                    self.forny()
                    continue
                if e.code == 403 and "ateLimit" not in kropp and "quota" not in kropp.lower():
                    raise Feil("logg-inn", "Google ga ikke lesetilgang til e-posten")
                if e.code not in (403, 429, 500, 502, 503, 504):
                    raise Feil("server", f"Gmail svarte {e.code}")
                sist = Feil("server", f"Gmail svarte {e.code} mange ganger. Fortsetter der den slapp neste gang")
            except (OSError, http.client.HTTPException, ValueError) as e:
                sist = Feil("nett", f"Mistet kontakten med Gmail ({type(e).__name__}). Fortsetter der den slapp neste gang")
            time.sleep(min(60, 2 ** forsok) * (0.5 + random.random() / 2) * self.kl.get("ventefaktor", 1))
        raise sist

    def alle_id(self, etikett=None):
        ut, side = set(), None
        while True:
            felt = {"maxResults": 500, "includeSpamTrash": "true"}
            if etikett:
                felt["labelIds"] = etikett
            if side:
                felt["pageToken"] = side
            s = self.hent("messages", **felt)
            if s is None:      # etiketten ble slettet i mellomtiden
                return ut
            ut.update(m["id"] for m in s.get("messages") or [])
            side = s.get("nextPageToken")
            if not side:
                return ut


def hent(konto, fornyer, lager, logg, brems, kl, samtidige=3):
    navn = konto["navn"]
    if not fornyer:
        raise Feil("logg-inn", "Kontoen er ikke logget inn hos Google")
    if konto.get("proveserver"):      # bare til testene, og bare på samme maskin
        base = f"http://127.0.0.1:{int(konto['proveserver'])}/"
        g = Gmail(fornyer, kl | {"ventefaktor": 0.01}, base, base + "token")
    else:
        g = Gmail(fornyer, kl)
    g.forny()
    alle = g.alle_id()
    har = lager.har(navn, "*")
    vil = sorted(alle - har, reverse=True)      # nyeste først
    slettet, nye = set(), 0
    if len(vil) > 1000:
        logg(f"{navn}: {len(vil)} e-poster skal hentes. Den første gangen tar det timer")

    def en(i):
        if time.time() > g.utloper:
            g.forny()
        return i, g.hent("messages/" + urllib.parse.quote(i), format="raw")

    with ThreadPoolExecutor(samtidige) as pool:
        for start in range(0, len(vil), 30):     # små bunter: lite minne, og lite å gjøre om igjen
            lager.sjekk_plass()
            vekt = 0
            try:
                for i, m in pool.map(en, vil[start:start + 30]):
                    if m is None:
                        slettet.add(i)
                        continue
                    raa = base64.urlsafe_b64decode(m["raw"] + "==")
                    vekt += len(raa)
                    nye += lager.legg_inn(navn, raa, int(m.get("internalDate", 0)) / 1000, [("*", i)])
            finally:
                lager.db.commit()
            brems.brukt(vekt)
            if start and start % 3000 == 0:
                logg(f"{navn}: {start} av {len(vil)} hentet")
    alle -= slettet
    lager.oppdater_borte(navn, "*", alle)
    etiketter = {}
    for e in (g.hent("labels") or {}).get("labels") or []:
        if e["id"] not in HOPP_OVER and not e["id"].startswith("CATEGORY_"):
            etiketter[e["name"]] = g.alle_id(e["id"])
    lager.sett_etiketter(navn, "*", etiketter)
    return len(alle), len(alle - lager.har(navn, "*")), nye


# ---- Innlogging i nettleseren ----

def logg_inn(adresse, apne, kl, port=0, ventetid=600, adresser=(INNLOGGING, NOKKEL, API), mottak=None):
    """Åpner Googles side, tar imot svaret på 127.0.0.1 og gir den varige lesenøkkelen. Passordet er aldri innom her.
    mottak(port): for klienten uten hemmelighet, der svaret kommer som en lenke (lenke.py) og ikke rett til porten."""
    hemmelig, tilstand = secrets.token_urlsafe(48), secrets.token_urlsafe(24)
    svar = {}

    class Mottak(http.server.BaseHTTPRequestHandler):
        def do_GET(self):
            q = dict(urllib.parse.parse_qsl(urllib.parse.urlsplit(self.path).query))
            riktig = secrets.compare_digest(q.get("state", ""), tilstand)
            if riktig:
                svar.update(q)
            tekst = ("Google har svart. Lukk denne fanen og gå tilbake til vinduet du kom fra."
                     if riktig else "Denne siden hører til innloggingen av e-postkopien.")
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.end_headers()
            self.wfile.write(f"<!doctype html><meta charset=utf-8><title>E-postkopi</title><p style='font:18px sans-serif'>{tekst}".encode())

        def log_message(self, *_):
            pass

    with http.server.HTTPServer(("127.0.0.1", port), Mottak) as s:
        s.timeout = 1
        retur = f"http://127.0.0.1:{s.server_port}/"
        if mottak:
            mottak(s.server_port)
            retur = lenke.navn(kl["id"]) + ":/oauthredirect"
        # Ingen include_granted_scopes: da kunne nøkkelen fått med den fulle tilgangen Brev har fra før
        apne(adresser[0] + "?" + urllib.parse.urlencode({
            "client_id": kl["id"], "redirect_uri": retur, "response_type": "code", "scope": LESE, "state": tilstand,
            "code_challenge": base64.urlsafe_b64encode(hashlib.sha256(hemmelig.encode()).digest()).rstrip(b"=").decode(),
            "code_challenge_method": "S256", "access_type": "offline", "prompt": "consent", "login_hint": adresse}))
        slutt = time.monotonic() + ventetid
        while not svar and time.monotonic() < slutt:
            s.handle_request()
    if "code" not in svar:
        raise Feil("logg-inn", "Innloggingen hos Google ble ikke fullført")
    try:
        n = _json(adresser[1], _med_klient(kl, code=svar["code"], code_verifier=hemmelig, grant_type="authorization_code", redirect_uri=retur))
    except urllib.error.HTTPError as e:
        raise Feil("logg-inn", f"Google godtok ikke innloggingen ({e.code})")
    except OSError as e:
        raise Feil("nett", f"Fikk ikke kontakt med Google ({type(e).__name__})")
    if set(n.get("scope", "").split()) != {LESE} or not n.get("refresh_token"):
        raise Feil("logg-inn", "Google ga ikke akkurat lesetilgang. Krysset du av for å lese e-posten? Ingenting er lagret")
    g = Gmail(n["refresh_token"], kl, adresser[2], adresser[1])
    g.tilgang, g.utloper = n["access_token"], time.time() + 3000
    profil = g.hent("profile") or {}
    if profil.get("emailAddress", "").lower() != adresse.lower():
        raise Feil("logg-inn", f"Du logget inn med en annen konto enn {adresse}. Ingenting er lagret. Prøv igjen og velg {adresse}")
    return n["refresh_token"]
