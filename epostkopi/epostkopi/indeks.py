"""Søkeindeksen (indeks.sqlite). Lages av kopien og kan når som helst slettes og bygges på nytt.

Radnummeret i indeksen er datoen, så «nyeste først» er gratis også når et ord finnes i titusener av e-poster.
"""
import json
import re
import sqlite3
import time
import unicodedata
import zlib
from pathlib import Path

from .tekst import Vedleggsleser, les

UTGAVE = "1"
SKJEMA = """
create table if not exists info (id text primary key, verdi text) without rowid;
create table if not exists post (
  rad integer primary key, melding integer not null unique, konto text not null, message_id text, dato integer not null,
  fra text, emne text, vedlegg text, tekst blob);
create virtual table if not exists sok using fts5 (emne, fra, til, tekst, vedlegg, content='', prefix='3', tokenize="unicode61 remove_diacritics 0");
"""
FELT = {"fra": "fra", "til": "til", "emne": "emne", "vedlegg": "vedlegg"}


def normaliser(s):
    """Samme regel som Tekstsok i Brev: små bokstaver, og «é»=«e», «å»=«a», «ø»=«o», «æ»=«ae»."""
    s = (s or "").lower().replace("æ", "ae").replace("ø", "o").replace("ß", "ss")
    return "".join(c for c in unicodedata.normalize("NFD", s) if not unicodedata.combining(c))


def ord_i(s):
    return re.findall(r"[^\W_]+", normaliser(s))


def bygg(datamappe, logg=lambda _: None, maks=None):
    """Legger ny e-post inn i indeksen. Trygt å avbryte."""
    datamappe = Path(datamappe)
    kopi = sqlite3.connect(datamappe / "kopi.sqlite", timeout=60)
    kopi_id = kopi.execute("select verdi from info where id='kopi-id'").fetchone()[0] + "/" + UTGAVE
    fil = datamappe / "indeks.sqlite"
    db = _apne(fil)
    if (db.execute("select verdi from info where id='kopi-id'").fetchone() or (kopi_id,))[0] != kopi_id:
        db.close()          # annen kopi eller ny utgave: start på nytt
        for e in ("", "-wal", "-shm"):
            Path(str(fil) + e).unlink(missing_ok=True)
        db = _apne(fil)
    db.execute("insert or replace into info values ('kopi-id', ?)", (kopi_id,))
    har = {m for m, in db.execute("select melding from post")}
    vil = [r for r in kopi.execute("select id, konto, sti, message_id, dato, fra, til, emne from melding order by dato desc") if r[0] not in har][:maks]
    leser, start, antall = Vedleggsleser(), time.monotonic(), 0
    try:
        for mid, konto, sti, message_id, dato, fra, til, emne in vil:
            try:
                raa = (datamappe / sti).read_bytes()
            except OSError:
                continue    # skadet eller borte: tas når fila er på plass igjen
            try:
                tekst, ved, navn = les(raa, leser)
            except Exception:
                tekst, ved, navn = "", "", []
            rad = dato << 20 | mid & 0xFFFFF
            while db.execute("select 1 from post where rad=?", (rad,)).fetchone():
                rad += 1
            navn_t = " ".join(navn)
            db.execute("insert into post values (?,?,?,?,?,?,?,?,?)", (rad, mid, konto, message_id, dato, fra, emne,
                       json.dumps(navn, ensure_ascii=False) if navn else None, zlib.compress((tekst + "\n" + ved).encode(), 6)))
            db.execute("insert into sok (rowid, emne, fra, til, tekst, vedlegg) values (?,?,?,?,?,?)",
                       (rad, normaliser(emne), normaliser(fra), normaliser(til), normaliser(tekst), normaliser(navn_t + " " + ved)))
            antall += 1
            if antall % 200 == 0:
                db.commit()
                if antall % 5000 == 0:
                    logg(f"Søk: {antall} av {len(vil)} lagt inn")
        db.commit()
        if antall:
            db.execute("insert into sok (sok, rank) values ('merge', 500)")
        db.commit()
        db.execute("pragma wal_checkpoint(truncate)")
    finally:
        leser.lukk()
        db.close()
        kopi.close()
    if antall:
        logg(f"Søk: {antall} nye i indeksen på {time.monotonic() - start:.0f} s")
    return antall


def _apne(fil):
    db = sqlite3.connect(fil, timeout=60)
    db.execute("pragma journal_mode=wal")
    db.execute("pragma synchronous=normal")
    db.executescript(SKJEMA)
    return db


def tolk(q):
    """Søketeksten til FTS5. Alle ordene må finnes. «i anførselstegn» = nøyaktig, ellers holder starten av ordet.
    fra:, til:, emne: og vedlegg: gjelder ordet rett etter. Brukerens tekst kommer aldri rått inn i spørringen."""
    ut = []
    for felt, sitat, fritt in re.findall(r"(?:\b(fra|til|emne|vedlegg):)?(?:\"([^\"]*)\"|([^\s\"]+))", q[:500], re.I):
        ord_ = ord_i(sitat or fritt)
        if ord_:
            uttrykk = '"' + " ".join(ord_) + '"' + ("" if sitat else "*")
            ut.append((FELT[felt.lower()] + " : " if felt else "") + uttrykk)
    return " AND ".join(ut[:20])


def utdrag(tekst, ord_, bredde=160):
    """Et lite stykke av den opprinnelige teksten rundt det første treffet."""
    biter, pos = tekst.split(), 0
    for i, b in enumerate(biter[:60_000]):
        if any(x.startswith(o) for x in ord_i(b) for o in ord_):
            pos = max(0, i - 6)
            break
    s = ""
    for b in biter[pos:pos + 60]:
        if len(s) + len(b) > bredde:
            break
        s += b + " "
    return s.strip() or tekst[:bredde]


class Sok:
    """Én lesende forbindelse. Kan ikke skrive (mode=ro)."""

    def __init__(self, datamappe):
        datamappe = Path(datamappe).resolve()
        self.db = sqlite3.connect((datamappe / "indeks.sqlite").as_uri() + "?mode=ro", uri=True, timeout=5)
        try:
            self.db.execute("attach ? as kopi", ((datamappe / "kopi.sqlite").as_uri() + "?mode=ro",))
        except sqlite3.Error:
            self.db.close()
            raise

    def lukk(self):
        self.db.close()

    def finn(self, q, maks=50, for_rad=None, konto=None, tid=3.0):
        start = time.monotonic()
        uttrykk = tolk(q)
        if not uttrykk:
            return {"treff": [], "neste": None, "ms": 0}
        maks = max(1, min(int(maks), 200))
        self.db.set_progress_handler(lambda: time.monotonic() - start > tid, 20_000)
        ord_ = [o for o in ord_i(re.sub(r"\b(fra|til|emne|vedlegg):", " ", q, flags=re.I))]
        treff, neste, rad = {}, None, None
        sql = "select rowid from sok where sok match ? and rowid < ? order by rowid desc"
        for rad, in self.db.execute(sql, (uttrykk, int(for_rad) if for_rad else 1 << 62)):
            p = self.db.execute("select melding, konto, message_id, dato, fra, emne, vedlegg, tekst from post where rad=?", (rad,)).fetchone()
            if not p or konto and p[1] != konto:
                continue
            nokkel = p[2] or f"kopi:{p[1]}:{p[0]}"
            if nokkel not in treff and len(treff) == maks:
                neste = str(forrige)
                break
            forrige = rad
            her = self.db.execute("select mappe from kopi.kilde where melding=? and borte is null", (p[0],)).fetchall()
            mapper = [m for m, in her if m != "*"] or [n for n, in self.db.execute("select navn from kopi.etikett where melding=?", (p[0],))]
            sted = {"konto": p[1], "mapper": mapper, "iPostkassen": bool(her)}
            if nokkel in treff:     # samme e-post i en konto til: ett treff, to steder
                treff[nokkel]["steder"].append(sted)
                continue
            treff[nokkel] = {"messageId": p[2], "konto": p[1], "dato": p[3], "fra": p[4], "emne": p[5],
                             "utdrag": utdrag(zlib.decompress(p[7]).decode(), ord_), "vedlegg": json.loads(p[6]) if p[6] else [],
                             "steder": [sted]}
        return {"treff": list(treff.values()), "neste": neste, "ms": round((time.monotonic() - start) * 1000)}
