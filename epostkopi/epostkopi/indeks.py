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

from .felles import Feil, sted, taalmodig
from .tekst import KONTOR, Vedleggsleser, les

# 2 (23.12.2026): æ, ø og å beholdes som i Brev, og filnavn har egen kolonne, så søket kan la være å lete inne i vedleggene
# 3 (25.12.2026): HTML-delen er med når den sier mer enn den rene teksten, og PDF-er som er kryptert uten passord, leses
UTGAVE = "3"
SKJEMA = """
create table if not exists info (id text primary key, verdi text) without rowid;
create table if not exists post (
  rad integer primary key, melding integer not null unique, konto text not null, message_id text, dato integer not null,
  fra text, emne text, vedlegg text, tekst blob);
create virtual table if not exists sok using fts5 (emne, fra, til, tekst, navn, vedlegg, content='', prefix='3', tokenize="unicode61 remove_diacritics 0");
"""
MAKS_SPORRING = 500
SJEKK_HVER = 24 * 3600      # hvor ofte hele søkedelen leses gjennom for skader
BEHOLD = str.maketrans("æøåäö", "\ue000\ue001\ue002\ue003\ue004")
TILBAKE = str.maketrans("\ue000\ue001\ue002\ue003\ue004", "æøåäö")
AKSENTER = re.compile("[\u0300-\u036f\u1ab0-\u1aff\u1dc0-\u1dff\u20d0-\u20ff\ufe20-\ufe2f]")
USYNLIG = re.compile("[\u00ad\u200b\u200c\u200d\ufeff]")


def normaliser(s):
    """Samme regel som Søketekst.normaliser i Brev: små bokstaver, æ, ø, å, ä og ö beholdes, andre aksenter tas bort
    («é»=«e»). tegn.json prøver begge."""
    s = (s or "").lower()
    if s.isascii():
        return s
    s = unicodedata.normalize("NFC", USYNLIG.sub("", s)).translate(BEHOLD)
    return unicodedata.normalize("NFC", AKSENTER.sub("", unicodedata.normalize("NFD", s))).translate(TILBAKE)


def ord_i(s):
    return re.findall(r"[^\W_]+", normaliser(s))


def bygg(datamappe, logg=lambda _: None, maks=None):
    """Legger ny e-post inn i indeksen. Trygt å avbryte. Er selve indeksen ødelagt, slettes den og bygges på nytt av kopien."""
    fil = Path(datamappe) / "indeks.sqlite"
    try:
        antall = _bygg(fil, logg, maks)
        _kontroller(fil)
        return antall
    except sqlite3.DatabaseError as e:
        if not _odelagt(e):
            raise
        logg("Søk: indeksen var ødelagt. Bygger den på nytt av kopien")
        _slett(fil)
        return _bygg(fil, logg, maks)


def _kontroller(fil):
    """Skader i søkedelen som bare søket merker, ikke innleggingen. Feiler med DatabaseError, så indeksen bygges på nytt."""
    db = _apne(fil)
    try:
        sist = db.execute("select verdi from info where id='sjekket'").fetchone()
        if sist and 0 <= time.time() - float(sist[0]) < SJEKK_HVER:
            return
        db.execute("insert into sok (sok) values ('integrity-check')")
        db.execute("insert or replace into info values ('sjekket', ?)", (str(time.time()),))
        db.commit()
    finally:
        db.close()


def _odelagt(e):
    return getattr(e, "sqlite_errorcode", None) is not None and e.sqlite_errorcode & 0xFF in (sqlite3.SQLITE_CORRUPT, sqlite3.SQLITE_NOTADB)


def _slett(fil):
    """Søketjenesten kan ha fila åpen et øyeblikk, og da nekter Windows."""
    for e in ("-wal", "-shm", ""):
        taalmodig(Path(str(fil) + e).unlink, missing_ok=True)


def _fra_kopien(datamappe):
    """(kopi-id, id-ene, forbindelsen). En feil her er i oversikten over kopien, ikke i indeksen: da skal indeksen ikke slettes."""
    try:        # mode=rw: lager aldri en tom oversikt når den er borte. Da ville ikke reserven blitt brukt
        kopi = sqlite3.connect((datamappe / "kopi.sqlite").resolve().as_uri() + "?mode=rw", uri=True, timeout=60)
    except sqlite3.Error as e:
        raise Feil("disk", f"Oversikten over kopien lot seg ikke åpne ({type(e).__name__})")
    try:
        return kopi.execute("select verdi from info where id='kopi-id'").fetchone()[0], \
            [i for i, in kopi.execute("select id from melding order by dato desc, id")], kopi
    except sqlite3.Error as e:
        kopi.close()
        raise Feil("disk", f"Oversikten over kopien lot seg ikke lese ({type(e).__name__})")


def _bygg(fil, logg, maks):
    datamappe = fil.parent
    kopi_id, ider, kopi = _fra_kopien(datamappe)
    kopi_id += "/" + UTGAVE
    try:
        return _fyll(fil, datamappe, kopi, kopi_id, ider, logg, maks)
    finally:
        kopi.close()


def _fyll(fil, datamappe, kopi, kopi_id, ider, logg, maks):
    db, leser = _apne(fil), Vedleggsleser()
    try:
        if (db.execute("select verdi from info where id='kopi-id'").fetchone() or (kopi_id,))[0] != kopi_id:
            db.close()          # annen kopi eller ny utgave: start på nytt
            _slett(fil)
            db = _apne(fil)
        start, antall, uten, stumme = time.monotonic(), 0, 0, 0
        db.execute("insert or replace into info values ('kopi-id', ?)", (kopi_id,))
        har = {m for m, in db.execute("select melding from post")}
        vil = [i for i in ider if i not in har][:maks]
        for mid in vil:
            try:
                post = kopi.execute("select id, konto, sti, message_id, dato, fra, til, emne from melding where id=?", (mid,)).fetchone()
            except sqlite3.Error as e:
                raise Feil("disk", f"Oversikten over kopien lot seg ikke lese ({type(e).__name__})")
            try:
                raa = (datamappe / post[2]).read_bytes()
            except OSError:
                continue    # skadet eller borte: tas når fila er på plass igjen
            try:
                tekst, filer = les(raa, leser)
            except Exception:
                tekst, filer = "", []
            stumme += sum(not t and n.rpartition(".")[2].lower() in ("pdf", *KONTOR) for n, t in filer)
            if not db.in_transaction:       # ellers lagres hver e-post for seg i stedet for 200 om gangen
                db.execute("begin")
            db.execute("savepoint en")
            try:
                _legg_inn(db, post, tekst, filer)
            except Exception as e:      # én e-post skal aldri stoppe dem som kommer etter
                if type(e) in (sqlite3.OperationalError, sqlite3.DatabaseError):      # disken eller selve indeksen, ikke denne e-posten
                    raise
                uten += _uten_innhold(db, post, logg, e)
            db.execute("release en")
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
    if antall:
        logg(f"Søk: {antall} nye i indeksen på {time.monotonic() - start:.0f} s" + (f", {uten} av dem bare med avsender og emne" if uten else "")
             + (f", {stumme} vedlegg uten tekst som lar seg lese (skannet, med passord eller ødelagt)" if stumme else ""))
    return antall


def _legg_inn(db, post, tekst, filer):
    mid, konto, _, message_id, dato, fra, til, emne = post
    rad = dato << 20 | mid & 0xFFFFF
    while db.execute("select 1 from post where rad=?", (rad,)).fetchone():
        rad += 1
    navn = [n for n, _ in filer]
    db.execute("insert into post values (?,?,?,?,?,?,?,?,?)", (rad, mid, konto, message_id, dato, fra, emne,
               json.dumps(navn, ensure_ascii=False) if navn else None, zlib.compress(json.dumps([tekst, filer], ensure_ascii=False).encode(), 6)))
    db.execute("insert into sok (rowid, emne, fra, til, tekst, navn, vedlegg) values (?,?,?,?,?,?,?)",
               (rad, normaliser(emne), normaliser(fra), normaliser(til), normaliser(tekst), normaliser(" ".join(navn)),
                normaliser(" ".join(t for _, t in filer))))


def _uten_innhold(db, post, logg, e):
    """Innholdet lot seg ikke legge inn: e-posten er likevel med på avsender, mottaker og emne."""
    logg(f"Søk: innholdet i en e-post lot seg ikke legge inn ({type(e).__name__}, {sted(e)})")
    db.execute("rollback to en")
    _legg_inn(db, post, "", [])
    return 1


def _apne(fil):
    db = sqlite3.connect(fil, timeout=60)
    try:
        db.execute("pragma journal_mode=wal")
        db.execute("pragma synchronous=normal")
        db.executescript(SKJEMA)
        return db
    except Exception:
        db.close()          # ellers kan en ødelagt fil ikke slettes på Windows
        raise


def ledd(q, felter="fra|til|emne|vedlegg"):
    """Søketeksten delt i (felt, ordene, i anførselstegn)."""
    ut = []
    for felt, sitat, fritt in re.findall(rf"(?:\b({felter}):)?(?:\"([^\"]*)\"|([^\s\"]+))", q[:MAKS_SPORRING], re.I):
        ord_ = ord_i(sitat or fritt)
        if ord_:
            ut.append((felt.lower(), ord_, bool(sitat)))
    return ut[:20]


def tolk(q, ikke="", vedlegg=True):
    """Søketeksten til FTS5. Alle ordene må finnes. «i anførselstegn» = nøyaktig, ellers holder starten av ordet.
    fra:, til:, emne: og vedlegg: gjelder ordet rett etter. Flere fra: (eller til:) betyr en av dem. `ikke` er ordene som ikke
    skal finnes. `vedlegg` av: bare filnavnene, ikke det som står inne i vedleggene. Teksten kommer aldri rått inn i spørringen."""
    kolonner = {"fra": "fra", "til": "til", "emne": "emne", "vedlegg": "{navn vedlegg}" if vedlegg else "navn",
                "": "" if vedlegg else "{emne fra til tekst navn}"}

    def uttrykk(felt, ord_, sitat):
        k = kolonner[felt]
        return (k + " : " if k else "") + '"' + " ".join(ord_) + '"' + ("" if sitat else "*")
    alle, personer = [], {"fra": [], "til": []}
    for l in ledd(q):
        personer.get(l[0], alle).append(uttrykk(*l))
    alle += ["(" + " OR ".join(p) + ")" for p in personer.values() if p]
    uten = [uttrykk(*l) for l in ledd(ikke)]
    if not alle:
        return ""
    ja = " AND ".join(alle)
    return f"({ja}) NOT ({' OR '.join(uten)})" if uten else ja


def finn_ord(tekst, ord_):
    """Plassen til det første ordet i `tekst` (normalisert) som starter med `ord_` (ett eller flere ord på rad), eller None."""
    m = re.search(r"(?<![^\W_])" + r"[\W_]+".join(map(re.escape, ord_)), tekst)
    return m.start() if m else None


def utdrag(tekst, norm, pos, bredde=160):
    """Et lite stykke av den opprinnelige teksten rundt plassen. Teksten har bare enkle mellomrom, og normaliser beholder dem."""
    i = norm.count(" ", 0, pos)
    biter = tekst.split(" ")
    s = ""
    for b in biter[max(0, i - 4):i + 60]:
        if s and len(s) + len(b) > bredde:
            break
        s += b[:bredde] + " "
    return s.strip()


def hvor(blob, hode, soketeksten):
    """(utdrag, filnavn): teksten rundt treffet, og vedlegget når et av ordene bare står der."""
    tekst, filer = json.loads(zlib.decompress(blob))
    norm, bare_vedlegg = normaliser(tekst), None
    ordene = [o for felt, o, _ in soketeksten if felt in ("", "vedlegg")]
    i_teksten = None
    for o in ordene:
        pos = finn_ord(norm, o)
        if pos is not None:
            i_teksten = pos if i_teksten is None else i_teksten
        elif finn_ord(hode, o) is None and bare_vedlegg is None:
            bare_vedlegg = o
    if bare_vedlegg:
        for navn, t in filer:
            n = normaliser(t)
            pos = finn_ord(n, bare_vedlegg)
            if pos is not None:
                return utdrag(t, n, pos), navn
            if finn_ord(normaliser(navn), bare_vedlegg) is not None:
                return tekst[:160], navn
    return (utdrag(tekst, norm, i_teksten) if i_teksten is not None else tekst[:160]), None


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
        utgave = self.db.execute("select verdi from info where id='kopi-id'").fetchone()
        if not utgave or not utgave[0].endswith("/" + UTGAVE):     # rett etter en ny versjon, til den er bygget på nytt
            self.db.close()
            raise sqlite3.OperationalError("indeksen er fra en eldre utgave")

    def lukk(self):
        self.db.close()

    def _sted(self, melding, konto):
        her = self.db.execute("select mappe from kopi.kilde where melding=? and borte is null", (melding,)).fetchall()
        mapper = [m for m, in her if m != "*"] or [n for n, in self.db.execute("select navn from kopi.etikett where melding=?", (melding,))]
        return {"konto": konto, "mapper": mapper, "iPostkassen": bool(her)}

    def les(self, nr=None, message_id=None):
        """Én e-post med hele teksten, slik den ligger i indeksen. None når den ikke finnes."""
        felt, verdi = ("melding", nr) if nr is not None else ("message_id", message_id)
        p = verdi is not None and self.db.execute(f"select melding, konto, message_id, dato, fra, emne, tekst from post where {felt}=? order by rad limit 1", (verdi,)).fetchone()
        if not p:
            return None
        tekst, filer = json.loads(zlib.decompress(p[6]))
        til, = self.db.execute("select til from kopi.melding where id=?", (p[0],)).fetchone() or ("",)
        like = self.db.execute("select melding, konto from post where message_id=?", (p[2],)).fetchall() if p[2] else [(p[0], p[1])]
        return {"nr": p[0], "messageId": p[2], "konto": p[1], "dato": p[3], "fra": p[4], "til": til, "emne": p[5], "tekst": tekst,
                "vedlegg": [{"navn": n, "tekst": t} for n, t in filer], "steder": [self._sted(*x) for x in like]}

    def finn(self, q, maks=50, for_rad=None, kontoer=None, tid=3.0, vedlegg=True, ikke="", etter=None, foer=None, har=False):
        """Nyeste først. `kontoer`: bare disse (navnene i oppsettet). `etter` og `foer`: sekunder (fra og med, og før). `har`: bare e-poster med vedlegg.
        Går tiden ut, gis det som er funnet, med «ufullstendig»."""
        start = time.monotonic()
        uttrykk = tolk(q, ikke, vedlegg)
        ut = {"treff": [], "neste": None, "ms": 0, "ufullstendig": False}
        if not uttrykk:
            return ut
        maks = max(1, min(int(maks), 200))
        self.db.set_progress_handler(lambda: time.monotonic() - start > tid, 20_000)
        soketeksten = ledd(q)
        treff, forrige = {}, None
        fra_rad = int(float(etter)) << 20 if etter else -(1 << 62)
        til_rad = min(int(for_rad) if for_rad else 1 << 62, int(float(foer)) << 20 if foer else 1 << 62)
        sql = "select rowid from sok where sok match ? and rowid < ? and rowid >= ? order by rowid desc"
        try:
            for rad, in self.db.execute(sql, (uttrykk, til_rad, fra_rad)):
                if treff and time.monotonic() - start > tid:
                    ut["ufullstendig"], ut["neste"] = True, str(forrige)
                    break
                p = self.db.execute("select melding, konto, message_id, dato, fra, emne, vedlegg, tekst from post where rad=?", (rad,)).fetchone()
                if not p or kontoer and p[1] not in kontoer or har and not p[6]:
                    continue
                nokkel = p[2] or f"kopi:{p[1]}:{p[0]}"
                if nokkel not in treff and len(treff) == maks:
                    ut["neste"] = str(forrige)
                    break
                sted = self._sted(p[0], p[1])
                forrige = rad
                if nokkel in treff:     # samme e-post i en konto til: ett treff, to steder
                    treff[nokkel]["steder"].append(sted)
                    continue
                til, = self.db.execute("select til from kopi.melding where id=?", (p[0],)).fetchone() or ("",)
                stykke, fil = hvor(p[7], normaliser(" ".join(x or "" for x in (p[5], p[4], til))), soketeksten)
                treff[nokkel] = {"nr": p[0], "messageId": p[2], "konto": p[1], "dato": p[3], "fra": p[4], "emne": p[5], "utdrag": stykke, "iVedlegg": fil,
                                 "vedlegg": json.loads(p[6]) if p[6] else [], "steder": [sted]}
        except sqlite3.OperationalError as e:
            if "interrupt" not in str(e):
                raise
            ut["ufullstendig"], ut["neste"] = True, str(forrige) if forrige is not None else None
        ut["treff"], ut["ms"] = list(treff.values()), round((time.monotonic() - start) * 1000)
        return ut
