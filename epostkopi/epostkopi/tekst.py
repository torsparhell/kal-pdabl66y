"""Leser ut tekst til søket: e-postteksten, og tekst i PDF, Word, Excel, PowerPoint og LibreOffice-vedlegg.

Vedlegg fra fremmede leses i en egen prosess med tidsgrense og minnegrense, så et ødelagt eller ondsinnet vedlegg
bare mister sin egen tekst og aldri stopper søket. Kjøres prosessen direkte: python -m epostkopi.tekst
"""
import html
import io
import json
import re
import subprocess
import sys
import threading
import zipfile
from pathlib import Path
from email import message_from_bytes, policy
from html.parser import HTMLParser

from .felles import WINDOWS, rens

MAKS_TEKST = 400_000
MAKS_VEDLEGG = 40_000_000
TIDSGRENSE = 30
KONTOR = {"docx": r"word/(document|header\d*|footer\d*|footnotes)\.xml", "pptx": r"ppt/slides/slide\d+\.xml",
          "xlsx": r"xl/(sharedStrings|worksheets/sheet\d+)\.xml", "odt": r"content\.xml", "ods": r"content\.xml", "odp": r"content\.xml"}


I_HODET = ("html", "head", "title", "meta", "link", "base", "style", "script", "noscript", "template")


class _Stripp(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.ut, self.skjul = [], 0

    def handle_starttag(self, tag, _):
        if tag not in I_HODET:      # innholdet er begynt, også når </head> eller </title> mangler
            self.skjul = 0
        if tag in ("style", "script", "head", "title"):
            self.skjul += 1
        elif tag in ("br", "p", "div", "tr", "td", "li", "h1", "h2", "h3", "table"):
            self.ut.append(" ")

    def handle_endtag(self, tag):
        if tag in ("style", "script", "head", "title"):
            self.skjul = max(0, self.skjul - 1)
        elif tag == "body":
            self.skjul = 0

    def handle_data(self, d):
        if not self.skjul:
            self.ut.append(d)


def fra_html(s):
    p = _Stripp()
    try:
        p.feed(s[:3_000_000])
        p.close()
    except Exception:
        return _uten_merker(s)
    ut = "".join(p.ut)
    return ut if ut.strip() else _uten_merker(s)


def _uten_merker(s):
    # [^<>], ikke [^>]: ellers letes det til slutten av teksten for hvert eneste «<», og en rar e-post kan ta et kvarter
    s = re.sub(r"<(style|script)\b[^<>]*>.*?(</\1\s*>|$)|<title\b[^<>]*>[^<]*</title\s*>|<!--.*?(-->|$)", " ", s[:3_000_000], flags=re.S | re.I)
    return html.unescape(re.sub(r"<[^<>]*>", " ", s))


def _ord(s):
    return set(re.findall(r"[^\W_]{2,}", s.lower()))


def _brodtekst(ren, rik):
    """Ren tekst og HTML er som regel det samme. Mange nyhetsbrev, billetter og kvitteringer har bare en kort reservetekst i den rene delen
    («kan ikke vise HTML»): står det ord i HTML-delen som ikke er i den rene, er begge med."""
    tekst = "\n".join(ren)
    if rik:
        fra_rik = "\n".join(fra_html(h) for h in rik)
        ord_ = _ord(fra_rik)
        if len(ord_ - _ord(tekst)) > max(5, len(ord_) // 10) or len(tekst.strip()) < 40:
            tekst += "\n" + fra_rik
    return tekst


def _innhold(del_):
    try:
        return del_.get_content()
    except Exception:       # ukjent tegnsett eller ødelagt koding
        return (del_.get_payload(decode=True) or b"").decode("latin-1", "replace")


def les(raa, vedleggsleser=None):
    """(tekst, [(filnavn, teksten i vedlegget)]) fra en hel e-post. Alle vedleggene er med, også de uten lesbar tekst."""
    m = message_from_bytes(raa, policy=policy.default)
    ren, rik, filer = [], [], []
    for d in m.walk():
        if d.is_multipart():
            continue
        try:
            type_, fil = d.get_content_type(), d.get_filename()
            vedlegg = bool(fil) or d.get_content_disposition() == "attachment"
        except Exception:
            continue
        if not vedlegg and type_ == "text/plain":
            ren.append(str(_innhold(d)))
        elif not vedlegg and type_ == "text/html":
            rik.append(str(_innhold(d)))
        elif vedlegg:
            fil = rens(" ".join((fil or "vedlegg").split())[:200])
            ved = ""
            endelse = fil.rpartition(".")[2].lower()
            if type_ == "application/pdf":
                endelse = "pdf"
            if endelse in ("txt", "csv", "ics", "md") or type_ in ("text/plain", "text/calendar"):
                ved = str(_innhold(d))[:MAKS_TEKST]
            elif endelse in ("htm", "html"):
                ved = fra_html(str(_innhold(d)))
            elif vedleggsleser and (endelse == "pdf" or endelse in KONTOR):
                data = d.get_payload(decode=True) or b""
                if 0 < len(data) <= MAKS_VEDLEGG:
                    ved = vedleggsleser(endelse, data)
            igjen = MAKS_TEKST - sum(len(t) for _, t in filer)     # samlet grense, som før
            filer.append((fil, _luft(ved)[:max(0, igjen)]))
    return _luft(_brodtekst(ren, rik)), filer


def _luft(s):
    return rens(" ".join(s.replace("\0", " ").split())[:MAKS_TEKST])


def _pypdf():
    """PDF-er fra banker og offentlige er ofte kryptert med AES, men åpnes uten passord. Det trenger et bibliotek som ikke er ren Python, så
    pakken har bare Windows-utgaven. På Linux brukes python3-cryptography når det er installert; uten leses alt annet som før."""
    egne = Path(__file__).resolve().parents[1] / "kun-windows"
    if WINDOWS and egne.is_dir() and str(egne) not in sys.path:
        sys.path.append(str(egne))
    import pypdf
    return pypdf


def fra_vedlegg(endelse, data):
    ut, antall = [], 0
    if endelse == "pdf":
        import logging
        pypdf = _pypdf()
        logging.disable(logging.CRITICAL)
        sider = pypdf.PdfReader(io.BytesIO(data)).pages
        for i in range(len(sider)):
            try:
                t = sider[i].extract_text() or ""
            except Exception:       # én ødelagt side skal ikke ta med seg de andre
                t = ""
            ut.append(t)
            antall += len(t)
            if i >= 300 or antall > MAKS_TEKST:
                break
    else:
        with zipfile.ZipFile(io.BytesIO(data)) as z:
            for n in z.namelist():
                if re.fullmatch(KONTOR[endelse], n):
                    with z.open(n) as f:            # leser aldri mer enn grensen, uansett hva zip-fila påstår
                        x = f.read(20_000_000).decode("utf-8", "replace")
                    if endelse == "xlsx" and "worksheets" in n:     # tallene; tekstene ligger i sharedStrings
                        x = " ".join(re.findall(r"<c (?![^>]*t=\"s\")[^>]*>.*?<v>([^<]*)</v>", x))
                    t = html.unescape(re.sub(r"<[^>]+>", "", re.sub(r"</(?:w:p|a:p|text:p|si|w:tab|w:tc)>|<(?:w:tab|w:br)/>", " ", x)))
                    ut.append(t)
                    antall += len(t)
                    if antall > MAKS_TEKST:
                        break
    return " ".join(" ".join(ut).replace("\0", " ").split())[:MAKS_TEKST]


class Vedleggsleser:
    """Holder én hjelpeprosess i live. Går et vedlegg over tiden, stoppes prosessen og en ny startes ved neste."""

    def __init__(self):
        self.p = None

    def __call__(self, endelse, data):
        try:
            if self.p is not None and self.p.poll() is not None:
                self.lukk()
            if self.p is None:
                self.p = subprocess.Popen([sys.executable, "-m", "epostkopi.tekst"], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                          stderr=subprocess.DEVNULL, creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
            p = self.p
            vakt = threading.Timer(TIDSGRENSE, p.kill)
            vakt.start()
            try:
                p.stdin.write(json.dumps([endelse, len(data)]).encode() + b"\n" + data)
                p.stdin.flush()
                linje = p.stdout.readline()
            finally:
                vakt.cancel()
            if not linje:       # stoppet på tiden: ny prosess ved neste vedlegg
                self.lukk()
                return ""
            return json.loads(linje)
        except (OSError, ValueError):
            self.lukk()
            return ""

    def lukk(self):
        if self.p:
            self.p.kill()
            self.p.wait()
            for f in (self.p.stdin, self.p.stdout):
                try:
                    f.close()
                except OSError:     # det som ikke rakk fram før prosessen ble stoppet
                    pass
            self.p = None


def _arbeider():
    try:
        import resource     # finnes bare på Linux; på Windows gjelder tidsgrensen
        resource.setrlimit(resource.RLIMIT_AS, (1_200_000_000, 1_200_000_000))
    except (ImportError, ValueError, OSError):
        pass
    inn, ut = sys.stdin.buffer, sys.stdout.buffer
    while linje := inn.readline():
        endelse, lengde = json.loads(linje)
        data = inn.read(lengde)
        try:
            t = fra_vedlegg(endelse, data)
        except BaseException:
            t = ""
        ut.write(json.dumps(t).encode() + b"\n")
        ut.flush()


if __name__ == "__main__":
    _arbeider()
