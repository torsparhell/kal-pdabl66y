#!/usr/bin/env python3
"""UTF-8 inn og ut på alle maskiner (26.12.2026, funn gj-oppsett-windows-tegnsett-stopper-send).

Windows-PC-en skriver og leser som cp1252 når et skript startes fra en chat. Da stoppet send.py og sjekkene på første
«✓» eller «──» (UnicodeEncodeError), og grunnlinjene med æøå ble lest feil. Importeres FØRST i skriptene chatten kjører:

    import tegnsett  # noqa: F401

  * Windows uten UTF-8-modus: skriptet startes én gang til med PYTHONUTF8=1 (da leser også open() og git-svar UTF-8),
    og barna arver det. Mac og Linux startes aldri på nytt.
  * Alle: skriver ikke utskriften UTF-8, byttes den til UTF-8 (tegn som ikke går, blir «?» i stedet for krasj).

  python3 .github/scripts/tegnsett.py --selvtest
"""
import os, subprocess, sys


def er_utf8(strom):
    return (getattr(strom, "encoding", None) or "").lower().replace("-", "").replace("_", "") == "utf8"


def trenger_omstart(plattform, utf8_modus, forsokt, skript):
    """Bare Windows, bare én gang, og bare når det er en skriptfil å starte (ikke python -c)."""
    return plattform == "nt" and not utf8_modus and not forsokt and bool(skript) and os.path.isfile(skript)


def sett():
    if trenger_omstart(os.name, sys.flags.utf8_mode, os.environ.get("KAL_TEGNSETT"), sys.argv[0] if sys.argv else ""):
        sys.exit(subprocess.run([sys.executable, *sys.argv], env=dict(os.environ, PYTHONUTF8="1", KAL_TEGNSETT="1")).returncode)
    for strom in (sys.stdout, sys.stderr):
        if hasattr(strom, "reconfigure") and not er_utf8(strom):
            strom.reconfigure(encoding="utf-8", errors="replace")


sett()


def selvtest():
    import io
    feil = 0

    def sjekk(hva, fikk, ventet):
        nonlocal feil
        feil += fikk != ventet
        print(f"{'✓' if fikk == ventet else '✗'} {hva}" + ("" if fikk == ventet else f": fikk {fikk}, ventet {ventet}"))
    denne = os.path.abspath(__file__)
    sjekk("Windows uten UTF-8: start på nytt", trenger_omstart("nt", 0, None, denne), True)
    sjekk("Windows, alt startet på nytt: ikke en gang til", trenger_omstart("nt", 0, "1", denne), False)
    sjekk("Windows med UTF-8-modus: ikke", trenger_omstart("nt", 1, None, denne), False)
    sjekk("Mac og Linux: aldri", trenger_omstart("posix", 0, None, denne), False)
    sjekk("python -c: aldri", trenger_omstart("nt", 0, None, "-c"), False)
    sjekk("kjenner igjen UTF-8", [er_utf8(io.TextIOWrapper(io.BytesIO(), encoding=e)) for e in ("utf-8", "UTF8", "cp1252")], [True, True, False])
    # Hele veien: et skript som skriver «✓ ──» til et rør med cp1252, krasjer uten tegnsett og går med
    kode = "import sys; sys.path.insert(0, {!r}); {}print('✓ ── →')"
    miljo = dict(os.environ, PYTHONIOENCODING="cp1252", PYTHONUTF8="0")
    kjor = lambda med: subprocess.run([sys.executable, "-c", kode.format(os.path.dirname(denne), "import tegnsett; " if med else "")],
                                      capture_output=True, env=miljo)
    uten, med = kjor(False), kjor(True)
    sjekk("uten tegnsett: krasjer på cp1252 (slik PC-en gjorde)", (uten.returncode != 0, b"UnicodeEncodeError" in uten.stderr), (True, True))
    sjekk("med tegnsett: skriver UTF-8", (med.returncode, med.stdout.decode("utf-8").strip()), (0, "✓ ── →"))
    print("\nSelvtest: " + ("ALT OK" if not feil else f"{feil} FEIL"))
    return 1 if feil else 0


if __name__ == "__main__" and "--selvtest" in sys.argv:
    sys.exit(selvtest())
