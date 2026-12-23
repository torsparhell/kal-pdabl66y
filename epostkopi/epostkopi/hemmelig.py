"""Hemmelighetene (passord og Google-innlogging). Det tynne laget som er ulikt per system.

Windows: kryptert med DPAPI for den innloggede brukeren. Bare samme bruker på samme PC kan åpne fila.
Linux:   egen fil som bare brukeren tjenesten kjører som, kan lese (0600).
Hemmelighetene følger aldri med når datamappa flyttes; på en ny maskin logger man inn på nytt.
"""
import os
import re
from pathlib import Path

from .felles import WINDOWS, Feil


def _dpapi(data, krypter):
    import ctypes
    from ctypes import wintypes

    class Blob(ctypes.Structure):
        _fields_ = [("antall", wintypes.DWORD), ("peker", ctypes.POINTER(ctypes.c_char))]

    crypt32, kernel32 = ctypes.WinDLL("crypt32", use_last_error=True), ctypes.WinDLL("kernel32")
    kernel32.LocalFree.argtypes = [ctypes.c_void_p]
    buf = ctypes.create_string_buffer(data, len(data))
    inn, ut = Blob(len(data), ctypes.cast(buf, ctypes.POINTER(ctypes.c_char))), Blob()
    funk = crypt32.CryptProtectData if krypter else crypt32.CryptUnprotectData
    # 0x1 = CRYPTPROTECT_UI_FORBIDDEN: aldri et vindu
    if not funk(ctypes.byref(inn), None, None, None, None, 0x1, ctypes.byref(ut)):
        raise Feil("logg-inn", f"Windows ville ikke åpne den lagrede innloggingen (feil {ctypes.get_last_error()})")
    try:
        return ctypes.string_at(ut.peker, ut.antall)
    finally:
        kernel32.LocalFree(ctypes.cast(ut.peker, ctypes.c_void_p))


def les_powershell(fil):
    """En hemmelighet lagret med ConvertFrom-SecureString i PowerShell (DPAPI for samme bruker, UTF-16)."""
    try:
        return _dpapi(bytes.fromhex(Path(fil).read_text("ascii").strip()), False).decode("utf-16-le").strip()
    except (OSError, ValueError) as e:
        raise Feil("logg-inn", f"Fikk ikke lest den lagrede nøkkelen ({type(e).__name__})")


class Nokler:
    def __init__(self, mappe):
        self.mappe = Path(mappe)

    def _fil(self, navn):
        if not re.fullmatch(r"[a-z0-9-]{1,40}", navn):
            raise ValueError(navn)
        return self.mappe / (navn + (".dpapi" if WINDOWS else ".nokkel"))

    def les(self, navn):
        try:
            data = self._fil(navn).read_bytes()
        except FileNotFoundError:
            return None
        return (_dpapi(data, False) if WINDOWS else data).decode("utf-8")

    def lagre(self, navn, verdi):
        self.mappe.mkdir(parents=True, exist_ok=True, mode=0o700)
        data = verdi.encode("utf-8")
        if WINDOWS:
            data = _dpapi(data, True)
        fil = self._fil(navn)
        ny = fil.with_suffix(".ny")
        ny.unlink(missing_ok=True)
        fd = os.open(ny, os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, "O_BINARY", 0), 0o600)
        with os.fdopen(fd, "wb") as f:
            f.write(data)
        os.replace(ny, fil)

    def slett(self, navn):
        self._fil(navn).unlink(missing_ok=True)
