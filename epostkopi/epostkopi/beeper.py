"""Leser meldingene fra Beeper Desktop på maskinen. Bare lesing: klienten kan bare sende GET, og bare til adressene i STIER.
Å merke som lest, sende, reagere og arkivere er egne kall (POST, PATCH, DELETE) i Beepers API og finnes ikke her.

Hver samtale blas bakover til Beeper sier at det ikke er mer («bunn»), eller til Beeper sier at det finnes mer uten å gi det
(«stoppet»). Etterpå leses bare det nye. Plassen huskes etter hver side, så hentingen kan avbrytes når som helst.
Alt her er antall, tider og koder i loggen: aldri navn, tekst eller numre.
"""
import json
import random
import re
import socket
import sqlite3
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime
from pathlib import Path

from . import felles, hemmelig, vakt
from .felles import Feil
from .meldinger import DOGN, SAMME_TID, Meldinger

STIER = re.compile(r"/v1/(info|chats|chats/search|chats/[^/?#]+|chats/[^/?#]+/messages|chats/[^/?#]+/messages/[^/?#]+)")
MINSTE_VERSJON = (4, 2, 808)    # eldre Beeper sier ikke fra om meldinger som er slettet eller satt til å forsvinne
LOKALE = re.compile(r"signal|imessage|beeper|matrix", re.I)   # alt er overført fra før; de andre kan be nettverket om mer
VENT_PAA_ELDRE = (3, 10, 30)
NYTT_HVERT = 600
MELD_HVERT = 6 * 3600
MAC_STILLE = 14 * DOGN      # så lenge kan Mac-en være borte før vakta sier fra
SIDER_PER_BIT = 40


class IkkeGyldig(Exception):
    """Beeper forsto ikke spørsmålet (400). Trolig en lagret plass fra før Beeper startet på nytt."""


class _IngenVideresending(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *_):
        return None


class Beeper:
    def __init__(self, adresse, token, logg=lambda _: None):
        u = urllib.parse.urlsplit(adresse)
        lokal = u.scheme == "http" and u.hostname in ("localhost", "127.0.0.1")
        if not (lokal or u.scheme == "https" and (u.hostname or "").endswith(".ts.net")) or u.username or u.path.strip("/"):
            raise Feil("feil", "Adressen til Beeper må være på maskinen selv eller en https-adresse i Tailscale")
        if not token:
            raise Feil("logg-inn", "Mangler nøkkelen til Beeper")
        self.adresse, self._token, self.logg = adresse.rstrip("/"), token, logg
        self._vert = u.netloc
        if u.hostname == "localhost":       # Windows bruker to sekunder på å gi opp feil adresse, hver gang: finn den riktige én gang
            for ip, i_adressen in (("127.0.0.1", "127.0.0.1"), ("::1", "[::1]")):
                try:
                    socket.create_connection((ip, u.port or 80), 3).close()
                    self.adresse = f"http://{i_adressen}:{u.port or 80}"
                    break
                except OSError:
                    pass
        # Uten proxy og uten videresending: nøkkelen går bare til Beeper
        self._apner = urllib.request.build_opener(urllib.request.ProxyHandler({}), _IngenVideresending)

    def hent(self, sti, **felt):
        """Svaret som JSON. None = finnes ikke (404)."""
        if not STIER.fullmatch(sti):
            raise RuntimeError("Ikke en adresse kopien har lov til å lese")
        q = urllib.parse.urlencode({k: v for k, v in felt.items() if v is not None})
        r = urllib.request.Request(self.adresse + sti + ("?" + q if q else ""), headers={"Authorization": "Bearer " + self._token, "Host": self._vert}, method="GET")
        for forsok in range(5):
            try:
                with self._apner.open(r, timeout=60) as s:
                    return felles.rens(json.loads(s.read()))
            except urllib.error.HTTPError as e:
                e.close()
                if e.code == 404:
                    return None
                if e.code in (401, 403):
                    raise Feil("logg-inn", "Beeper godtar ikke nøkkelen")
                if e.code == 400:
                    raise IkkeGyldig
                if e.code in (502, 504) and forsok >= 1:       # Tailscale på Mac-en svarer, men Beeper der er lukket
                    raise Feil("beeper-av", f"Beeper svarer ikke ({e.code}). Er Beeper åpen?")
                if e.code != 429 and e.code < 500 or e.code == 500 and forsok >= 2:
                    raise Feil("server", f"Beeper svarte {e.code}")
                try:
                    vent = float(e.headers.get("Retry-After") or 0)
                except ValueError:
                    vent = 0
                time.sleep(min(300, max(vent, 5 * 3 ** forsok)))
            except (OSError, ValueError) as e:
                if forsok >= 1:
                    raise Feil("beeper-av", f"Beeper svarer ikke ({type(e).__name__}). Er Beeper åpen?")
                time.sleep(3)
        raise Feil("server", "Beeper ba oss vente flere ganger. Prøver igjen senere")

    def krev_versjon(self):
        d = self.hent("/v1/info") or {}
        v = tuple(int(x) for x in re.findall(r"\d+", str((d.get("app") or {}).get("version", "")))[:3])
        if v < MINSTE_VERSJON:
            raise Feil("gammel-beeper", "Beeper må oppdateres: denne utgaven sier ikke fra om meldinger som skal forsvinne")

    def samtale(self, cid):
        return self.hent(f"/v1/chats/{urllib.parse.quote(cid, safe='')}", maxParticipantCount=0)

    def meldinger(self, cid, plass=None):
        return self.hent(f"/v1/chats/{urllib.parse.quote(cid, safe='')}/messages", cursor=plass, direction="before" if plass else None)

    def er_slettet(self, cid, mid, tid):
        """Om Beeper sier at avsenderen har slettet meldingen. Finnes den bare ikke (404), har Beeper mistet den: det er ikke det samme."""
        d = self.hent(f"/v1/chats/{urllib.parse.quote(cid, safe='')}/messages/{urllib.parse.quote(mid, safe='')}")
        return bool(d and d.get("isDeleted")) and (not ms(d.get("timestamp")) or abs(ms(d["timestamp"]) - tid) <= SAMME_TID)


def ms(tid):
    try:
        return int(datetime.fromisoformat(tid).timestamp() * 1000)
    except (TypeError, ValueError):
        return 0


def _plass(side):
    return side.get("oldestCursor") or side.get("cursor")


def _gjelder_samtalen(e):
    """Feil som kan skyldes én samtale. Nøkkelen, disken, databasen og en Beeper som ikke svarer, gjelder alt."""
    if isinstance(e, Feil):
        return e.kode == "server"
    return not isinstance(e, OSError) and type(e) not in (sqlite3.OperationalError, sqlite3.DatabaseError)


FEIL_PAA_RAD = 3


class Kilde:
    """Én Beeper (den på PC-en, eventuelt også den på Mac-en) og kopien av den."""

    def __init__(self, oppsett, k, lager, klient, logg):
        self.navn, self.lager, self.b, self.logg = k["navn"], lager, klient, logg
        self.bare = [n.lower() for n in k.get("bareNettverk") or []]
        d = oppsett.meldinger
        self.pause, self.forsiktig = float(d.get("pauseSek", 0.5)), float(d.get("forsiktigPauseSek", 4))
        self.per_dogn = int(d.get("forsiktigSiderPerDogn", 3000))
        self.sist_nytt, self.hull = 0, 0
        self.nye = self.fjernet = self.feil_paa_rad = 0

    def _hopp_over(self, s, e):
        """Én samtale med feil skal aldri stoppe de andre. Er det flere på rad, er det trolig Beeper selv: da stopper runden."""
        if isinstance(e, Feil) and e.kode == "beeper-av":
            self.b.hent("/v1/info")     # svarer Beeper ellers, er det bare denne samtalen. Hvis ikke, stopper det her
        elif not _gjelder_samtalen(e):
            raise e
        self.lager.db.rollback()
        if s:
            self.lager.utsett(s["id"])
        self.feil_paa_rad += 1
        self.logg(f"Meldinger: hoppet over en samtale, prøver den igjen senere ({e.kode if isinstance(e, Feil) else type(e).__name__}, {felles.sted(e)})")
        if self.feil_paa_rad >= FEIL_PAA_RAD:
            raise e

    def _gikk_bra(self, s):
        self.feil_paa_rad = 0
        if s["feil"]:
            self.lager.sett(s, feil=0)

    # ---- fart ----
    def _side(self, s, plass=None):
        """Én side med meldinger, i rolig fart. Nettverk der Beeper kan måtte spørre mobilen eller Meta, får lengre pauser."""
        lokal = bool(LOKALE.search(s["nettverk"] or ""))
        time.sleep((self.pause if lokal else self.forsiktig) * random.uniform(0.7, 1.3))
        if not lokal:
            self.lager.sett_info(self._teller(), self._brukt() + 1)
        return self.b.meldinger(s["chat_id"], plass)

    def _teller(self):
        return f"sider/{self.navn}/{datetime.now():%Y-%m-%d}"

    def _brukt(self):
        return int(self.lager.info(self._teller()) or 0)

    # ---- samtalene ----
    def _registrer(self, chat):
        """Lagrer navn og nettverk. None: samtalen skal ikke leses (samlesamtaler har ingen egne meldinger)."""
        nettverk = str(chat.get("network") or chat.get("accountID") or "ukjent")
        if not chat.get("id") or chat.get("merge") or self.bare and not any(n in nettverk.lower() for n in self.bare):
            return None
        return self.lager.samtale(self.navn, str(chat["id"]), str(chat.get("accountID") or ""), nettverk, chat.get("title") or "",
                                  chat.get("type") == "group", ms(chat.get("lastActivity") or chat.get("timestamp")))

    def nytt(self):
        """Samtaler med aktivitet siden sist. Én gang i døgnet leses hele lista, også arkiverte: da tas også det som kom sent inn i Beeper,
        med et tidspunkt fra før forrige runde (PC-en hadde vært av). Derfor sammenlignes det med samtalen selv, ikke med klokka."""
        start = int(time.time() * 1000)
        siden = int(self.lager.info("nytt/" + self.navn) or 0)
        self.hull = self._hull(start, siden)
        hel = start - int(self.lager.info("liste/" + self.navn) or 0) > DOGN
        plass, sett = None, set()
        while True:
            d = self.b.hent("/v1/chats", cursor=plass, direction="before" if plass else None) or {}
            ferdig = False
            for chat in d.get("items") or []:
                aktiv = ms(chat.get("lastActivity") or chat.get("timestamp"))
                if not hel and aktiv and aktiv <= siden:
                    ferdig = True
                    break
                s = None
                try:
                    s = self._registrer(chat)
                    if s and s["id"] not in sett:
                        sett.add(s["id"])
                        if s["tilstand"] != "venter" and (aktiv > s["lest_til"] or s["sett_om"] < start - DOGN and aktiv > min(start - 4 * DOGN, self.hull)):
                            self._les_nytt(s)
                            self.lager.sett(s, lest_til=max(aktiv, s["lest_til"]))
                            self.feil_paa_rad = 0       # «feil» nullstilles først når hele samtalen er lest på nytt: det nye kan mangle
                except Exception as e:
                    self._hopp_over(s, e)
            ny = _plass(d)
            if ferdig or not d.get("hasMore") or not ny or ny == plass:
                break
            plass = ny
        if hel:
            for boks in ("archive", "low-priority"):    # i tilfelle den vanlige lista ikke har dem med
                plass = None
                while True:
                    try:
                        d = self.b.hent("/v1/chats/search", inbox=boks, cursor=plass, direction="before" if plass else None) or {}
                    except IkkeGyldig:
                        break
                    for chat in d.get("items") or []:
                        self._registrer(chat)
                    ny = _plass(d)
                    if not d.get("hasMore") or not ny or ny == plass:
                        break
                    plass = ny
            self.lager.sett_info("liste/" + self.navn, start)
        self.lager.sett_info("nytt/" + self.navn, start - 120_000)      # litt overlapp; samme melding lagres aldri to ganger
        self.lager.skriv_filer()
        self.sist_nytt = time.monotonic()

    def _hull(self, start, siden):
        """Har kopien stått stille i over et halvt døgn, kan Beeper få inn det som mangler etter tur, det nyeste først. I tre dager etterpå ses
        samtalene derfor over helt tilbake til den stoppet. Svarer med tidspunktet, eller nå."""
        # Hver pause for seg: MacBooken er av hver natt, og med én felles start ville det blitt mer å lese for hver dag
        alle = [h for h in json.loads(self.lager.info("pauser/" + self.navn) or "[]") if h[1] >= start and h[0] != siden]
        if siden and start - siden > DOGN // 2:
            alle.append([siden, start + 3 * DOGN])
        self.lager.sett_info("pauser/" + self.navn, json.dumps(alle))
        return min((h[0] for h in alle), default=start)

    def _frisk(self, s):
        """Spør om samtalen rett før den leses: finnes den, og skal meldingene i den forsvinne? Svarer med antall uleste, eller None."""
        naa = int(time.time() * 1000)
        chat = self.b.samtale(s["chat_id"])
        if chat is None:
            self.lager.sett(s, tilstand="borte", neste_full=naa + 30 * DOGN)
            return None
        self.fjernet += self.lager.forsvinner(s, int(chat.get("messageExpirySeconds") or 0) > 0, naa)
        if self.lager.alt_er_skjult(s):
            self.lager.sett(s, tilstand="forsvinner", plass=None, neste_full=naa + DOGN)
            return None
        return chat

    def _les_nytt(self, s):
        if not self._frisk(s):
            return
        naa = int(time.time() * 1000)
        stopp = s["nyeste"] or int(self.lager.info("nytt/" + self.navn) or 0)
        if s["sett_om"] < naa - DOGN:       # en gang i døgnet: tre dager til, for det som er endret eller slettet i ettertid
            stopp, s["sett_om"] = min(stopp, naa - 3 * DOGN, self.hull), naa
        plass, sider, over = None, [], None
        for _ in range(500):
            d = self._side(s, plass)
            if d is None:
                return
            poster = d.get("items") or []
            sider.append((poster, over))
            over = min((ms(p.get("timestamp")) for p in poster), default=over)
            ny = _plass(d)
            if not d.get("hasMore") or not poster or over <= stopp or not ny or ny == plass:
                break
            plass = ny
        else:       # uvanlig mye nytt: les samtalen fra toppen igjen i ro
            self.lager.sett(s, tilstand="venter", plass=None, neste_full=0)
            return
        # Eldste først: stopper det midt i, mangler bare det nyeste, og neste runde tar det
        for poster, over in reversed(sider):
            self._ta_inn(s, poster, over)
        self.lager.sett(s, sett_om=s["sett_om"])

    def _ta_inn(self, s, poster, over):
        rene = [(ms(p.get("timestamp")), p) for p in poster if p.get("id") and ms(p.get("timestamp"))]
        nye, fjernet = self.lager.ta_inn(s, rene)
        self.nye += nye
        self.fjernet += fjernet + self._borte(s, rene, over)

    def _borte(self, s, rene, over):
        """Meldinger i kopien som burde stått på denne siden, men ikke gjør det. De slås opp hver for seg, og teksten fjernes bare når Beeper sier at
        avsenderen har slettet meldingen. Kjenner Beeper den ikke, beholdes den.
        Mangler mye på en gang, er det Beeper som har mistet historikk, ikke avsendere som har slettet: da røres ingenting."""
        if not rene:
            return 0
        fra, til = min(t for t, _ in rene), over or max(t for t, _ in rene)
        mangler, i_alt = self.lager.mangler(s, fra, til, {str(p["id"]) for _, p in rene})
        if len(mangler) > 10 and len(mangler) * 2 > i_alt:
            self.logg(f"Meldinger: {len(mangler)} av {i_alt} finnes ikke lenger i Beeper i en del av en samtale. Kopien beholder dem")
            return 0
        n = 0
        for rad, mid, tid in mangler:
            time.sleep(self.pause)
            if self.b.er_slettet(s["chat_id"], mid, tid):
                n += self.lager.fjern(s, rad)
        return n

    # ---- bakover ----
    def bakover(self):
        """En bit av den neste samtalen som ikke er lest helt bakover. False når det ikke er mer å gjøre nå."""
        s = self.lager.neste(self.navn, LOKALE if self._brukt() >= self.per_dogn else None)
        if not s:
            return False
        try:
            self._bit(s)
            self._gikk_bra(s)
        except Exception as e:
            self._hopp_over(s, e)
        self.lager.skriv_filer()
        return True

    def _bit(self, s):
        chat = self._frisk(s)
        if not chat:
            return
        plass, over, tom, forst = s["plass"], None, 0, True
        for _ in range(SIDER_PER_BIT):
            try:
                d = self._side(s, plass)
            except IkkeGyldig:
                if plass is None:
                    raise Feil("server", "Beeper forsto ikke spørsmålet om en samtale")
                plass, over = None, None      # den lagrede plassen gjelder ikke lenger: fra toppen igjen
                self.lager.sett(s, plass=None)
                continue
            if d is None:
                self.lager.sett(s, tilstand="borte", plass=None, neste_full=int(time.time() * 1000) + 30 * DOGN)
                return
            poster = d.get("items") or []
            self._ta_inn(s, poster, over)
            over = min((ms(p.get("timestamp")) for p in poster), default=over)
            if forst:
                if s["plass"] is None and plass is None:       # lest fra toppen
                    self.lager.sett(s, lest_til=max(s["lest_til"], ms(chat.get("lastActivity"))))
                self._sjekk_ulest(s, chat)
                forst = False
            ny = _plass(d)
            if not d.get("hasMore"):
                self._ferdig(s, "bunn")
                break
            if not poster or not ny or ny == plass:      # Beeper sier det finnes mer: gi den tid til å hente det
                if tom == len(VENT_PAA_ELDRE):
                    self._ferdig(s, "stoppet")
                    break
                time.sleep(VENT_PAA_ELDRE[tom])
                tom += 1
                continue
            tom, plass = 0, ny
            self.lager.sett(s, tilstand="pagar", plass=plass)

    def _ferdig(self, s, tilstand):
        """Leses helt gjennom igjen etter 3, 10 og så hver 30. dag: Beeper kan ha fått inn mer, og gamle meldinger kan være slettet."""
        runder = s["runder"] + 1
        self.lager.sett(s, tilstand=tilstand, plass=None, runder=runder, sett_om=int(time.time() * 1000),
                        neste_full=int(time.time() * 1000) + {1: 3, 2: 10}.get(runder, 30) * DOGN)

    def _sjekk_ulest(self, s, foer):
        """Dokumentasjonen sier at å merke som lest er et eget kall. Dette kontrollerer at det stemmer: blir samtaler lest av at
        kopien leser dem, stopper den for godt."""
        if not foer.get("unreadCount") or int(self.lager.info("ulest-ok") or 0) >= 5:
            return
        etter = self.b.samtale(s["chat_id"]) or {}
        lest = etter.get("unreadCount") == 0 and etter.get("lastReadMessageSortKey") != foer.get("lastReadMessageSortKey")
        navn = "ulest-feil" if lest else "ulest-ok"
        self.lager.sett_info(navn, int(self.lager.info(navn) or 0) + 1)
        _krev_ulest(self.lager)


def _krev_ulest(lager):
    if int(lager.info("ulest-feil") or 0) >= 2:
        raise Feil("lest", "To samtaler ble merket som lest mens kopien leste dem. Stoppet. Si fra til Claude")


def nokkel(oppsett, k):
    """Nøkkelen til Beeper. «lytter»: den Beeper-lytteren alt har på PC-en. Den leses der den ligger og kopieres ikke."""
    if k.get("nokkel") == "lytter":
        fil = Path.home() / "beeper-lytter" / "token.dpapi"
        if felles.WINDOWS and fil.exists():
            return hemmelig.les_powershell(fil)
        return None
    return hemmelig.Nokler(oppsett.nokkelmappe).les("beeper-" + k["navn"])


def hent(oppsett, logg):
    """Nytt fra alle kildene først, så bakover i samtalene, med nytt innimellom. Går til det ikke er mer å hente nå."""
    felles.lav_prioritet()
    kilder = oppsett.meldinger.get("kilder") or []
    if not kilder:
        raise Feil("feil", "Meldinger er ikke satt opp i oppsett.json")
    nokler = hemmelig.Nokler(oppsett.nokkelmappe)
    with felles.EnOmGangen(oppsett.loggmappe / "meldinger.las"):
        try:
            lager = Meldinger(oppsett.datamappe, oppsett.minste_ledig_gb)
        except (sqlite3.Error, OSError) as e:       # det går uten skjerm: ellers ville ingen fått vite det
            logg(f"Meldinger: fikk ikke åpnet kopien ({type(e).__name__}, {felles.sted(e)})")
            if oppsett.vakt:
                vakt.meld_meldinger(oppsett, nokler, {"kode": "disk"})
            return 1
        kode, aktive, start, macfeil = "ok", [], time.monotonic(), 0
        try:
            valgfri = {k["navn"] for k in kilder if k.get("valgfri")}       # Mac-en er ofte av: det er ikke en feil

            def feil(k, e):
                nonlocal kode, macfeil
                if k in valgfri:
                    macfeil = {"logg-inn": 1, "gammel-beeper": 2}.get(e.kode if isinstance(e, Feil) else "", 3 if _stille_lenge(lager, k) else 0)
                else:
                    kode = e.kode if isinstance(e, Feil) else "feil"
                lager.db.rollback()
                logg(f"Meldinger, {k}: " + (str(e) if isinstance(e, Feil) else f"uventet feil ({type(e).__name__}, {felles.sted(e)})"))
            try:
                _krev_ulest(lager)
                lager.sjekk_plass()
                for k in kilder:
                    try:
                        b = Beeper(k["adresse"], nokkel(oppsett, k), logg)
                        b.krev_versjon()
                        kilde = Kilde(oppsett, k, lager, b, logg)
                        kilde.nytt()
                        aktive.append(kilde)
                    except Exception as e:      # den ene skal aldri stoppe den andre
                        feil(k["navn"], e)
            except Feil as e:
                feil("alle", e)
            alle = list(aktive)
            _meld(oppsett, nokler, lager, kode, macfeil, alle, logg)
            while aktive:
                for k in list(aktive):
                    try:
                        lager.sjekk_plass()
                        if time.monotonic() - k.sist_nytt > NYTT_HVERT:
                            k.nytt()
                            _meld(oppsett, nokler, lager, kode, macfeil, alle, logg)
                        if not k.bakover():
                            aktive.remove(k)
                    except Exception as e:
                        feil(k.navn, e)
                        aktive.remove(k)
            if not lager.avslutt(any(k.fjernet for k in alle)):
                logg("Meldinger: fikk ikke skrevet reserven av databasen")
                kode = "disk" if kode == "ok" else kode
            if lager.reddet:
                logg("Meldinger: databasen var borte eller ødelagt. Den er laget på nytt av reserven og tekstfilene")
            _meld(oppsett, nokler, lager, kode, macfeil, alle, logg)
            t = lager.tall()
            nye, fjernet = sum(k.nye for k in alle), sum(k.fjernet for k in alle)
            if nye or fjernet or kode != "ok":
                logg(f"Meldinger: {kode}. {nye} nye, {fjernet} fjernet, {t['meldinger']} i kopien fra {t['samtaler']} samtaler "
                     f"({t['venter']} gjenstår bakover) ({time.monotonic() - start:.0f} s)")
        finally:
            lager.lukk()
    return 0 if kode == "ok" else 1


def _stille_lenge(lager, navn):
    naa = int(time.time() * 1000)
    if not lager.info("forst/" + navn):
        lager.sett_info("forst/" + navn, naa)
    return naa - int(lager.info("nytt/" + navn) or lager.info("forst/" + navn)) > MAC_STILLE


def _meld(oppsett, nokler, lager, kode, macfeil, kilder, logg):
    """Til vakta: høyst hver sjette time, og når koden endrer seg."""
    if not oppsett.vakt:
        return
    tall = lager.tall()
    if kode == "ok" and tall["utsatt"]:     # samtaler som ikke lar seg lese: vakta sier fra hvis det varer
        kode = "delvis"
    forrige = (lager.info("meldt") or "0/").split("/")
    merke = f"{kode}/{macfeil}"
    if "/".join(forrige[1:]) == merke and time.time() - int(forrige[0]) < MELD_HVERT:
        return
    if vakt.meld_meldinger(oppsett, nokler, {"kode": kode, "macfeil": macfeil, **tall, "nye": sum(k.nye for k in kilder), "fjernet": sum(k.fjernet for k in kilder)}):
        lager.sett_info("meldt", f"{int(time.time())}/{merke}")
    else:
        logg("Meldinger: fikk ikke meldt fra til vakta")
