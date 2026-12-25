"""Oppsettfila, loggen og feilkodene. Ingen stier, adresser eller maskinnavn i koden: alt står i oppsett.json."""
import json
import os
import re
import sys
import threading
import time
from datetime import datetime
from pathlib import Path

WINDOWS = sys.platform == "win32"

# Det eneste som sendes til vakta. Aldri fri tekst, emner eller mappenavn.
KODER = ("ok", "logg-inn", "nett", "server", "plass", "disk", "delvis", "feil", "beeper-av", "gammel-beeper", "lest")    # de tre siste: bare meldinger


class Feil(Exception):
    """En feil med kode fra KODER og en norsk forklaring uten e-postinnhold."""

    def __init__(self, kode, tekst):
        assert kode in KODER
        super().__init__(tekst)
        self.kode = kode


class Oppsett:
    """oppsett.json. Relative mapper regnes fra mappa fila ligger i, så alt kan flyttes samlet."""

    def __init__(self, fil):
        self.fil = Path(fil).resolve()
        try:
            self.data = json.loads(self.fil.read_text("utf-8-sig"))
        except FileNotFoundError:
            raise Feil("feil", f"Finner ikke oppsettfila {self.fil}")
        self.datamappe = self._mappe("datamappe", "data")
        self.nokkelmappe = self._mappe("nokkelmappe", "nokler")
        self.loggmappe = self._mappe("loggmappe", "logg")
        self.minste_ledig_gb = float(self.data.get("minsteLedigGB", 20))
        self.maks_mbit = float(self.data.get("maksMbit", 40))
        self.samtidige = max(1, int(self.data.get("samtidige", 3)))
        self.indeks = bool(self.data.get("indeks", False))
        self.tjeneste = self.data.get("tjeneste") or {}
        self.vakt = self.data.get("vakt") or {}
        self.kontoer = self.data.get("kontoer") or []
        self.meldinger = self.data.get("meldinger") or {}
        for k in self.kontoer:
            if not re.fullmatch(r"[a-z0-9-]{1,30}", k.get("navn", "")) or k.get("type") not in ("gmail", "imap"):
                raise Feil("feil", "En konto i oppsett.json mangler gyldig navn (små bokstaver) eller type (gmail/imap)")

    def _mappe(self, felt, standard):
        p = Path(self.data.get(felt) or standard)
        return p if p.is_absolute() else self.fil.parent / p

    def lagre(self):
        """Hele fila eller ingenting."""
        ny = self.fil.with_suffix(".ny")
        ny.write_text(json.dumps(self.data, indent=2, ensure_ascii=False), "utf-8")
        os.replace(ny, self.fil)

    def konto(self, navn):
        for k in self.kontoer:
            if k["navn"] == navn:
                return k
        raise Feil("feil", f"Fant ingen konto som heter {navn} i oppsett.json")


MAL_FOER_1_3 = ("gmail", "sparhell")      # kontoene i malen før oppsettfila husket hvilke den hadde fått tilbud om


def ta_med_nye_kontoer(data, mal):
    """Legger kontoer som er kommet til i malen, inn i et oppsett som finnes fra før. Alt annet i oppsettet står urørt.
    «malkontoer» husker dem som alt er lagt til, så en konto Tor har tatt bort, ikke kommer tilbake.
    "nyeKontoer": false slår det av (prøveoppsettene). Svarer med om oppsettet er endret."""
    if data.get("nyeKontoer") is False:
        return False
    kjente = data.get("malkontoer", list(MAL_FOER_1_3))
    kontoer = data.setdefault("kontoer", [])
    navn, adresser = {k.get("navn") for k in kontoer}, {str(k.get("bruker", "")).lower() for k in kontoer}
    nye = [k for k in mal["kontoer"] if k["navn"] not in kjente and k["navn"] not in navn and k["bruker"].lower() not in adresser]
    kontoer += nye
    alle = list(dict.fromkeys([*kjente, *(k["navn"] for k in mal["kontoer"])]))
    endret = bool(nye) or alle != data.get("malkontoer")
    data["malkontoer"] = alle
    if "meldinger" not in data and "meldinger" in mal:      # fra 1.4.0
        data["meldinger"], endret = mal["meldinger"], True
    return endret


HALVE = re.compile("[\ud800-\udfff]")


def rens(x):
    """Halve emojier (et tegn som er kuttet på midten) kan verken lagres eller skrives til fil. De byttes med �, også inne i lister og oppslag."""
    if isinstance(x, str):
        return HALVE.sub("\ufffd", x)
    if isinstance(x, list):
        return [rens(v) for v in x]
    if isinstance(x, dict):
        return {rens(k): rens(v) for k, v in x.items()}
    return x


def sted(e):
    """Hvor i koden en uventet feil kom. Aldri feilteksten, den kan inneholde noe privat."""
    t = e.__traceback__
    while t.tb_next:
        t = t.tb_next
    return f"{t.tb_frame.f_code.co_name}:{t.tb_lineno}"


class Logg:
    """logg.txt: tider, antall og feiltyper. Aldri emner, avsendere, mappenavn eller nøkler."""

    def __init__(self, mappe, maks=2_000_000):
        self.fil = Path(mappe) / "logg.txt"
        self.fil.parent.mkdir(parents=True, exist_ok=True)
        self._las = threading.Lock()
        if self.fil.exists() and self.fil.stat().st_size > maks:
            os.replace(self.fil, self.fil.with_name("logg-forrige.txt"))

    def __call__(self, tekst):
        linje = f"{datetime.now():%Y-%m-%d %H:%M:%S}  {tekst}"
        with self._las:
            with open(self.fil, "a", encoding="utf-8") as f:
                f.write(linje + "\n")
            if sys.stdout is not None:   # pythonw har ingen skjerm
                try:
                    print(linje, flush=True)
                except (OSError, UnicodeError):
                    pass


class Brems:
    """Holder hentingen under et antall Mbit/s, så spill og strømming ikke merker den."""

    def __init__(self, maks_mbit):
        self.per_sek = maks_mbit * 125_000
        self.klar = time.monotonic()

    def brukt(self, antall):
        if self.per_sek <= 0:
            return
        self.klar = max(self.klar, time.monotonic()) + antall / self.per_sek
        vent = self.klar - time.monotonic()
        if vent > 0.05:
            time.sleep(min(vent, 60))


class EnOmGangen:
    """Bare én henting om gangen. Låsen slippes av systemet selv hvis programmet stopper brått."""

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
            raise Feil("feil", "En henting går allerede. Denne stopper.")
        return self

    def __exit__(self, *_):
        self.f.close()


def taalmodig(gjor, *a, **k):
    """Fila kan være åpen et øyeblikk (søketjenesten, virusprogrammet), og da nekter Windows å flytte eller slette den."""
    for forsok in range(20):
        try:
            return gjor(*a, **k)
        except PermissionError:
            if forsok == 19:
                raise
            time.sleep(0.5)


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
