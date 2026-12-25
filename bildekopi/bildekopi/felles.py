"""Oppsettfila, loggen, låsen og feilkodene. Ingen stier i koden: alt står i oppsett.json."""
import json
import os
import sys
from datetime import datetime
from pathlib import Path

WINDOWS = sys.platform == "win32"

# Det eneste som sendes til vakta, sammen med antall. Aldri filnavn eller fri tekst.
KODER = ("ok", "delvis", "ikke-funnet", "tom", "icloud", "c-full", "plass", "disk", "sperre", "feil")


class Feil(Exception):
    def __init__(self, kode, tekst):
        assert kode in KODER
        super().__init__(tekst)
        self.kode = kode


def lang(sti):
    """Full sti som tåler mer enn 260 tegn på Windows."""
    p = os.path.abspath(sti)
    if WINDOWS and not p.startswith("\\\\"):
        p = "\\\\?\\" + p
    return Path(p)


class Oppsett:
    def __init__(self, fil):
        self.fil = Path(fil).resolve()
        try:
            self.data = d = json.loads(self.fil.read_text("utf-8-sig"))
        except FileNotFoundError:
            raise Feil("feil", f"Finner ikke oppsettfila {self.fil}")
        self.rot = lang(self.fil.parent)
        self.kilde = d.get("kilde") or None                    # tom = finn iCloud-mappa selv
        self.minste_kilde = float(d.get("minsteLedigKildeGB", 12)) * 1e9
        self.minste_kopi = float(d.get("minsteLedigKopiGB", 40)) * 1e9
        self.vent_min = float(d.get("ventPaaPlassMin", 60))
        self.maks_mbit = float(d.get("maksMbit", 0))
        self.sperre = {"endret": 200, "endretProsent": 5, "borte": 1000, "borteProsent": 25, "ukjentType": 50,
                       "uleselig": 50, "kopiSkadet": 50, **(d.get("sperre") or {})}
        self.vakt = d.get("vakt") or {}


class Logg:
    """logg.txt: tider, antall og feiltyper. Aldri filnavn."""

    def __init__(self, mappe, maks=2_000_000):
        self.fil = Path(mappe) / "logg.txt"
        self.fil.parent.mkdir(parents=True, exist_ok=True)
        if self.fil.exists() and self.fil.stat().st_size > maks:
            os.replace(self.fil, self.fil.with_name("logg-forrige.txt"))

    def __call__(self, tekst):
        linje = f"{datetime.now():%Y-%m-%d %H:%M:%S}  {tekst}"
        with open(self.fil, "a", encoding="utf-8") as f:
            f.write(linje + "\n")
        if sys.stdout is not None:   # pythonw har ingen skjerm
            try:
                print(linje, flush=True)
            except (OSError, UnicodeError):
                pass


class EnOmGangen:
    """Bare én kjøring om gangen. Låsen slippes av systemet selv hvis programmet stopper brått."""

    def __init__(self, fil):
        self.fil = Path(fil)

    def __enter__(self):
        self.fil.parent.mkdir(parents=True, exist_ok=True)
        self.f = open(self.fil, "a+b")
        try:
            if WINDOWS:
                import msvcrt
                self.f.seek(0)
                msvcrt.locking(self.f.fileno(), msvcrt.LK_NBLCK, 1)
            else:
                import fcntl
                fcntl.flock(self.f, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError:
            self.f.close()
            raise Feil("feil", "Kopieringen går allerede. Denne stopper.")
        return self

    def __exit__(self, *_):
        self.f.close()


def lav_prioritet():
    """Andre programmer (spill) går alltid foran."""
    try:
        if WINDOWS:
            import ctypes
            k = ctypes.windll.kernel32
            k.GetCurrentProcess.restype = ctypes.c_void_p
            k.SetPriorityClass(ctypes.c_void_p(k.GetCurrentProcess()), 0x40)   # IDLE_PRIORITY_CLASS
        else:
            os.nice(15)
    except Exception:
        pass
