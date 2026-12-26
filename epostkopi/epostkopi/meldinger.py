"""Kopien av meldingene, og søket i dem.

data/meldinger/meldinger.sqlite                      alt, med søkeindeks
data/meldinger/<kilde>/<samtale>/<år>.jsonl           det samme som tekstfiler, én melding per linje, lesbart uten programmet
data/meldinger/oversikt.csv                          hvilken samtale som er hvilken mappe, og hvor langt tilbake den går

Er en melding slettet av avsenderen eller i en periode der samtalen er satt til å forsvinne, fjernes teksten begge steder.
"""
import csv
import hashlib
import json
import os
import re
import shutil
import sqlite3
import time
from datetime import datetime, timezone
from pathlib import Path

from .felles import Feil, taalmodig
from .indeks import finn_ord, ledd, normaliser, utdrag
from .tekst import fra_html

DOGN = 86_400_000
UTGAVE = "2"      # 2 (25.12.2026): html uten </head> leses riktig
GAMMEL = "gammel:"      # foran ID-en til en melding fra før Beeper begynte å nummerere på nytt
SAMME_TID = 60_000     # så mye kan tidspunktet på en og samme melding avvike
SKJEMA = """
create table if not exists info (id text primary key, verdi text) without rowid;
create table if not exists samtale (
  id integer primary key, kilde text not null, chat_id text not null, konto text, nettverk text, navn text, gruppe integer not null default 0,
  aktiv integer not null default 0, nyeste integer,
  tilstand text not null default 'venter',   -- venter, pagar, bunn, stoppet, forsvinner, borte
  plass text, neste_full integer not null default 0, runder integer not null default 0, sett_om integer not null default 0,
  av_sist integer, skjult text not null default '[]',     -- når meldinger sist IKKE var satt til å forsvinne, og periodene de var det
  unique (kilde, chat_id));
-- rad er tidspunktet, så «nyeste først» er gratis. slettet: teksten er fjernet, bare ID-en huskes så den ikke kommer tilbake
create table if not exists melding (
  rad integer primary key, samtale integer not null references samtale, mid text not null, tid integer not null, type text,
  fra text, fra_meg integer not null default 0, tekst text, vedlegg text, svar_paa text, redigert integer, hentet integer not null, slettet integer,
  unique (samtale, mid));
create index if not exists melding_tid on melding (samtale, tid);
create table if not exists skitten (samtale integer, aar integer, primary key (samtale, aar)) without rowid;
"""
INDEKS = """create virtual table if not exists sok using fts5 (tekst, vedlegg, fra, navn, content='', prefix='3', tokenize="unicode61 remove_diacritics 0")"""
MERKER = re.compile(r"</?(?:a|b|i|u|em|strong|del|s|br|p|div|span|code|pre|blockquote|ul|ol|li|h[1-6]|mx-reply)(?:\s[^>]*)?/?>", re.I)
SLAG = {"img": "Bilde", "video": "Video", "audio": "Lyd"}


def _luft(s):
    return " ".join((s or "").replace("\0", " ").split())


def ren(tekst):
    """Vanlig tekst. Beeper kan gi formatert tekst; da tas merkene bort, men «a < b» står."""
    return fra_html(tekst) if tekst and MERKER.search(tekst) else tekst or ""


def vedlegg_av(p):
    """[{navn, type, tekst}] – filnavn, avskrift av talemeldinger og tittelen på lenker. Selve filene hentes ikke."""
    ut = []
    for a in p.get("attachments") or []:
        slag = "Talemelding" if a.get("isVoiceNote") else "Klistremerke" if a.get("isSticker") else SLAG.get(a.get("type"), "Fil")
        d = {"type": slag, "navn": _luft(a.get("fileName"))[:200] or None}
        avskrift = _luft((a.get("transcription") or {}).get("transcription"))
        ut.append(d | ({"tekst": avskrift} if avskrift else {}))
    for l in p.get("links") or []:
        ut.append({"type": "Lenke", "navn": _luft(l.get("title"))[:300] or None, "adresse": str(l.get("originalURL") or l.get("url") or "")[:1000]})
    return ut


class Meldinger:
    def __init__(self, datamappe, minste_ledig_gb=0):
        self.mappe = Path(datamappe) / "meldinger"
        self.mappe.mkdir(parents=True, exist_ok=True)
        self.minste = minste_ledig_gb * 1e9
        self.fil, self.reserve, self.reddet = self.mappe / "meldinger.sqlite", self.mappe / "meldinger-forrige.sqlite", False
        ny = not self.fil.exists()
        if ny and self.reserve.exists():
            self._fra_reserven()
        try:
            self._apne()
        except sqlite3.DatabaseError as e:
            if type(e) is not sqlite3.DatabaseError and "malformed" not in str(e):      # låst eller ingen tilgang: ikke ødelagt
                raise
            self._legg_til_side()
            self._fra_reserven()
            try:
                self._apne()
            except sqlite3.DatabaseError:       # reserven også
                self._legg_til_side()
                self._apne()
            ny = True
        if ny:
            # Databasen var borte eller ødelagt. Tekstfilene har alt som var med: de leses inn igjen før noen av dem skrives på nytt
            self.reddet = self._merk_alle_filer() > 0 or self.reddet
        self.db.commit()

    def _apne(self):
        self.db = sqlite3.connect(self.fil, timeout=60)
        try:
            self.db.row_factory = sqlite3.Row
            self.db.execute("pragma journal_mode=wal")
            self.db.execute("pragma secure_delete=on")      # slettet tekst overskrives i fila, ikke bare glemmes
            self.db.executescript(SKJEMA)
            har = [r["name"] for r in self.db.execute("pragma table_info(samtale)")]
            for felt in ("feil", "lest_til"):       # fra 1.4.1 og 1.5.0. lest_til: siste aktivitet i samtalen da den sist ble lest
                if felt not in har:
                    self.db.execute(f"alter table samtale add column {felt} integer not null default 0")
            if self.info("utgave") != UTGAVE:
                self._bygg_indeks()
            self.db.commit()
        except Exception:
            self.db.close()
            raise

    def _legg_til_side(self):
        """En database som ikke lar seg lese, slettes aldri: den får et nytt navn."""
        stempel = time.strftime("%Y%m%d-%H%M%S")
        for e in ("", "-wal", "-shm", "-journal"):
            f = Path(str(self.fil) + e)
            if f.exists():
                n = 0
                while (til := self.mappe / f"meldinger-odelagt-{stempel}{'-' + str(n) if n else ''}.sqlite{e}").exists():
                    n += 1
                taalmodig(os.replace, f, til)

    def _fra_reserven(self):
        if self.reserve.exists():
            shutil.copyfile(self.reserve, self.fil)
            self.reddet = True

    def _merk_alle_filer(self):
        """Alle årsfilene som ligger i mappene til samtalene vi kjenner, skal ses over ved neste skriving."""
        n = 0
        for s in self.db.execute("select * from samtale").fetchall():
            n += self._merk_filer(s)
        return n

    def _merk_filer(self, s):
        n = 0
        for f in (self.mappe / self.undermappe(s)).glob("[0-9][0-9][0-9][0-9].jsonl"):
            self.db.execute("insert or ignore into skitten values (?,?)", (s["id"], int(f.stem)))
            n += 1
        return n

    def ta_reserve(self, naa=False):
        """Kopi av hele databasen: én gang i døgnet, og med en gang når noe er fjernet, så teksten ikke blir liggende i reserven.
        Hele reserven eller den gamle. False når den ikke lot seg skrive."""
        try:
            if not naa and self.reserve.exists() and time.time() - self.reserve.stat().st_mtime < 20 * 3600:
                return True
            ny = self.mappe / "meldinger-forrige.ny"
            ny.unlink(missing_ok=True)
            ut = sqlite3.connect(ny)
            try:
                self.db.commit()
                self.db.backup(ut)
            finally:
                ut.close()
            taalmodig(os.replace, ny, self.reserve)
            return True
        except (OSError, sqlite3.Error):
            return False

    def lukk(self):
        self.db.commit()
        self.db.close()

    def sjekk_plass(self):
        if shutil.disk_usage(self.mappe).free < self.minste:
            raise Feil("plass", "For lite ledig plass på disken. Hentingen er stoppet, kopien er hel")

    def info(self, id_):
        r = self.db.execute("select verdi from info where id=?", (id_,)).fetchone()
        return r[0] if r else None

    def sett_info(self, id_, verdi):
        self.db.execute("insert or replace into info values (?,?)", (id_, str(verdi)))
        self.db.commit()

    # ---- samtaler ----
    def samtale(self, kilde, chat_id, konto, nettverk, navn, gruppe, aktiv):
        fersk = self.db.execute("insert or ignore into samtale (kilde, chat_id) values (?,?)", (kilde, chat_id)).rowcount
        s = dict(self.db.execute("select * from samtale where kilde=? and chat_id=?", (kilde, chat_id)).fetchone())
        navn = _luft(navn)[:300]
        if navn != (s["navn"] or ""):       # navnet er med i søket på hver melding
            rader = self.db.execute("select * from melding where samtale=? and slettet is null", (s["id"],)).fetchall()
            for r in rader:
                self._ut_av_indeks(r, s["navn"])
                self._i_indeks(r, navn)
        ny = {"konto": konto, "nettverk": nettverk, "navn": navn, "gruppe": int(gruppe), "aktiv": max(aktiv, s["aktiv"])}
        if s["tilstand"] == "borte":        # tilbake i lista
            ny |= {"tilstand": "venter", "plass": None, "neste_full": 0}
        self.sett(s, **ny)
        if fersk and self._merk_filer(s):      # samtalen er ny for databasen, men har tekstfiler: databasen har vært borte
            self.reddet = True
            self.db.commit()
        return s

    def sett(self, s, **felt):
        s.update(felt)
        self.db.execute(f"update samtale set {', '.join(k + '=?' for k in felt)} where id=?", (*felt.values(), s["id"]))
        self.db.commit()

    def utsett(self, id_):
        """En samtale som ikke lot seg lese: prøves igjen etter 1 time, 6 timer og så en gang i døgnet. Resten går imens."""
        feil, = self.db.execute("select feil from samtale where id=?", (id_,)).fetchone()
        self.db.execute("update samtale set feil=?, neste_full=? where id=?",
                        (feil + 1, int(time.time() * 1000) + {0: DOGN // 24, 1: DOGN // 4}.get(feil, DOGN), id_))
        self.db.commit()

    def neste(self, kilde, bare=None):
        """Neste samtale som skal leses bakover: påbegynte først, så de med nyest aktivitet, så gjennomlesing på nytt."""
        for r in self.db.execute("select * from samtale where kilde=? and neste_full<=? "
                                 "order by tilstand='pagar' desc, tilstand='venter' desc, aktiv desc", (kilde, int(time.time() * 1000))):
            if not bare or bare.search(r["nettverk"] or ""):
                return dict(r)
        return None

    def forsvinner(self, s, paa, naa):
        """Husker periodene samtalen er satt til å forsvinne. Slås det på, fjernes alt siden sist det sikkert var av."""
        perioder = json.loads(s["skjult"])
        aapen = bool(perioder) and perioder[-1][1] is None
        fjernet = 0
        if paa and not aapen:
            fra = max(0, (s["av_sist"] or 0) - 60_000)
            perioder.append([fra, None])
            for rad, in self.db.execute("select rad from melding where samtale=? and tid>? and slettet is null", (s["id"], fra)).fetchall():
                fjernet += self.fjern(s, rad)
        elif not paa and aapen:
            perioder[-1][1] = naa
        self.sett(s, skjult=json.dumps(perioder), av_sist=s["av_sist"] if paa else naa)
        if not paa and aapen and s["tilstand"] == "forsvinner":
            self.sett(s, tilstand="venter", neste_full=0)
        return fjernet

    @staticmethod
    def alt_er_skjult(s):
        return json.loads(s["skjult"])[-1:] == [[0, None]]

    # ---- meldinger ----
    def ta_inn(self, s, poster):
        """poster = [(tid i ms, meldingen fra Beeper)]. Svarer med (nye, fjernet)."""
        nye = fjernet = 0
        perioder = json.loads(s["skjult"])
        for tid, p in poster:
            mid = str(p["id"])
            gml = self.db.execute("select * from melding where samtale=? and mid=?", (s["id"], mid)).fetchone()
            skjult = any(a < tid and (b is None or tid <= b) for a, b in perioder)
            tekst, vedlegg = p.get("text") or None, vedlegg_av(p)
            annen = gml is not None and self._en_annen(gml, tid, tekst)
            if p.get("isDeleted") or skjult:
                if annen:
                    continue
                if gml and gml["slettet"] is None:
                    fjernet += self.fjern(s, gml["rad"])
                continue
            if gml and gml["slettet"] is not None and not annen or p.get("isHidden") or p.get("type") == "REACTION" \
                    or (p.get("sendStatus") or {}).get("status", "SUCCESS") != "SUCCESS":
                continue
            if not tekst and not vedlegg:
                continue
            if annen:       # behold den gamle under et eget navn, og legg inn den nye ved siden av
                self.db.execute("update melding set mid=? where rad=?", (f"{GAMMEL}{gml['tid']}:{mid}", gml["rad"]))
                self._skitten(s, gml["tid"])
                gml = None
            ny = {"type": p.get("type"), "fra": _luft(p.get("senderName") or p.get("senderID"))[:300], "fra_meg": int(bool(p.get("isSender"))), "tekst": tekst,
                  "vedlegg": json.dumps(vedlegg, ensure_ascii=False) if vedlegg else None, "svar_paa": p.get("linkedMessageID"),
                  "redigert": _ms(p.get("editedTimestamp"))}
            if gml:
                if all(gml[k] == v for k, v in ny.items()):
                    continue
                self._ut_av_indeks(gml, s["navn"])
                self.db.execute(f"update melding set {', '.join(k + '=?' for k in ny)} where rad=?", (*ny.values(), gml["rad"]))
                rad = gml["rad"]
            else:
                rad = tid // 1000 << 20
                while self.db.execute("select 1 from melding where rad=?", (rad,)).fetchone():
                    rad += 1
                felt = {"rad": rad, "samtale": s["id"], "mid": mid, "tid": tid, "hentet": int(time.time() * 1000), **ny}
                self.db.execute(f"insert into melding ({', '.join(felt)}) values ({','.join('?' * len(felt))})", tuple(felt.values()))
                nye += 1
                if tid > (s["nyeste"] or 0):
                    s["nyeste"] = tid
            self._i_indeks(self.db.execute("select * from melding where rad=?", (rad,)).fetchone(), s["navn"])
            self._skitten(s, tid)
        self.db.execute("update samtale set nyeste=? where id=?", (s["nyeste"], s["id"]))
        self.db.commit()
        return nye, fjernet

    @staticmethod
    def _en_annen(gml, tid, tekst):
        """Installeres Beeper på nytt, kan den begynne å nummerere meldingene forfra. Da er samme ID en annen melding: tidspunktet er et annet."""
        avvik = abs(gml["tid"] - tid)
        return avvik > SAMME_TID and (avvik > DOGN or gml["slettet"] is not None or gml["tekst"] != tekst)

    def fjern(self, s, rad):
        """Fjerner innholdet i en melding overalt. ID-en og tidspunktet blir stående."""
        r = self.db.execute("select * from melding where rad=? and slettet is null", (rad,)).fetchone()
        if not r:
            return 0
        self._ut_av_indeks(r, s["navn"])
        self.db.execute("update melding set slettet=?, tekst=null, vedlegg=null, fra=null, svar_paa=null, redigert=null where rad=?",
                        (int(time.time() * 1000), rad))
        self._skitten(s, r["tid"])
        self.db.commit()
        return 1

    def mangler(self, s, fra, til, sett):
        """([(rad, mid, tid)] som er i kopien mellom tidene, men ikke i `sett`, antall i kopien der)"""
        rader = self.db.execute("select rad, mid, tid from melding where samtale=? and tid>? and tid<? and slettet is null and mid not like ?",
                                (s["id"], fra, til, GAMMEL + "%")).fetchall()
        return [tuple(r) for r in rader if r["mid"] not in sett], len(rader)

    # ---- indeksen ----
    @staticmethod
    def _felt(r, navn):
        ved = " ".join(x for v in json.loads(r["vedlegg"] or "[]") for x in (v.get("navn"), v.get("tekst"), v.get("adresse")) if x)
        return normaliser(ren(r["tekst"])), normaliser(ved), normaliser(r["fra"]), normaliser(navn)

    def _i_indeks(self, r, navn):
        if r["type"] != "NOTICE":       # «Kari byttet navn på gruppa» er med i kopien, men ikke i søket
            self.db.execute("insert into sok (rowid, tekst, vedlegg, fra, navn) values (?,?,?,?,?)", (r["rad"], *self._felt(r, navn)))

    def _ut_av_indeks(self, r, navn):
        if r["type"] != "NOTICE":
            self.db.execute("insert into sok (sok, rowid, tekst, vedlegg, fra, navn) values ('delete',?,?,?,?,?)", (r["rad"], *self._felt(r, navn)))

    def _bygg_indeks(self):
        self.db.execute("drop table if exists sok")
        self.db.execute(INDEKS)
        for r in self.db.execute("select m.*, s.navn from melding m join samtale s on s.id=m.samtale where slettet is null").fetchall():
            self._i_indeks(r, r["navn"])
        self.db.execute("insert or replace into info values ('utgave', ?)", (UTGAVE,))

    # ---- filene ----
    def _skitten(self, s, tid):
        self.db.execute("insert or ignore into skitten values (?,?)", (s["id"], datetime.fromtimestamp(tid / 1000, timezone.utc).year))

    @staticmethod
    def undermappe(s):
        return f"{s['kilde']}/{re.sub('[^a-z0-9]', '', (s['nettverk'] or '').lower())[:20] or 'ukjent'}-{hashlib.sha256(s['chat_id'].encode()).hexdigest()[:12]}"

    def skriv_filer(self):
        """Skriver om årsfilene som er endret. Lista over dem ligger i databasen, så et brudd ikke etterlater en gammel fil."""
        for samtale, aar in self.db.execute("select samtale, aar from skitten").fetchall():
            s = self.db.execute("select * from samtale where id=?", (samtale,)).fetchone()
            fra, til = (int(datetime(a, 1, 1, tzinfo=timezone.utc).timestamp() * 1000) for a in (aar, aar + 1))
            fil = self.mappe / self.undermappe(s) / f"{aar}.jsonl"
            try:
                self._les_inn(s, fil)
            except PermissionError:     # åpen i et annet program: står igjen i lista til neste gang
                continue
            except OSError as e:
                raise Feil("disk", f"Fikk ikke lest tekstfilene i datamappa ({type(e).__name__} {e.errno})")
            linjer = [json.dumps({k: v for k, v in {
                "tid": datetime.fromtimestamp(r["tid"] / 1000, timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"), "fra": r["fra"], "fraMeg": bool(r["fra_meg"]),
                "tekst": r["tekst"], "vedlegg": json.loads(r["vedlegg"] or "null"), "svarPaa": r["svar_paa"], "type": r["type"], "id": r["mid"]}.items()
                if v is not None}, ensure_ascii=False) for r in self.db.execute(
                    "select * from melding where samtale=? and tid>=? and tid<? and slettet is null order by tid, rad", (samtale, fra, til))]
            try:
                if linjer:
                    fil.parent.mkdir(parents=True, exist_ok=True)
                    ny = fil.with_suffix(".ny")
                    ny.write_text("\n".join(linjer) + "\n", "utf-8", newline="\n")
                    os.replace(ny, fil)
                else:
                    fil.unlink(missing_ok=True)
            except PermissionError:     # åpen i et annet program: står igjen i lista til neste gang
                continue
            except OSError as e:
                raise Feil("disk", f"Fikk ikke skrevet til datamappa ({type(e).__name__} {e.errno})")
            self.db.execute("delete from skitten where samtale=? and aar=?", (samtale, aar))
        self.db.commit()

    def _les_inn(self, s, fil):
        """Meldinger som står i årsfila, men som databasen aldri har hørt om: databasen har vært borte eller er hentet fra en eldre reserve.
        De tas inn, så fila aldri skrives på nytt med færre meldinger. Det som er fjernet med vilje, er kjent (slettet) og kommer ikke tilbake."""
        if not fil.exists():
            return 0
        kjente = {m for m, in self.db.execute("select mid from melding where samtale=?", (s["id"],))}
        inn = 0
        for linje in fil.read_text("utf-8").splitlines():
            try:
                d = json.loads(linje)
                mid, tid = str(d["id"]), int(datetime.strptime(d["tid"], "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc).timestamp() * 1000)
            except (ValueError, KeyError, TypeError):
                continue        # en halv linje etter et strømbrudd
            if mid in kjente:
                continue
            kjente.add(mid)
            rad = tid // 1000 << 20
            while self.db.execute("select 1 from melding where rad=?", (rad,)).fetchone():
                rad += 1
            self.db.execute("insert into melding (rad, samtale, mid, tid, type, fra, fra_meg, tekst, vedlegg, svar_paa, hentet) values (?,?,?,?,?,?,?,?,?,?,?)",
                            (rad, s["id"], mid, tid, d.get("type"), d.get("fra"), int(bool(d.get("fraMeg"))), d.get("tekst"),
                             json.dumps(d["vedlegg"], ensure_ascii=False) if d.get("vedlegg") else None, d.get("svarPaa"), int(time.time() * 1000)))
            self._i_indeks(self.db.execute("select * from melding where rad=?", (rad,)).fetchone(), s["navn"])
            inn += 1
        if inn and (nyeste := self.db.execute("select max(tid) from melding where samtale=?", (s["id"],)).fetchone()[0]) > (s["nyeste"] or 0):
            self.db.execute("update samtale set nyeste=? where id=?", (nyeste, s["id"]))
        return inn

    def avslutt(self, fjernet):
        """False når reserven av databasen ikke lot seg skrive."""
        self.skriv_filer()
        if fjernet:     # slår sammen indeksen, så ordene fra det som er fjernet, ikke ligger igjen i den
            self.db.execute("insert into sok (sok) values ('optimize')")
        self.db.execute("delete from info where id like 'sider/%' and id not like ?", (f"%/{datetime.now():%Y-%m-%d}",))
        self.db.commit()
        self.db.execute("pragma wal_checkpoint(truncate)")
        self._oversikt()
        return self.ta_reserve(naa=bool(fjernet))

    def _oversikt(self):
        def trygg(s):       # Excel skal ikke tolke et navn som en formel
            return "'" + s if (s or "")[:1] in tuple("=+-@\t\r") else s or ""
        fil, ny = self.mappe / "oversikt.csv", self.mappe / "oversikt.ny"
        with open(ny, "w", encoding="utf-8-sig", newline="") as f:
            w = csv.writer(f, delimiter=";")
            w.writerow(["Samtale", "Nettverk", "Gruppe", "Meldinger", "Eldste (UTC)", "Nyeste (UTC)", "Hvor langt tilbake", "Mappe"])
            for s in self.db.execute("select s.*, count(m.rad) n, min(m.tid) a, max(m.tid) b from samtale s "
                                     "left join melding m on m.samtale=s.id and m.slettet is null group by s.id order by aktiv desc"):
                w.writerow([trygg(s["navn"]), s["nettverk"], "ja" if s["gruppe"] else "", s["n"],
                            *(datetime.fromtimestamp(t / 1000, timezone.utc).strftime("%Y-%m-%d %H:%M") if t else "" for t in (s["a"], s["b"])),
                            FORKLARING[s["tilstand"]], self.undermappe(s) if s["n"] else ""])
        try:
            os.replace(ny, fil)
        except PermissionError:     # åpen i Excel
            ny.unlink(missing_ok=True)

    def tall(self):
        return tall(self.db)


FORKLARING = {"venter": "ikke lest bakover ennå", "pagar": "leses bakover nå", "bunn": "alt Beeper har", "stoppet": "Beeper sier det finnes mer, men gir det ikke",
              "forsvinner": "meldingene er satt til å forsvinne, og er ikke med", "borte": "samtalen finnes ikke lenger i Beeper"}


def _ms(tid):
    try:
        return int(datetime.fromisoformat(tid).timestamp() * 1000)
    except (TypeError, ValueError):
        return None


def tall(db):
    s = db.execute("select count(*), coalesce(sum(tilstand in ('venter','pagar')),0), coalesce(sum(tilstand='bunn'),0), coalesce(sum(tilstand='stoppet'),0), "
                   "coalesce(sum(tilstand='forsvinner'),0) from samtale").fetchone()
    n, = db.execute("select count(*) from melding where slettet is null").fetchone()
    har_feil = "feil" in [r[1] for r in db.execute("pragma table_info(samtale)")]      # søket kan åpne en kopi fra før 1.4.1
    utsatt, = db.execute("select count(*) from samtale where feil>0").fetchone() if har_feil else (0,)
    return dict(zip(("samtaler", "venter", "bunn", "stoppet", "forsvinner"), s)) | {"meldinger": n, "utsatt": utsatt}


# ---- søket ----
FELT = "fra|i|vedlegg"


def tolk(q, ikke=""):
    """(uttrykk til FTS5, bare fra meg). Alle ordene må finnes i meldingen, avsenderen eller navnet på samtalen, men minst ett i selve
    meldingen: ellers ville navnet på en person gitt hver eneste melding i samtalen. fra: er avsenderen, i: er samtalen."""
    kolonner = {"fra": "fra", "i": "navn", "vedlegg": "vedlegg", "": ""}
    alle, frie, meg = [], [], False

    def uttrykk(felt, ord_, sitat):
        return (kolonner[felt] + " : " if felt else "") + '"' + " ".join(ord_) + '"' + ("" if sitat else "*")
    for l in ledd(q, FELT):
        if l[:2] == ("fra", ["meg"]):
            meg = True
            continue
        alle.append(uttrykk(*l))
        if not l[0]:
            frie.append(alle[-1])
    if frie:
        alle.append("{tekst vedlegg} : (" + " OR ".join(frie) + ")")
    uten = [uttrykk(*l) for l in ledd(ikke, FELT)]
    ja = " AND ".join(alle)
    return (f"({ja}) NOT ({' OR '.join(uten)})" if uten and ja else ja), meg


class MeldingsSok:
    """Én lesende forbindelse. Kan ikke skrive (mode=ro)."""

    def __init__(self, datamappe):
        self.db = sqlite3.connect((Path(datamappe).resolve() / "meldinger" / "meldinger.sqlite").as_uri() + "?mode=ro", uri=True, timeout=5)
        self.db.row_factory = sqlite3.Row
        try:
            utgave = self.db.execute("select verdi from info where id='utgave'").fetchone()
            if not utgave or utgave[0] != UTGAVE:
                raise sqlite3.OperationalError("indeksen er fra en eldre utgave")
        except sqlite3.Error:
            self.db.close()
            raise

    def lukk(self):
        self.db.close()

    def helse(self):
        nettverk = [{"nettverk": r[0], "samtaler": r[1], "meldinger": r[2], "eldste": r[3] and r[3] // 1000} for r in self.db.execute(
            "select s.nettverk, count(distinct s.id), count(m.rad), min(m.tid) from samtale s left join melding m on m.samtale=s.id and m.slettet is null "
            "group by s.nettverk order by 3 desc")]
        kilder = {r[0][5:]: int(r[1]) // 1000 for r in self.db.execute("select id, verdi from info where id like 'nytt/%'")}
        return {"ok": True, "utgave": 1, **tall(self.db), "sist": max(kilder.values(), default=None), "kilder": kilder, "nettverk": nettverk}

    def _samtale(self, s, antall=False):
        d = {"id": s["id"], "navn": s["navn"], "nettverk": s["nettverk"], "gruppe": bool(s["gruppe"]), "kilde": s["kilde"], "chatId": s["chat_id"],
             "tilstand": s["tilstand"]}
        if antall:
            n, a, b = self.db.execute("select count(*), min(tid), max(tid) from melding where samtale=? and slettet is null", (s["id"],)).fetchone()
            d |= {"antall": n, "eldste": a and a // 1000, "nyeste": b and b // 1000}
        return d

    def _melding(self, r):
        return {"id": str(r["rad"]), "meldingId": r["mid"], "dato": r["tid"] // 1000, "fra": r["fra"], "fraMeg": bool(r["fra_meg"]),
                "redigert": r["redigert"] is not None, "vedlegg": json.loads(r["vedlegg"] or "[]")}

    def finn(self, q, maks=50, for_rad=None, nettverk=None, samtale=None, ikke="", etter=None, foer=None, har=False, tid=3.0):
        start = time.monotonic()
        ut = {"treff": [], "samtaler": [], "neste": None, "ms": 0, "ufullstendig": False}
        uttrykk, meg = tolk(q, ikke)
        if not uttrykk and not meg:
            return ut
        maks = max(1, min(int(maks), 200))
        soketeksten = [l for l in ledd(q, FELT) if l[0] in ("", "vedlegg")]
        nett = {n.strip().lower() for n in (nettverk or "").split(",") if n.strip()}
        self.db.set_progress_handler(lambda: time.monotonic() - start > tid, 20_000)
        fra_rad = int(float(etter)) << 20 if etter else -(1 << 62)
        til_rad = min(int(for_rad) if for_rad else 1 << 62, int(float(foer)) << 20 if foer else 1 << 62)
        sql, v = ("select rowid from sok where sok match ? and rowid<? and rowid>=? order by rowid desc", (uttrykk, til_rad, fra_rad)) if uttrykk else \
            ("select rad from melding where fra_meg=1 and slettet is null and rad<? and rad>=? order by rad desc", (til_rad, fra_rad))
        samtaler, forrige = {}, None
        try:
            if not for_rad and not samtale:
                ordene = [o for felt, os_, _ in ledd(q, FELT) if felt in ("", "i") for o in os_]
                if ordene:      # samtalene som heter det han skriver
                    for s in self.db.execute("select * from samtale order by aktiv desc"):
                        n = normaliser(s["navn"])
                        if (not nett or (s["nettverk"] or "").lower() in nett) and all(finn_ord(n, [o]) is not None for o in ordene):
                            ut["samtaler"].append(self._samtale(s, True))
                            if len(ut["samtaler"]) == 10:
                                break
            for rad, in self.db.execute(sql, v):
                if ut["treff"] and time.monotonic() - start > tid:
                    ut["ufullstendig"], ut["neste"] = True, str(forrige)
                    break
                r = self.db.execute("select * from melding where rad=? and slettet is null", (rad,)).fetchone()
                if not r or samtale and r["samtale"] != int(samtale) or har and not r["vedlegg"] or meg and not r["fra_meg"]:
                    continue
                if r["samtale"] not in samtaler:
                    samtaler[r["samtale"]] = self.db.execute("select * from samtale where id=?", (r["samtale"],)).fetchone()
                s = samtaler[r["samtale"]]
                if nett and (s["nettverk"] or "").lower() not in nett:
                    continue
                if len(ut["treff"]) == maks:
                    ut["neste"] = str(forrige)
                    break
                forrige = rad
                ut["treff"].append(self._melding(r) | self._hvor(r, soketeksten) | {"samtale": self._samtale(s)})
        except sqlite3.OperationalError as e:
            if "interrupt" not in str(e):
                raise
            ut["ufullstendig"], ut["neste"] = True, str(forrige) if forrige is not None else for_rad
        ut["ms"] = round((time.monotonic() - start) * 1000)
        return ut

    @staticmethod
    def _hvor(r, soketeksten):
        """Utdraget rundt treffet, og navnet på vedlegget når et ord bare står der."""
        tekst = _luft(ren(r["tekst"]))
        norm = normaliser(tekst)
        plasser = [p for p in (finn_ord(norm, o) for _, o, _ in soketeksten) if p is not None]
        fil = None
        for _, o, _ in soketeksten:
            if finn_ord(norm, o) is None:
                for v in json.loads(r["vedlegg"] or "[]"):
                    if finn_ord(normaliser(" ".join(x for x in (v.get("navn"), v.get("tekst"), v.get("adresse")) if x)), o) is not None:
                        fil = fil or v.get("navn") or v["type"]
        return {"utdrag": utdrag(tekst, norm, min(plasser)) if plasser else tekst[:160], "iVedlegg": fil}

    def les_samtale(self, samtale, rundt=None, for_rad=None, etter_rad=None, maks=50):
        """Meldingene i én samtale, eldste først: rundt et treff, før en melding eller etter en."""
        s = self.db.execute("select * from samtale where id=?", (int(samtale),)).fetchone()
        if not s:
            return None
        maks = max(1, min(int(maks), 200))

        def les(vilkaar, rad, n):
            rader = self.db.execute(f"select * from melding where samtale=? and slettet is null and rad{vilkaar} limit ?", (s["id"], rad, n + 1)).fetchall()
            return rader[:n], len(rader) > n
        eldre = nyere = None
        if etter_rad:
            nye, nyere = les(">? order by rad", int(etter_rad), maks)
            gamle, eldre = [], True
        elif rundt:
            gamle, eldre = les("<=? order by rad desc", int(rundt), maks // 2 + 1)
            nye, nyere = les(">? order by rad", int(rundt), maks // 2)
        else:
            gamle, eldre = les("<? order by rad desc", int(for_rad) if for_rad else 1 << 62, maks)
            nye, nyere = [], bool(for_rad)
        return {"samtale": self._samtale(s, True), "meldinger": [self._melding(r) | {"tekst": ren(r["tekst"])} for r in [*reversed(gamle), *nye]],
                "eldre": bool(eldre), "nyere": bool(nyere)}
