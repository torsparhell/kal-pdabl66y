"""Kopien på disk: én .eml-fil per e-post (åpnes i alle e-postprogrammer) og kopi.sqlite med oversikten.

data/<konto>/<år>/<måned>/<dato>-<klokkeslett>-<avtrykk>.eml   nøyaktig de bytene serveren har
data/<konto>/oversikt.csv                                        lista til Excel
data/kopi.sqlite                                                 hvilke mapper hver e-post ligger i
data/kopi-forrige.sqlite                                         reserven av den, fra forrige kjøring

Filnavnene har bare bokstaver, tall og bindestrek, og stiene i databasen er relative med «/», så datamappa kan
kopieres til en annen maskin og virke der. Ingenting i denne fila sletter en .eml-fil.
"""
import csv
import hashlib
import os
import shutil
import sqlite3
import time
import uuid
from datetime import datetime, timezone
from email import policy
from email.parser import BytesHeaderParser
from email.utils import parsedate_to_datetime
from pathlib import Path

from .felles import Feil, rens, taalmodig

SKJEMA = """
create table if not exists info (id text primary key, verdi text) without rowid;
create table if not exists melding (
  id integer primary key, konto text not null, sha text not null, sti text not null, message_id text, dato integer not null,
  fra text, til text, emne text, storrelse integer not null, hentet integer not null, sjekket integer not null default 0,
  unique (konto, sha));
create index if not exists melding_mid on melding (message_id);
create index if not exists melding_sjekket on melding (sjekket);
-- Hvor e-posten finnes hos leverandøren. borte = da den forsvant derfra (kopien blir liggende).
create table if not exists kilde (
  konto text not null, mappe text not null, nr text not null, melding integer not null references melding, borte integer,
  primary key (konto, mappe, nr)) without rowid;
create index if not exists kilde_melding on kilde (melding);
create table if not exists etikett (melding integer not null, navn text not null, primary key (melding, navn)) without rowid;
"""


def _tekst(hode, felt):
    try:
        return rens(" ".join(str(hode.get(felt) or "").split())[:2000])
    except Exception:   # ødelagte hoder i gammel e-post skal aldri stoppe kopien
        return ""


def les_hode(raa, mottatt):
    """(message_id, dato, fra, til, emne). Datoen er den i e-posten; er den umulig, brukes serverens."""
    slutt = min((i for i in (raa.find(b"\r\n\r\n"), raa.find(b"\n\n")) if i >= 0), default=len(raa))
    try:
        hode = BytesHeaderParser(policy=policy.default).parsebytes(raa[:min(slutt, 1_000_000)] + b"\r\n\r\n")
    except Exception:
        hode = {}
    mid = _tekst(hode, "Message-ID").strip("<> ") or None
    dato = None
    try:
        dato = int(parsedate_to_datetime(_tekst(hode, "Date")).timestamp())
    except Exception:
        pass
    if dato is None or not 315532800 < dato < time.time() + 2 * 86400:
        dato = int(mottatt or time.time())
    til = ", ".join(t for t in (_tekst(hode, "To"), _tekst(hode, "Cc")) if t)
    return mid, max(0, dato), _tekst(hode, "From"), til, _tekst(hode, "Subject")


class Lager:
    def __init__(self, mappe, minste_ledig_gb=0, redd=False):
        self.mappe = Path(mappe)
        self.mappe.mkdir(parents=True, exist_ok=True)
        self.minste = minste_ledig_gb * 1e9
        self.fil, self.reddet = self.mappe / "kopi.sqlite", False
        if redd and not self.fil.exists() and (self.mappe / "kopi-forrige.sqlite").exists():      # borte: ellers ble det en tom, og så en tom reserve
            self._redd()
            return
        try:
            self._apne()
        except sqlite3.DatabaseError as e:
            if not redd or type(e) is not sqlite3.DatabaseError and "malformed" not in str(e):
                raise Feil("disk", f"Fikk ikke åpnet oversikten over kopien ({type(e).__name__})")
            self._redd()
            return
        # Tom oversikt, men reserven har e-poster: noe har laget en ny fil der oversikten var borte. Bruk reserven, ikke begynn på nytt
        if redd and not self.db.execute("select 1 from melding limit 1").fetchone() and self._i_reserven():
            self.db.close()
            self._redd()

    def _i_reserven(self):
        """Antall e-poster i reserven. 0 når den mangler eller ikke lar seg lese."""
        reserve = self.mappe / "kopi-forrige.sqlite"
        if not reserve.exists():
            return 0
        try:
            db = sqlite3.connect(reserve.resolve().as_uri() + "?mode=ro", uri=True)
            try:
                return db.execute("select count(*) from melding").fetchone()[0]
            finally:
                db.close()
        except sqlite3.Error:
            return 0

    def _apne(self):
        self.db = sqlite3.connect(self.fil, timeout=60)
        try:
            if self.db.execute("pragma quick_check").fetchone()[0] != "ok":
                raise sqlite3.DatabaseError("malformed")
            self.db.executescript(SKJEMA)
            self.db.execute("insert or ignore into info values ('kopi-id', ?)", (uuid.uuid4().hex,))
            self.db.commit()
        except Exception:
            self.db.close()
            raise

    def _redd(self):
        """Oversikten er ødelagt: legg den til side, bruk reserven, og ta inn e-postfilene reserven ikke kjenner. Finnes ingen reserve, bygges den
        av filene. E-postene røres ikke. Numrene kan være nye, så søkeindeksen må bygges på nytt (ny kopi-id)."""
        stempel = time.strftime("%Y%m%d-%H%M%S")
        for e in ("", "-journal", "-wal", "-shm"):
            f = Path(str(self.fil) + e)
            if f.exists():
                taalmodig(os.replace, f, self.mappe / f"kopi-odelagt-{stempel}.sqlite{e}")
        reserve = self.mappe / "kopi-forrige.sqlite"
        if reserve.exists():
            shutil.copyfile(reserve, self.fil)
        try:
            self._apne()
        except sqlite3.DatabaseError:       # reserven også
            taalmodig(os.replace, self.fil, self.mappe / f"kopi-odelagt-{stempel}-reserve.sqlite")
            self._apne()
        self.db.execute("update info set verdi=? where id='kopi-id'", (uuid.uuid4().hex,))
        self._ta_inn_ukjente()
        self.db.commit()
        self.reddet = True

    def _ta_inn_ukjente(self):
        kjente = {s for s, in self.db.execute("select sti from melding")}
        for f in self.mappe.glob("*/[0-9][0-9][0-9][0-9]/[0-9][0-9]/*.eml"):
            sti = f.relative_to(self.mappe).as_posix()
            if sti in kjente:
                continue
            try:
                raa, endret = f.read_bytes(), f.stat().st_mtime
            except OSError:
                continue
            if raa and hashlib.sha256(raa).hexdigest()[:16] == f.stem[-16:]:       # ellers er fila skadet
                self._ny_rad(sti.partition("/")[0], hashlib.sha256(raa).hexdigest(), sti, les_hode(raa, endret), len(raa))

    def _ny_rad(self, konto, sha, sti, hode, storrelse):
        naa = int(time.time())
        return self.db.execute(
            "insert or ignore into melding (konto, sha, sti, message_id, dato, fra, til, emne, storrelse, hentet, sjekket) "
            "values (?,?,?,?,?,?,?,?,?,?,?)", (konto, sha, sti, *hode, storrelse, naa, naa)).lastrowid

    def ta_reserve(self):
        """Kalles når kjøringen er ferdig. Hele reserven eller den gamle."""
        ny = self.mappe / "kopi-forrige.ny"
        try:
            ny.unlink(missing_ok=True)
            ut = sqlite3.connect(ny)
            try:
                self.db.commit()
                self.db.backup(ut)
            finally:
                ut.close()
            taalmodig(os.replace, ny, self.mappe / "kopi-forrige.sqlite")
        except OSError as e:
            raise Feil("disk", f"Fikk ikke skrevet reserven av oversikten ({type(e).__name__})")

    def lukk(self):
        self.db.commit()
        self.db.close()

    def sjekk_plass(self):
        if shutil.disk_usage(self.mappe).free < self.minste:
            raise Feil("plass", f"Mindre enn {self.minste / 1e9:.0f} GB ledig på disken. Hentingen er stoppet, kopien er hel.")

    def legg_inn(self, konto, raa, mottatt, plasser):
        """Lagrer e-posten (hvis den ikke finnes fra før) og hvor den ligger: plasser = [(mappe, nr), …]."""
        if not raa:
            raise Feil("server", "Serveren sendte en tom e-post")
        sha = hashlib.sha256(raa).hexdigest()
        rad = self.db.execute("select id, sti from melding where konto=? and sha=?", (konto, sha)).fetchone()
        if rad:
            mid, sti = rad
            if not self._hel(sti, len(raa)):
                self._skriv(sti, raa)
        else:
            hode = les_hode(raa, mottatt)
            t = datetime.fromtimestamp(hode[1], timezone.utc)
            sti = f"{konto}/{t:%Y}/{t:%m}/{t:%Y%m%d-%H%M%S}-{sha[:16]}.eml"
            if not self._hel(sti, len(raa)):
                self._skriv(sti, raa)
            mid = self._ny_rad(konto, sha, sti, hode, len(raa))
        self.db.executemany(
            "insert into kilde (konto, mappe, nr, melding) values (?,?,?,?) "
            "on conflict do update set melding=excluded.melding, borte=null",
            [(konto, m, str(n), mid) for m, n in plasser])
        return not rad

    def _hel(self, sti, storrelse):
        try:
            return (self.mappe / sti).stat().st_size == storrelse
        except OSError:
            return False

    def _skriv(self, sti, raa):
        """Hele fila eller ingenting: skrives ved siden av og byttes inn, så strømbrudd aldri gir en halv e-post."""
        fil = self.mappe / sti
        try:
            fil.parent.mkdir(parents=True, exist_ok=True)
            ny = fil.with_suffix(".ny")
            with open(ny, "wb") as f:
                f.write(raa)
                f.flush()
                os.fsync(f.fileno())
            os.replace(ny, fil)
        except OSError as e:
            raise Feil("disk", f"Fikk ikke skrevet til datamappa ({type(e).__name__} {e.errno})")

    def har(self, konto, mappe):
        return {n for n, in self.db.execute("select nr from kilde where konto=? and mappe=?", (konto, mappe))}

    def oppdater_borte(self, konto, mappe, paa_serveren):
        """Merker det som er slettet eller flyttet hos leverandøren. Filene røres ikke."""
        naa = int(time.time())
        rader = self.db.execute("select nr, borte from kilde where konto=? and mappe=?", (konto, mappe)).fetchall()
        self.db.executemany("update kilde set borte=? where konto=? and mappe=? and nr=?",
                            [(naa, konto, mappe, n) for n, b in rader if b is None and n not in paa_serveren]
                            + [(None, konto, mappe, n) for n, b in rader if b is not None and n in paa_serveren])
        self.db.commit()

    def mapper(self, konto):
        return [m for m, in self.db.execute("select distinct mappe from kilde where konto=?", (konto,))]

    def sett_etiketter(self, konto, mappe, etiketter):
        """Gmail: etiketter = {navn: {nr, …}} fra serveren. Beholder de siste kjente for e-post som er borte."""
        nr_til_id = dict(self.db.execute("select nr, melding from kilde where konto=? and mappe=? and borte is null", (konto, mappe)))
        self.db.execute("delete from etikett where melding in (select melding from kilde where konto=? and mappe=? and borte is null)",
                        (konto, mappe))
        self.db.executemany("insert or ignore into etikett values (?,?)",
                            ((nr_til_id[n], navn) for navn, nr in etiketter.items() for n in nr if n in nr_til_id))
        self.db.commit()

    def kontroller_filer(self, antall=3000):
        """Alle filene skal finnes med riktig størrelse, og de som er lengst siden sist, leses og kontrolleres mot avtrykket.
        En skadet e-post glemmes i oversikten, så den hentes på nytt hvis den fortsatt finnes hos leverandøren."""
        skadet = []
        for mid, sti, st, sha in self.db.execute("select id, sti, storrelse, sha from melding").fetchall():
            if not self._hel(sti, st) and not self._sett_tilbake(sti, sha):
                skadet.append(mid)
        naa = int(time.time())
        rader = self.db.execute("select id, sti, sha from melding order by sjekket limit ?", (antall,)).fetchall()
        gode = []
        for mid, sti, sha in rader:
            try:
                with open(self.mappe / sti, "rb") as f:
                    lik = hashlib.file_digest(f, "sha256").hexdigest() == sha
            except PermissionError:
                continue        # holdt av et annet program (virusprogrammet) akkurat nå: ikke skadet. Tas neste gang
            except OSError:
                lik = False
            (gode if lik else skadet).append(mid)
        self.db.executemany("update melding set sjekket=? where id=?", [(naa, m) for m in gode])
        # Skadde filer legges til side, så hentingen skriver en ny. De slettes aldri.
        lagt_bort = []
        for m in sorted(set(skadet)):
            sti = self.mappe / self.db.execute("select sti from melding where id=?", (m,)).fetchone()[0]
            try:
                if sti.exists():
                    os.replace(sti, sti.with_suffix(".skadet"))
            except PermissionError:
                continue        # lar seg ikke flytte nå: står urørt til neste kjøring, og stopper ikke de andre kontoene
            except OSError as e:
                raise Feil("disk", f"Fikk ikke lagt en skadet fil til side ({type(e).__name__} {e.errno})")
            lagt_bort.append(m)
        self.db.executemany("delete from kilde where melding=? and borte is null", [(m,) for m in lagt_bort])
        self.db.commit()
        return lagt_bort

    def _sett_tilbake(self, sti, sha):
        """En fil som ble lagt til side som skadet, men som stemmer med avtrykket (den var bare holdt av et annet program da), er hel."""
        fil = self.mappe / sti
        lagt_bort = fil.with_suffix(".skadet")
        try:
            if fil.exists() or not lagt_bort.exists():
                return False
            with open(lagt_bort, "rb") as f:
                if hashlib.file_digest(f, "sha256").hexdigest() != sha:
                    return False
            os.replace(lagt_bort, fil)
            return True
        except OSError:
            return False

    def fortsatt_skadet(self, ider):
        """Hvor mange av de skadde som ikke lot seg hente på nytt."""
        return sum(not self._hel(*self.db.execute("select sti, storrelse from melding where id=?", (m,)).fetchone()) for m in ider)

    def antall(self, konto):
        return self.db.execute("select count(*), coalesce(sum(storrelse),0) from melding where konto=?", (konto,)).fetchone()

    def skriv_oversikt(self, konto):
        """oversikt.csv: leses uten programmet, for eksempel i Excel."""
        def trygg(s):   # Excel skal ikke tolke et emne som en formel
            s = s or ""
            return "'" + s if s[:1] in "=+-@\t\r" else s
        fil = self.mappe / konto / "oversikt.csv"
        fil.parent.mkdir(parents=True, exist_ok=True)
        ny = fil.with_suffix(".ny")
        with open(ny, "w", encoding="utf-8-sig", newline="") as f:
            w = csv.writer(f, delimiter=";")
            w.writerow(["Dato (UTC)", "Fra", "Til", "Emne", "Mapper", "Slettet i postkassen", "Fil"])
            for dato, fra, til, emne, sti, mapper, etiketter, igjen in self.db.execute("""
                select dato, fra, til, emne, sti,
                  (select group_concat(mappe, ', ') from (select distinct mappe from kilde k where k.melding=m.id and mappe<>'*' order by borte is null desc)),
                  (select group_concat(navn, ', ') from etikett e where e.melding=m.id),
                  (select count(*) from kilde k where k.melding=m.id and borte is null)
                from melding m where konto=? order by dato desc""", (konto,)):
                w.writerow([f"{datetime.fromtimestamp(dato, timezone.utc):%Y-%m-%d %H:%M}", trygg(fra), trygg(til), trygg(emne),
                            trygg(mapper or etiketter), "" if igjen else "ja", sti.partition("/")[2]])
        try:
            os.replace(ny, fil)
        except PermissionError:   # åpen i Excel: prøves igjen neste dag
            ny.unlink(missing_ok=True)
