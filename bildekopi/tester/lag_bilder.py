"""Oppdiktede bilder: små, men med riktig struktur. Også til Windows-prøven: python -m tester.lag_bilder <mappe> <antall>"""
import os
import struct
import sys
import time
from pathlib import Path


def exif(dato):
    d = dato.encode() + b"\0"
    under = struct.pack("<H", 1) + struct.pack("<HHII", 0x9003, 2, 20, 44) + b"\0" * 4
    return b"Exif\0\0" + b"II*\0" + struct.pack("<I", 8) + struct.pack("<H", 1) + struct.pack("<HHII", 0x8769, 4, 1, 26) + b"\0" * 4 + under + d


def jpg(dato="2024:07:14 12:30:00", fyll=b"abc"):
    e = exif(dato)
    return (b"\xff\xd8\xff\xe1" + struct.pack(">H", len(e) + 2) + e + b"\xff\xda\0\x02" + fyll.replace(b"\xff", b"\xff\0") * 50 + b"\xff\xd9")


def boks(t, d):
    return struct.pack(">I4s", len(d) + 8, t) + d


def heic(dato="2023:01:02 03:04:05", fyll=b"xyz"):
    return boks(b"ftyp", b"heic\0\0\0\0mif1heic") + boks(b"meta", b"\0" * 4 + b"Exif\0") + boks(b"mdat", b"\0\0\0\x06" + exif(dato) + fyll * 50)


def mov(dato="2022-05-06T07:08:09+0200", fyll=b"film"):
    return boks(b"ftyp", b"qt  \0\0\0\0qt  ") + boks(b"wide", b"") + boks(b"mdat", fyll * 100) + boks(b"moov", b"com.apple.quicktime.creationdate" + dato.encode())


def lagre(sti, data, tid=None):
    sti = Path(sti)
    sti.parent.mkdir(parents=True, exist_ok=True)
    sti.write_bytes(data)
    if tid:
        os.utime(sti, (tid, tid))


if __name__ == "__main__":
    for i in range(int(sys.argv[2])):
        lag, e = ((jpg, "JPG"), (heic, "HEIC"), (mov, "MOV"))[i % 3]
        lagre(Path(sys.argv[1]) / f"IMG_{i:04}.{e}", lag(fyll=b"nr%d " % i), time.time() - i * 86400)
