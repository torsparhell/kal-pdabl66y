#!/usr/bin/env python3
"""Slår den fjerde byggetjenesten (torsmbp-4) på og av etter ledig minne på MacBooken (Tor 25.12.2026).

Kjøres hvert minutt av en LaunchAgent på Macen (settes opp av mac-runner-4.sh). De tre faste røres aldri.
  PÅ: minnetrykket er grønt og minst PAA prosent ledig i 3 minutter på rad.
  AV: gult/rødt eller under AV prosent ledig – men aldri mens den bygger.

  python3 mac-minnevakt.py --selvtest   uten Mac
"""
import os, re, subprocess, sys, time

PAA, AV, PA_RAD = 40, 25, 3
MAPPE = os.path.expanduser("~/actions-runner-4")
TJENESTE = "actions.runner.torsparhell-kal-pdabl66y.torsmbp-4"
TELLER = os.path.join(MAPPE, "minnevakt-teller")
MAALING = os.path.expanduser("~/minnevakt/maaling.log")


def velg(trykk, ledig, gaar, bygger, teller):
    """(handling, ny teller). trykk: 1 grønt, 2 gult, 4 rødt. handling: "start", "stopp" eller None."""
    if gaar:
        return ("stopp" if not bygger and (trykk > 1 or ledig < AV) else None), 0
    if trykk > 1 or ledig < PAA:
        return None, 0
    teller += 1
    return ("start", 0) if teller >= PA_RAD else (None, teller)


def kjor(*a):
    return subprocess.run(a, capture_output=True, text=True, timeout=30, cwd=MAPPE).stdout


def main():
    trykk = int(kjor("/usr/sbin/sysctl", "-n", "kern.memorystatus_vm_pressure_level"))
    ledig = int(re.search(r"free percentage:\s*(\d+)", kjor("/usr/bin/memory_pressure", "-Q")).group(1))
    gaar = any(l.split()[-1:] == [TJENESTE] and l.split()[0] != "-" for l in kjor("/bin/launchctl", "list").splitlines())
    bygger = bool(kjor("/usr/bin/pgrep", "-f", "actions-runner-4/.*Runner.Worker").strip())
    try:
        teller = int(open(TELLER).read())
    except (OSError, ValueError):
        teller = 0
    handling, teller = velg(trykk, ledig, gaar, bygger, teller)
    # Målelogg: hvor mye minne byggene faktisk tar, så grensene kan settes etter tall (Tor 25.12.2026)
    antall = len(kjor("/usr/bin/pgrep", "-f", "Runner.Worker").split())
    if antall:
        os.makedirs(os.path.dirname(MAALING), exist_ok=True)
        with open(MAALING, "a") as f:
            f.write(f"{time.strftime('%d.%m %H:%M')} bygg={antall} ledig={ledig} trykk={trykk}\n")
    with open(TELLER, "w") as f:
        f.write(str(teller))
    if handling:
        kjor("./svc.sh", "start" if handling == "start" else "stop")
        print(f"{handling}: trykk {trykk}, {ledig} % ledig")


def selvtest():
    prover = [("to grønne: venter", (1, 60, False, False, 1), (None, 2)),
              ("tredje grønne: start", (1, 60, False, False, 2), ("start", 0)),
              ("gult nullstiller", (2, 60, False, False, 2), (None, 0)),
              ("lite ledig: av", (1, 30, False, False, 2), (None, 0)),
              ("gult og ledig tjeneste: stopp", (2, 50, True, False, 0), ("stopp", 0)),
              ("gult mens den bygger: røres ikke", (4, 5, True, True, 0), (None, 0)),
              ("under grensen: stopp", (1, 20, True, False, 0), ("stopp", 0)),
              ("mellom grensene: blir stående", (1, 30, True, False, 0), (None, 0))]
    feil = [n for n, inn, ventet in prover if velg(*inn) != ventet]
    print("Selvtest: " + ("ALT OK" if not feil else f"FEIL {feil}"))
    return 1 if feil else 0


if __name__ == "__main__":
    sys.exit(selvtest() if "--selvtest" in sys.argv else main())
