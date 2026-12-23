"""iCloud-mappa på Windows. BARE LESING.

Sletting og endring i denne mappa går videre til iCloud og alle enhetene (iCloud for Windows 14 og nyere). Derfor finnes
det ingen kode her som sletter, flytter, omdøper eller skriver i den, og tester/test_bildekopi.py leser denne fila og stopper
hvis noen legger det til. Det eneste som settes, er merket «ikke behold på denne enheten» (det samme som «Free up space» i
Filutforsker og «attrib +U»). iCloud fjerner da innholdet fra C:, og bildet blir liggende i iCloud.
"""
import os
from pathlib import Path

from .felles import WINDOWS, Feil, lang

OFFLINE, RECALL_OPEN, PINNED, UNPINNED, RECALL_DATA = 0x1000, 0x40000, 0x80000, 0x100000, 0x400000
BARE_I_SKYEN = OFFLINE | RECALL_OPEN | RECALL_DATA
BEHOLD = 0x1 | 0x2 | 0x4 | 0x20 | 0x2000   # skrivebeskyttet, skjult, system, arkiv, ikke indeksert: skal stå som de er
HOPP_OVER = {"desktop.ini", "thumbs.db", ".ds_store"}
HJELP = ("Finner ikke iCloud-bildene på denne PC-en. Åpne iCloud for Windows, logg inn, trykk på pilen ved Photos (Bilder), "
         "slå på iCloud Photos og trykk Done. Kopieringen prøver igjen av seg selv")


def vis_plassholdere():
    """Be Windows vise oss hvilke filer som bare ligger i skyen, i stedet for å skjule det."""
    if WINDOWS:
        try:
            import ctypes
            ctypes.WinDLL("ntdll").RtlSetProcessPlaceholderCompatibilityMode(ctypes.c_byte(2))   # PHCM_EXPOSE_PLACEHOLDERS
        except Exception:
            pass


def _fra_registeret():
    """Mappene skytjenestene har meldt inn til Windows for denne brukeren, og hvor «Pictures» ligger."""
    import winreg
    rot = r"SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\SyncRootManager"
    synk, bilder = [], []
    try:
        with winreg.OpenKey(winreg.HKEY_LOCAL_MACHINE, rot) as k:
            for i in range(winreg.QueryInfoKey(k)[0]):
                navn = winreg.EnumKey(k, i)
                if "icloud" not in navn.lower():
                    continue
                try:
                    with winreg.OpenKey(k, navn + r"\UserSyncRoots") as u:
                        synk += [winreg.EnumValue(u, j)[1] for j in range(winreg.QueryInfoKey(u)[1])]
                except OSError:
                    pass
    except OSError:
        pass
    try:
        with winreg.OpenKey(winreg.HKEY_CURRENT_USER, r"SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders") as k:
            bilder.append(os.path.expandvars(winreg.QueryValueEx(k, "My Pictures")[0]))
    except OSError:
        pass
    return [s for s in synk if isinstance(s, str)], bilder


def finn(oppsatt=None):
    """Mappa med iCloud-bildene. Flere treff: den med flest filer."""
    if oppsatt:
        p = lang(oppsatt)
        if not p.is_dir():
            raise Feil("ikke-funnet", "Mappa som står som kilde i oppsett.json finnes ikke")
        return p
    synk, bilder = _fra_registeret() if WINDOWS else ([], [])
    hjem = Path.home()
    mulige = [Path(s) for s in synk if "photo" in s.lower()]
    mulige += [Path(b) / "iCloud Photos" for b in bilder + [hjem / "Pictures", hjem, hjem / "OneDrive" / "Pictures"]]
    funnet = {}
    for m in mulige:
        # Selve biblioteket ligger i «Photos». «Shared» ved siden av er delte album, ofte andres bilder i lavere oppløsning
        m = m / "Photos" if (m / "Photos").is_dir() else m
        if m.is_dir():
            funnet[os.path.normcase(os.path.abspath(m))] = m
    if not funnet:
        raise Feil("ikke-funnet", HJELP)
    return lang(max(funnet.values(), key=lambda m: sum(1 for _ in filer(m))))


def filer(mappe, under=""):
    """(relativ sti med /, stat) for alle filene. Laster ikke ned noe. Følger aldri lenker."""
    with os.scandir(Path(mappe) / under) as d:
        for e in d:
            rel = f"{under}/{e.name}" if under else e.name
            if e.is_symlink() or e.is_junction():
                continue
            if e.is_dir(follow_symlinks=False):
                yield from filer(mappe, rel)
            elif e.name.lower() not in HOPP_OVER and not e.name.lower().endswith(".tmp"):
                yield rel, e.stat(follow_symlinks=False)


def attributter(sti):
    return getattr(os.lstat(sti), "st_file_attributes", 0)


def bare_i_skyen(attr):
    return bool(attr & BARE_I_SKYEN)


def frigjor(sti):
    """Ber iCloud fjerne innholdet fra C:. Svarer True når det er borte derfra (eller Tor vil beholde fila på PC-en)."""
    try:
        a = attributter(sti)
    except FileNotFoundError:
        return True
    if bare_i_skyen(a) or a & PINNED:
        return True
    if WINDOWS and not a & UNPINNED:
        import ctypes
        ctypes.windll.kernel32.SetFileAttributesW(ctypes.c_wchar_p(str(sti)), ctypes.c_uint32(a & BEHOLD | UNPINNED))
    return False


def les(sti, blokk=1 << 20):
    """Innholdet, bit for bit. Ligger fila bare i skyen, laster iCloud den ned mens vi leser."""
    with open(sti, "rb") as f:
        while b := f.read(blokk):
            yield b
