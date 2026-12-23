"""En falsk skytjeneste med EKTE plassholdere (Cloud Files API, det samme iCloud for Windows bruker), til prøven på GitHub.

python skyprove.py <mappe> <mappe med innholdet>. Lager plassholdere for alle filene, gir fra seg innholdet når noen leser dem,
og frigjør plassen når en fil merkes med «ikke behold på denne enheten» – slik iCloud gjør. Skriver logg til stdout.
"""
import ctypes
import os
import sys
import time
from ctypes import POINTER, Structure, byref, c_byte, c_int, c_int64, c_long, c_uint32, c_ushort, c_void_p, c_wchar_p, sizeof
from pathlib import Path

cf = ctypes.WinDLL("cldapi")
k32 = ctypes.WinDLL("kernel32", use_last_error=True)


class Registrering(Structure):
    _fields_ = [("n", c_uint32), ("navn", c_wchar_p), ("utgave", c_wchar_p), ("rot", c_void_p), ("rot_n", c_uint32), ("fil", c_void_p), ("fil_n", c_uint32), ("guid", c_byte * 16)]


class Regler(Structure):
    _fields_ = [("n", c_uint32), ("hent", c_ushort), ("hent_m", c_ushort), ("fyll", c_ushort), ("fyll_m", c_ushort), ("synk", c_uint32), ("lenker", c_uint32), ("styring", c_uint32)]


class Ny(Structure):
    _fields_ = [("navn", c_wchar_p), ("tider", c_int64 * 4), ("attr", c_uint32), ("storrelse", c_int64), ("id", c_void_p), ("id_n", c_uint32),
                ("flagg", c_uint32), ("resultat", c_long), ("usn", c_int64)]


class Info(Structure):
    _fields_ = [("n", c_uint32), ("kobling", c_int64), ("ktx", c_void_p), ("vol", c_wchar_p), ("dos", c_wchar_p), ("serie", c_uint32), ("rot_id", c_int64),
                ("rot", c_void_p), ("rot_n", c_uint32), ("fil_id", c_int64), ("storrelse", c_int64), ("id", c_void_p), ("id_n", c_uint32), ("sti", c_wchar_p),
                ("overforing", c_int64), ("pri", c_byte), ("korr", c_void_p), ("prosess", c_void_p), ("foresporsel", c_int64)]




class HentData(Structure):       # ParamSize, så en union rettet inn til 8
    _fields_ = [("n", c_uint32), ("_", c_uint32), ("flagg", c_uint32), ("__", c_uint32), ("fra", c_int64), ("lengde", c_int64)]


class Oper(Structure):
    _fields_ = [("n", c_uint32), ("type", c_uint32), ("kobling", c_int64), ("overforing", c_int64), ("korr", c_void_p), ("status", c_void_p), ("foresporsel", c_int64)]


class Send(Structure):
    _fields_ = [("n", c_uint32), ("_", c_uint32), ("flagg", c_uint32), ("status", c_long), ("data", c_void_p), ("fra", c_int64), ("lengde", c_int64)]


Tilbakekall = ctypes.WINFUNCTYPE(None, POINTER(Info), POINTER(HentData))


class Rad(Structure):
    _fields_ = [("type", c_uint32), ("f", Tilbakekall)]


def krev(hr, hva):
    if hr:
        raise SystemExit(f"{hva}: 0x{hr & 0xFFFFFFFF:08x}")


def si(t):
    print(t, flush=True)


mappe, innhold = Path(sys.argv[1]).resolve(), Path(sys.argv[2]).resolve()
rot = ctypes.create_string_buffer(b"prove")
r = Registrering(sizeof(Registrering), "Skyprove", "1", ctypes.cast(rot, c_void_p), 5, None, 0, (c_byte * 16)(*range(1, 17)))
g = Regler(sizeof(Regler), 2, 0, 3, 0, 0, 0, 0)       # FULL henting, og mappa er alltid ferdig fylt av oss
krev(cf.CfRegisterSyncRoot(c_wchar_p(str(mappe)), byref(r), byref(g), 1), "CfRegisterSyncRoot")


@Tilbakekall
def hent(info, p):
    i, p = info[0], p[0]
    navn = ctypes.string_at(i.id, i.id_n).decode()
    data = (innhold / navn).read_bytes()
    buf = ctypes.create_string_buffer(data, len(data))
    o = Oper(sizeof(Oper), 0, i.kobling, i.overforing, None, None, i.foresporsel)
    s = Send(sizeof(Send), 0, 0, 0, ctypes.cast(buf, c_void_p), 0, len(data))
    hr = cf.CfExecute(byref(o), byref(s))
    si(f"lastet ned {navn} 0x{hr & 0xFFFFFFFF:08x}")


tabell = (Rad * 2)(Rad(0, hent), Rad(0xFFFFFFFF, Tilbakekall()))
kobling = c_int64()
krev(cf.CfConnectSyncRoot(c_wchar_p(str(mappe)), tabell, None, 0, byref(kobling)), "CfConnectSyncRoot")
for f in sorted(innhold.iterdir()):
    st, id_ = f.stat(), ctypes.create_string_buffer(f.name.encode())
    t = st.st_mtime_ns // 100 + 116444736000000000
    n = Ny(f.name, (c_int64 * 4)(t, t, t, t), 0x20, st.st_size, ctypes.cast(id_, c_void_p), len(f.name.encode()), 2, 0, 0)   # 2 = MARK_IN_SYNC
    krev(cf.CfCreatePlaceholders(c_wchar_p(str(mappe)), byref(n), 1, 0, None), "CfCreatePlaceholders")
    krev(n.resultat, f.name)
si("klar")

k32.CreateFileW.restype = c_void_p
cf.CfDehydratePlaceholder.argtypes = [c_void_p, c_int64, c_int64, c_int, c_void_p]
slutt = time.time() + 600
while time.time() < slutt:
    for f in mappe.iterdir():
        a = os.lstat(f).st_file_attributes
        if a & 0x100000 and not a & 0x401000:           # merket, og fortsatt på disken
            h = c_void_p(k32.CreateFileW(c_wchar_p(str(f)), 0x40000000, 7, None, 3, 0x00200000, None))
            hr = cf.CfDehydratePlaceholder(h, 0, -1, 0, None)
            k32.CloseHandle(h)
            if f.exists():
                si(f"frigjort {f.name} 0x{hr & 0xFFFFFFFF:08x}")
    time.sleep(0.5)
