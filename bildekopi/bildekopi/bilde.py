"""Enkel kontroll av at en fil er det den gir seg ut for, og datoen bildet ble tatt. Bare standard Python, ingen dekoding."""
import os
import re
import struct
import time
from datetime import datetime

BILDER = {"jpg", "jpeg", "heic", "heif", "avif", "png", "gif", "webp", "tif", "tiff", "dng", "bmp"}
FILM = {"mov", "mp4", "m4v", "3gp"}
ANDRE = {"aae", "jxl", "cr2", "cr3", "nef", "arw", "raf", "orf", "rw2", "avi", "mpg", "mpeg", "mts", "m2ts", "psd", "pdf", "svg", "mkv", "webm", "wmv"}
KJENTE = BILDER | FILM | ANDRE


def endelse(navn):
    return navn.rpartition(".")[2].lower() if "." in navn else ""


def _bokser(f, slutt):
    """Boksene på øverste nivå i HEIC, MOV og MP4: [(type, start, lengde)]. None når de ikke går opp med filstørrelsen."""
    ut, p = [], 0
    while p < slutt:
        f.seek(p)
        h = f.read(16)
        if len(h) < 8:
            return ut if p and not h.strip(b"\0") else None
        n, t = struct.unpack(">I4s", h[:8])
        if n == 1 and len(h) == 16:
            n = struct.unpack(">Q", h[8:])[0]
        elif n == 0:
            n = slutt - p
            if t == b"\0\0\0\0":
                return ut or None
        if n < 8 or p + n > slutt or not all(32 <= c < 127 or c == 0xA9 for c in t):
            return None
        ut.append((t, p, n))
        p += n
    return ut


def _jpeg(d):
    """Går gjennom delene fram til selve bildet (SOS) og krever at det har en slutt. Et kuttet bilde har ingen."""
    p = 2
    while p + 4 <= len(d) and d[p] == 0xFF:
        if d[p + 1] == 0xFF:
            p += 1
        elif d[p + 1] == 0xDA:
            return d.find(b"\xff\xd9", p) > 0
        else:
            p += 2 + int.from_bytes(d[p + 2:p + 4], "big")
    return False


def lesbar(fil, navn):
    """True: signatur og struktur stemmer. False: skadet eller avkortet. None: en type vi ikke kan kontrollere."""
    try:
        return _lesbar(fil, navn)
    except (struct.error, IndexError, ValueError):      # så kort eller rar at strukturen ikke lar seg lese
        return False


def _lesbar(fil, navn):
    st = os.path.getsize(fil)
    if st == 0:
        return False
    with open(fil, "rb") as f:
        h = f.read(4096)
        if not h.strip(b"\0"):
            return False
        if h[:3] == b"\xff\xd8\xff":
            f.seek(0)
            return _jpeg(f.read(400 << 20))
        if h[:8] == b"\x89PNG\r\n\x1a\n":
            f.seek(max(0, st - 65536))
            return b"IEND\xaeB`\x82" in f.read()
        if h[:4] == b"GIF8":
            f.seek(-1, 2)
            return f.read(1) in (b";", b"\0")
        if h[:4] == b"RIFF":
            return struct.unpack("<I", h[4:8])[0] + 8 <= st + 1
        if h[:2] == b"BM" and endelse(navn) == "bmp":
            return True
        if h[:4] in (b"II*\0", b"MM\0*"):
            return struct.unpack("<I" if h[:1] == b"I" else ">I", h[4:8])[0] < st
        if h[4:8] in (b"ftyp", b"moov", b"mdat", b"wide", b"free", b"skip", b"pnot"):
            b = _bokser(f, st)
            typer = {t for t, _, _ in b} if b else set()
            return b"meta" in typer or b"moov" in typer
    return False if endelse(navn) in BILDER | FILM else None


def _exif(data):
    m = re.search(rb"(?:Exif\0\0|eXIf)(?=II\*\0|MM\0\*)", data)
    start = m.end() if m else 0 if data[:4] in (b"II*\0", b"MM\0*") else None
    if start is None:
        return None
    t = data[start:]
    e = "<" if t[:1] == b"I" else ">"

    def ifd(p):
        n = struct.unpack_from(e + "H", t, p)[0]
        return {s[0]: s for s in (struct.unpack_from(e + "HHII", t, p + 2 + 12 * i) for i in range(min(n, 500)))}
    try:
        forst = ifd(struct.unpack_from(e + "I", t, 4)[0])
        under = ifd(forst[0x8769][3]) if 0x8769 in forst else {}
        for felt in (under.get(0x9003), under.get(0x9004), forst.get(0x0132)):
            if felt:
                try:
                    return datetime.strptime(t[felt[3]:felt[3] + 19].decode("ascii"), "%Y:%m:%d %H:%M:%S")
                except ValueError:
                    pass
    except struct.error:
        pass
    return None


def tatt(fil, ellers):
    """Når bildet ble tatt (lokal tid der det ble tatt). Står det ikke i fila, brukes fildatoen (sekunder)."""
    dato = None
    try:
        with open(fil, "rb") as f:
            start = f.read(4 << 20)
            if start[4:8] in (b"ftyp", b"moov", b"mdat", b"wide", b"free", b"skip") and not re.search(rb"^.{8}(hei|mif|msf|avi)", start, re.S):
                moov = next(((p, n) for t, p, n in _bokser(f, os.path.getsize(fil)) or [] if t == b"moov"), None)
                if moov:
                    f.seek(moov[0])
                    m = f.read(min(moov[1], 64 << 20))
                    if d := re.search(rb"(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d)[+-]\d\d:?\d\d", m):
                        dato = datetime.fromisoformat(d[1].decode())
                    elif (i := m.find(b"mvhd")) > 0:
                        s = struct.unpack(">Q", m[i + 8:i + 16])[0] if m[i + 4] == 1 else struct.unpack(">I", m[i + 8:i + 12])[0]
                        dato = datetime.fromtimestamp(max(0, s - 2082844800))
            else:
                dato = _exif(start)
    except (OSError, ValueError, OverflowError, struct.error, IndexError):
        pass
    if dato is None or not 1990 <= dato.year or dato.timestamp() > time.time() + 2 * 86400:
        dato = datetime.fromtimestamp(max(0, ellers))
    return dato
