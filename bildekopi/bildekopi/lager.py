"""Kopien på disk.

bilder/<år>/<måned>/<originalt navn>   filene, skrivebeskyttet, med de samme tidsstemplene
liste/bildekopi.sqlite og liste.csv    SHA-256 av hver fil, og hvor den lå i iCloud
skadet/                                kopier som ikke lenger stemte med avtrykket
arbeid/                                halvferdige filer, tømmes ved hver start

Ingenting her sletter eller overskriver noe i bilder/. Stiene i lista er relative med «/», og hver fil er kjent på avtrykket,
så mappa kan flyttes, og en annen konto kan ta over skrivingen senere uten at noe kopieres på nytt.
"""
import csv
import errno
import hashlib
import mmap
import os
import re
import shutil
import sqlite3
import time
import uuid
from datetime import datetime
from pathlib import Path

from . import bilde
from .felles import WINDOWS, Feil

SKJEMA = """
create table if not exists info (id text primary key, verdi text) without rowid;
create table if not exists fil (
  id integer primary key, sha text not null unique, sti text not null unique, storrelse integer not null, tatt text not null,
  kopiert integer not null, sjekket integer not null default 0, tilstand text not null default 'ok', lesbar integer);
create index if not exists fil_sjekket on fil (sjekket);
-- Det som ligger (eller lå) i iCloud-mappa. borte = da det forsvant derfra. Kopien blir liggende.
create table if not exists kilde (
  rel text primary key, storrelse integer not null, mtime integer not null, fil integer not null references fil, borte integer) without rowid;
-- Alle utgavene en fil i iCloud har hatt
create table if not exists utgave (rel text not null, fil integer not null, sett integer not null, primary key (rel, fil)) without rowid;
-- Filer vi har fått iCloud til å laste ned til C:, og som ikke er bekreftet borte derfra ennå
create table if not exists hentet (rel text primary key) without rowid;
"""


def _full(e):
    return e.errno == errno.ENOSPC or getattr(e, "winerror", None) in (39, 112)


def diskfeil(e):
    if _full(e):
        return Feil("plass", "Disken med kopien er full. Kopien er hel, og resten tas når det er plass")
    return Feil("disk", f"Fikk ikke skrevet til kopien ({type(e).__name__} {getattr(e, 'winerror', None) or e.errno})")


def _kast(ny):
    """Fjerner en av våre egne midlertidige filer i arbeid/ (den kan alt være skrivebeskyttet)."""
    if ny.exists():
        os.chmod(ny, 0o666)
        ny.unlink()


def avtrykk(sti):
    """SHA-256 lest fra selve disken, ikke fra hurtigminnet til Windows."""
    h = hashlib.sha256()
    if not WINDOWS:
        with open(sti, "rb") as f:
            return hashlib.file_digest(f, "sha256").hexdigest()
    import ctypes
    import msvcrt
    k = ctypes.WinDLL("kernel32", use_last_error=True)
    k.CreateFileW.restype = ctypes.c_void_p
    k.CreateFileW.argtypes = [ctypes.c_wchar_p, ctypes.c_uint32, ctypes.c_uint32, ctypes.c_void_p, ctypes.c_uint32, ctypes.c_uint32, ctypes.c_void_p]
    # Les, alle får lese samtidig, må finnes, NO_BUFFERING | SEQUENTIAL_SCAN
    n = k.CreateFileW(str(sti), 0x80000000, 7, None, 3, 0x20000000 | 0x08000000, None)
    if n == ctypes.c_void_p(-1).value:
        raise ctypes.WinError(ctypes.get_last_error())
    with os.fdopen(msvcrt.open_osfhandle(n, os.O_RDONLY | os.O_BINARY), "rb", buffering=0) as f:
        m = mmap.mmap(-1, 1 << 20)      # NO_BUFFERING krever en buffer som er rettet inn etter sidene i minnet
        with memoryview(m) as v:
            while True:
                n = f.readinto(v)
                h.update(v[:n])
                if n < len(v):
                    break
        m.close()
    return h.hexdigest()


def _sett_laget(sti, ns):
    """Tidspunktet fila ble laget. os.utime tar bare «endret»."""
    import ctypes
    from ctypes import wintypes
    k = ctypes.windll.kernel32
    k.CreateFileW.restype = ctypes.c_void_p
    n = ctypes.c_void_p(k.CreateFileW(ctypes.c_wchar_p(str(sti)), 0x100, 7, None, 3, 0, None))
    if n.value == ctypes.c_void_p(-1).value:
        return
    t = ns // 100 + 116444736000000000
    k.SetFileTime(n, ctypes.byref(wintypes.FILETIME(t & 0xFFFFFFFF, t >> 32)), None, None)
    k.CloseHandle(n)


def trygt_navn(navn):
    navn = re.sub(r'[\x00-\x1f<>:"/\\|?*]', "_", navn).rstrip(". ") or "uten navn"
    stamme, e = os.path.splitext(navn)
    if re.fullmatch(r"(?i)con|prn|aux|nul|(com|lpt)\d", stamme):
        stamme += "_"
    return stamme[:200 - len(e)] + e


class Lager:
    def __init__(self, rot):
        self.rot = Path(rot)
        self.bilder, self.liste, self.skadet, self.arbeid = (self.rot / m for m in ("bilder", "liste", "skadet", "arbeid"))
        try:
            for m in (self.bilder, self.liste, self.skadet, self.arbeid):
                m.mkdir(parents=True, exist_ok=True)
            for f in self.arbeid.glob("*.ny"):     # bare våre egne halvferdige filer etter et avbrudd
                _kast(f)
        except OSError as e:
            raise diskfeil(e)
        self.fil, self.reserve = self.liste / "bildekopi.sqlite", self.liste / "bildekopi-forrige.sqlite"
        self.reddet = False
        try:
            if not self.fil.exists() and self.reserve.exists():      # lista er borte: bruk reserven, ikke en tom liste
                self._redd()
                return
            try:
                self._apne()
            except sqlite3.DatabaseError as e:
                if isinstance(e, sqlite3.OperationalError) and "malformed" not in str(e):
                    raise Feil("disk", "Fikk ikke åpnet lista over kopien")
                # Lista er ødelagt: legg den til side og bruk gårsdagens. Det som mangler i den, finnes igjen av ta_opp_ukjente
                self._redd()
                return
            # Tom liste, men reserven har bilder: noe har laget en ny fil der lista var borte
            if not self.db.execute("select 1 from fil limit 1").fetchone() and self._i_reserven():
                self.db.close()
                self._redd()
        except OSError as e:
            raise diskfeil(e)

    def _redd(self):
        """Legger lista til side (den slettes aldri) og bruker reserven. Er reserven også ødelagt, lages en ny liste av filene i bilder/."""
        stempel = time.time_ns()
        for e in ("", "-journal", "-wal", "-shm"):
            f = Path(str(self.fil) + e)
            if f.exists():
                os.rename(f, self.skadet / f"bildekopi-{stempel}.sqlite{e}")
        if self.reserve.exists():
            shutil.copyfile(self.reserve, self.fil)
        try:
            self._apne()
        except sqlite3.DatabaseError as e:
            if isinstance(e, sqlite3.OperationalError) and "malformed" not in str(e):
                raise Feil("disk", "Fikk ikke åpnet lista over kopien")
            os.rename(self.fil, self.skadet / f"bildekopi-{stempel}-reserve.sqlite")
            self._apne()
        self.reddet = True

    def _i_reserven(self):
        """Antall filer i reserven. 0 når den mangler eller ikke lar seg lese."""
        if not self.reserve.exists():
            return 0
        try:
            db = sqlite3.connect(self.reserve.resolve().as_uri() + "?mode=ro", uri=True)
            try:
                return db.execute("select count(*) from fil").fetchone()[0]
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
        except Exception:
            self.db.close()
            raise

    def lukk(self):
        self.db.commit()
        self.db.close()

    def info(self, navn, verdi=None):
        if verdi is None:
            r = self.db.execute("select verdi from info where id=?", (navn,)).fetchone()
            return r[0] if r else None
        self.db.execute("insert or replace into info values (?,?)", (navn, str(verdi)))
        self.db.commit()

    def _hel(self, sti, storrelse):
        try:
            return os.path.getsize(self.bilder / sti) == storrelse
        except OSError:
            return False

    # ---- Inn i kopien ----
    def ta_imot(self, biter, st, navn, minste_ledig=0):
        """Skriver bitene til en midlertidig fil, leser den tilbake fra disken og setter den på plass.
        st = stat fra kilden. Gir (fil-id, ny). Feil fra kilden (OSError i «biter») går rett videre til den som kaller."""
        if shutil.disk_usage(self.rot).free - st.st_size < minste_ledig:
            raise Feil("plass", "For lite plass på disken med kopien. Kopien er hel, og resten tas når det er plass")
        ny = self.arbeid / f"{uuid.uuid4().hex}.ny"
        try:
            try:
                ut = open(ny, "xb")
            except OSError as e:
                raise diskfeil(e)
            h, n = hashlib.sha256(), 0
            with ut:
                for b in biter:
                    h.update(b)
                    n += len(b)
                    try:
                        ut.write(b)
                    except OSError as e:
                        raise diskfeil(e)
                try:
                    ut.flush()
                    os.fsync(ut.fileno())
                except OSError as e:
                    raise diskfeil(e)
            if n != st.st_size:
                raise OSError(errno.EIO, "kilden ga ikke hele fila")
            return self._sett_inn(ny, h.hexdigest(), st, navn)
        finally:
            if hasattr(biter, "close"):
                biter.close()                    # slipper fila i iCloud-mappa med en gang, ellers kan den ikke frigjøres
            try:
                _kast(ny)
            except OSError:
                pass

    def _sett_inn(self, ny, sha, st, navn):
        rad = self.db.execute("select id, sti, storrelse, tilstand from fil where sha=?", (sha,)).fetchone()
        if rad and rad[3] == "ok" and self._hel(rad[1], rad[2]):
            return rad[0], False
        try:
            if avtrykk(ny) != sha:
                raise Feil("disk", "Det som ble lest tilbake fra disken, var ikke det som ble skrevet. Disken kan være i ferd med å ryke")
            lesbar = bilde.lesbar(ny, navn)
            tatt = bilde.tatt(ny, st.st_mtime)
            os.utime(ny, ns=(st.st_mtime_ns, st.st_mtime_ns))
            if WINDOWS:
                _sett_laget(ny, st.st_birthtime_ns)
            os.chmod(ny, 0o444)
            sti = self._plasser(ny, rad[1] if rad else None, f"{tatt:%Y}/{tatt:%m}", trygt_navn(navn))
        except OSError as e:
            raise diskfeil(e)
        naa = int(time.time())
        if rad:
            self.db.execute("update fil set sti=?, tilstand='ok', sjekket=? where id=?", (sti, naa, rad[0]))
            fid = rad[0]
        else:
            fid = self.db.execute("insert into fil (sha, sti, storrelse, tatt, kopiert, sjekket, lesbar) values (?,?,?,?,?,?,?)",
                                  (sha, sti, st.st_size, f"{tatt:%Y-%m-%d %H:%M:%S}", naa, naa, lesbar)).lastrowid
        self.db.commit()
        return fid, True

    def _plasser(self, ny, forrige, mappe, navn):
        """Første ledige navn. Er navnet tatt, får den nye et tillegg; den gamle røres aldri."""
        stamme, e = os.path.splitext(navn)
        (self.bilder / mappe).mkdir(parents=True, exist_ok=True)
        forslag = ([forrige] if forrige else []) + [f"{mappe}/{navn}"] + [f"{mappe}/{stamme} ({i}){e}" for i in range(2, 10000)]
        for sti in forslag:
            mal = self.bilder / sti
            if os.path.lexists(mal) or self.db.execute("select 1 from fil where sti=? collate nocase and sti is not ?", (sti, forrige)).fetchone():
                continue
            try:
                mal.parent.mkdir(parents=True, exist_ok=True)
                os.rename(ny, mal)              # på Windows feiler denne hvis navnet finnes. Aldri os.replace
                return sti
            except FileExistsError:
                continue
        raise Feil("disk", "Fant ikke noe ledig filnavn")

    def koble(self, rel, st, fil):
        self.db.execute("insert into kilde (rel, storrelse, mtime, fil) values (?,?,?,?) on conflict do update set "
                        "storrelse=excluded.storrelse, mtime=excluded.mtime, fil=excluded.fil, borte=null", (rel, st.st_size, st.st_mtime_ns, fil))
        self.db.execute("insert or ignore into utgave values (?,?,?)", (rel, fil, int(time.time())))
        self.db.commit()

    # ---- Kontroll ----
    def kontroller(self, antall, sperre):
        """Alle filene skal finnes med riktig størrelse, og de som er lengst siden sist, leses fra disken mot avtrykket.
        Skadde legges i skadet/, og hentes på nytt fra iCloud hvis originalen finnes der. Er mange borte eller endret på én
        gang, er det noe annet enn en sliten disk: da røres ingenting."""
        rader = self.db.execute("select id, sti, storrelse, sha from fil where tilstand='ok' order by sjekket").fetchall()
        feil = {r[0]: r[1] for r in rader if not self._hel(r[1], r[2])}
        gode = []
        for fid, sti, _, sha in [r for r in rader if r[0] not in feil][:antall]:
            try:
                if avtrykk(self.bilder / sti) == sha:
                    gode.append(fid)
                else:
                    feil[fid] = sti
            except PermissionError:
                pass                            # åpen i et annet program: tas neste gang
            except OSError:
                feil[fid] = sti
            if len(feil) >= sperre:
                break
        if len(feil) >= sperre:
            raise Feil("sperre", f"{len(feil)} eller flere kopier er borte eller endret på én gang. Ingenting er rørt")
        naa = int(time.time())
        self.db.executemany("update fil set sjekket=? where id=?", [(naa, f) for f in gode])
        for fid, sti in feil.items():
            fra, til = self.bilder / sti, self.skadet / f"{sti}.{naa}"
            if fra.exists():
                try:
                    til.parent.mkdir(parents=True, exist_ok=True)
                    os.rename(fra, til)
                except OSError as e:
                    raise diskfeil(e)
            self.db.execute("update fil set tilstand=? where id=?", ("skadet" if til.exists() else "borte", fid))
            self.db.commit()
        self.db.commit()
        return len(feil), len(gode)

    def ta_opp_ukjente(self):
        """Filer i bilder/ som ikke står i lista: et avbrudd rett før lista ble skrevet, eller en liste som måtte reddes."""
        kjente = {s.lower() for s, in self.db.execute("select sti from fil where tilstand='ok'")}
        nye = 0
        for mappe, _, navn in os.walk(self.bilder):
            for n in navn:
                p = Path(mappe) / n
                sti = p.relative_to(self.bilder).as_posix()
                if sti.lower() in kjente or bilde.endelse(n) not in bilde.KJENTE:
                    continue
                try:
                    lesbar, sha, st = bilde.lesbar(p, n), avtrykk(p), p.stat()
                except OSError:
                    continue
                rad = self.db.execute("select id, tilstand from fil where sha=?", (sha,)).fetchone()
                if rad and rad[1] != "ok":
                    self.db.execute("update fil set sti=?, tilstand='ok' where id=?", (sti, rad[0]))
                elif not rad and lesbar is not False and not self.db.execute("select 1 from fil where sti=?", (sti,)).fetchone():
                    self.db.execute("insert into fil (sha, sti, storrelse, tatt, kopiert, sjekket, lesbar) values (?,?,?,?,?,?,?)",
                                    (sha, sti, st.st_size, f"{bilde.tatt(p, st.st_mtime):%Y-%m-%d %H:%M:%S}", int(time.time()), int(time.time()), lesbar))
                else:
                    continue
                nye += 1
        self.db.commit()
        return nye

    # ---- Oversikt ----
    def tall(self):
        en = lambda s: self.db.execute(s).fetchone()[0]
        return {
            "kopi": en("select count(*) from fil where tilstand='ok'"),
            "byte": en("select coalesce(sum(storrelse),0) from fil where tilstand='ok'"),
            "borte": en("select count(*) from kilde where borte is not null"),
            "uleselig": en("select count(*) from fil where tilstand='ok' and lesbar=0"),
            "tapt": en("select count(*) from fil where tilstand<>'ok'"),
        }

    def skriv_liste(self):
        """liste.csv til Excel, og gårsdagens liste som reserve. False når reserven ikke lot seg skrive."""
        ny = self.arbeid / "liste.ny"
        try:
            with open(ny, "w", encoding="utf-8-sig", newline="") as f:
                w = csv.writer(f, delimiter=";")
                w.writerow(["Fil", "Tatt", "Byte", "SHA-256", "Tilstand", "Kan leses", "Navn i iCloud", "Slettet i iCloud"])
                for r in self.db.execute("""
                    select sti, tatt, storrelse, sha, tilstand, case lesbar when 1 then 'ja' when 0 then 'NEI' else 'ikke sjekket' end,
                      (select group_concat(rel, ', ') from utgave u where u.fil=f.id),
                      case when exists (select 1 from kilde k where k.fil=f.id and borte is null) then ''
                           when exists (select 1 from kilde k where k.fil=f.id) then 'ja' else 'eldre utgave' end
                    from fil f order by tatt desc"""):
                    w.writerow(["'" + c if isinstance(c, str) and c[:1] in ("=", "+", "-", "@") else c for c in r])
            os.replace(ny, self.liste / "liste.csv")
        except PermissionError:                  # åpen i Excel: prøves igjen neste gang
            pass
        except OSError as e:
            raise diskfeil(e)
        kopi = self.arbeid / "sqlite.ny"
        try:
            with sqlite3.connect(kopi) as k:
                self.db.backup(k)
            k.close()
            os.replace(kopi, self.reserve)
            return True
        except (OSError, sqlite3.Error):
            return False
