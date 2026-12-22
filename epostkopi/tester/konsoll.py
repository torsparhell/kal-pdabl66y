"""Bare Windows: viser QR-koden i et ekte konsollvindu, leser av skjermen, trykker Enter og ser at koden er borte.
python konsoll.py <ut.json>   (startes i eget vindu av windows.ps1)"""
import ctypes
import json
import sys
import threading
import time
import traceback
from ctypes import wintypes

from epostkopi import tailnett

k = ctypes.WinDLL("kernel32", use_last_error=True)
k.CreateFileW.restype = wintypes.HANDLE
k.CreateFileW.argtypes = [wintypes.LPCWSTR, wintypes.DWORD, wintypes.DWORD, ctypes.c_void_p, wintypes.DWORD, wintypes.DWORD, wintypes.HANDLE]
k.ReadConsoleOutputCharacterW.argtypes = [wintypes.HANDLE, wintypes.LPWSTR, wintypes.DWORD, wintypes._COORD, ctypes.POINTER(wintypes.DWORD)]


class Tast(ctypes.Structure):
    _fields_ = [("type", wintypes.WORD), ("ned", wintypes.BOOL), ("antall", wintypes.WORD), ("vk", wintypes.WORD), ("skann", wintypes.WORD),
                ("tegn", wintypes.WCHAR), ("styring", wintypes.DWORD)]


def enhet(navn):
    return k.CreateFileW(navn, 0xC0000000, 3, None, 3, 0, None)


def skjerm():
    h, ut = enhet("CONOUT$"), []
    for y in range(200):
        b, n = ctypes.create_unicode_buffer(201), wintypes.DWORD()
        if not k.ReadConsoleOutputCharacterW(h, b, 120, wintypes._COORD(0, y), ctypes.byref(n)):
            break
        ut.append(b.value.rstrip())
    return "\n".join(ut)


def enter():
    n = wintypes.DWORD()
    for ned in (True, False):
        k.WriteConsoleInputW(wintypes.HANDLE(enhet("CONIN$")), ctypes.byref(Tast(1, ned, 1, 13, 28, "\r", 0)), 1, ctypes.byref(n))


tekst, sett = tailnett.innhold("https://visning.prove1234.ts.net", "P" * 43), []


def folg():
    for _ in range(3):      # et for lite vindu spør om Enter først
        time.sleep(2)
        sett.append(skjerm())
        enter()


t = threading.Thread(target=folg, daemon=True)
t.start()
feil = None
try:
    tailnett.vis(tekst)
except BaseException:
    feil = traceback.format_exc()
etter = skjerm()
linjer = [l.rstrip() for l in tailnett.tegn(tekst) if l.strip()]
json.dump({"vist": any(all(l in s for l in linjer) for s in sett), "borte": not any(l in etter for l in linjer), "sett": sett, "feil": feil}, open(sys.argv[1], "w"))
