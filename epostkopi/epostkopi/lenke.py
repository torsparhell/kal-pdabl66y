"""Tar imot svaret fra Google når klienten er den Apple-appene bruker (uten hemmelighet). Google sender da nettleseren til
en lenke med appens eget navn, og Windows må vite hvem som skal ha den. Oppføringen finnes bare mens innloggingen pågår."""
import subprocess
import sys
import urllib.parse
import urllib.request
from pathlib import Path

from .felles import WINDOWS


def navn(klient_id):
    return "com.googleusercontent.apps." + klient_id.removesuffix(".apps.googleusercontent.com")


class Mottak:
    """with Mottak(...): Windows sender lenken til «google-svar», som gir den videre til porten innloggingen venter på."""

    def __init__(self, klient_id, port_fil, oppsett_fil):
        self.sti = "Software\\Classes\\" + navn(klient_id)
        self.port_fil, self.oppsett_fil = Path(port_fil), oppsett_fil

    def __call__(self, port):
        self.port_fil.parent.mkdir(parents=True, exist_ok=True)
        self.port_fil.write_text(str(port), "ascii")

    def __enter__(self):
        if WINDOWS:
            import winreg
            uten_vindu = Path(sys.executable).with_name("pythonw.exe")
            kommando = subprocess.list2cmdline([str(uten_vindu), "-m", "epostkopi", "--oppsett", str(self.oppsett_fil), "google-svar"]) + ' "%1"'
            with winreg.CreateKey(winreg.HKEY_CURRENT_USER, self.sti) as n:
                winreg.SetValueEx(n, None, 0, winreg.REG_SZ, "URL:E-postkopi")
                winreg.SetValueEx(n, "URL Protocol", 0, winreg.REG_SZ, "")
            with winreg.CreateKey(winreg.HKEY_CURRENT_USER, self.sti + "\\shell\\open\\command") as n:
                winreg.SetValueEx(n, None, 0, winreg.REG_SZ, kommando)
        return self

    def __exit__(self, *_):
        self.port_fil.unlink(missing_ok=True)
        if WINDOWS:
            import winreg
            for under in ("\\shell\\open\\command", "\\shell\\open", "\\shell", ""):
                try:
                    winreg.DeleteKey(winreg.HKEY_CURRENT_USER, self.sti + under)
                except OSError:
                    pass


def gi_videre(lenke, port_fil):
    """Kjøres av Windows med lenken fra nettleseren. Lenken kan komme fra hvem som helst: her sendes den bare til porten på
    samme maskin, og innloggingen der godtar bare svaret som har riktig engangskode."""
    try:
        port = int(Path(port_fil).read_text("ascii"))
    except (OSError, ValueError):
        return      # ingen innlogging pågår
    q = urllib.parse.parse_qsl(urllib.parse.urlsplit(lenke).query)
    urllib.request.urlopen(f"http://127.0.0.1:{port}/?" + urllib.parse.urlencode(q), timeout=10).read()
