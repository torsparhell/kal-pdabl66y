#!/usr/bin/env python3
"""Starter en byggetjeneste på MacBooken som har stoppet, mens den andre bygger (Tor 22.12.2026).

11.–22.12.2026 bygde bare torsmbp-2. torsmbp fikk «Get next message failed with non-retryable error», avsluttet pent («no retry
needed») og ble aldri startet igjen. Tjenesten var fortsatt lastet, så «svc.sh start» alene feilet («Load failed: 5»).

Kjøres som et steg i prøvebyggene på Macen. En tjeneste som er lastet uten prosess (streken i «launchctl list»), startes med
«launchctl kickstart». Aldri -k, så en tjeneste som går, røres ikke. Er den ikke lastet, har noen stoppet den med vilje
(svc.sh stop): da skjer ingenting. Skriptet stopper aldri bygget.

  python3 .github/scripts/mac-tjeneste.py             i en jobb på Macen
  python3 .github/scripts/mac-tjeneste.py --selvtest  uten Mac
"""
import os, subprocess, sys, time

FORAN = "actions.runner.torsparhell-kal-pdabl66y."
MAPPER = {"torsmbp": "actions-runner", "torsmbp-2": "actions-runner-2", "torsmbp-3": "actions-runner-3"}


def hjelp(navn):
    """De to kommandoene Tor trenger. Stopp først: tjenesten er ofte fortsatt lastet, og da feiler start alene."""
    m = MAPPER.get(navn, "actions-runner")
    return f"cd ~/{m} && ./svc.sh stop   og så   cd ~/{m} && ./svc.sh start"


def launchctl(*a):
    p = subprocess.run(["launchctl", *a], capture_output=True, text=True, timeout=20)
    return p.returncode, p.stdout, (p.stderr or p.stdout).strip()


def tjenester(liste):
    """{navn: pid eller None} fra «launchctl list» (kolonnene PID, Status, Label)."""
    ut = {}
    for l in liste.splitlines():
        d = l.split()
        if len(d) == 3 and d[2].startswith(FORAN + "torsmbp"):
            ut[d[2][len(FORAN):]] = None if d[0] == "-" else d[0]
    return ut


def hjelp_i_gang(kjor=launchctl, vent=time.sleep):
    """[(navn, "startet" eller feilteksten)] for tjenestene som sto uten prosess."""
    svar = []
    for navn, pid in tjenester(kjor("list")[1]).items():
        if pid:
            continue
        kode, _, tekst = kjor("kickstart", f"gui/{os.getuid()}/{FORAN}{navn}")
        if kode == 0:
            vent(8)      # avslutter den med en gang igjen, hjalp det ikke
            if tjenester(kjor("list")[1]).get(navn):
                svar.append((navn, "startet"))
                continue
            tekst = "startet, men stoppet igjen med en gang"
        svar.append((navn, tekst[:200] or f"kode {kode}"))
    return svar


def main():
    if sys.platform != "darwin" or os.environ.get("RUNNER_ENVIRONMENT") == "github-hosted":
        return
    svar = hjelp_i_gang()
    for navn, hva in svar:
        if hva == "startet":
            print(f"::notice title=Mac-tjeneste::{navn} hadde stoppet og er startet igjen.")
        else:
            print(f"::warning title=Mac-tjeneste::{navn} har stoppet og lot seg ikke starte ({hva}). Tor, i Terminal på MacBooken: {hjelp(navn)}")
    if not svar:
        print("Byggetjenestene på Macen går som de skal.")


def selvtest():
    feil = []

    def sjekk(navn, fikk, ventet):
        print(f"{'✓' if fikk == ventet else '✗'} {navn}" + ("" if fikk == ventet else f": fikk {fikk}, ventet {ventet}"))
        if fikk != ventet:
            feil.append(navn)

    def prov(for_, etter, kode=0):
        kall, lister = [], [for_, etter]

        def kjor(*a):
            kall.append(a)
            return (0, lister.pop(0) if len(lister) > 1 else lister[0], "") if a[0] == "list" else (kode, "", "Load failed: 5" if kode else "")
        return hjelp_i_gang(kjor, lambda s: None), [a for a in kall if a[0] != "list"]
    rad = lambda pid, navn: f"{pid}\t0\t{FORAN}{navn}\n"
    toer = rad("64926", "torsmbp-2")
    sjekk("begge går: rører ingenting", prov(toer + rad("5", "torsmbp"), toer), ([], []))
    svar, kall = prov(toer + rad("-", "torsmbp"), toer + rad("77", "torsmbp"))
    sjekk("stoppet: startes", svar, [("torsmbp", "startet")])
    sjekk("bare den stoppede, og aldri -k", kall, [("kickstart", f"gui/{os.getuid()}/{FORAN}torsmbp")])
    sjekk("lar seg ikke starte: feilen meldes", prov(toer + rad("-", "torsmbp"), toer, 5)[0], [("torsmbp", "Load failed: 5")])
    sjekk("stopper igjen med en gang: meldes", prov(toer + rad("-", "torsmbp"), toer + rad("-", "torsmbp"))[0], [("torsmbp", "startet, men stoppet igjen med en gang")])
    sjekk("ikke lastet (stoppet med vilje): rører ingenting", prov(toer, toer), ([], []))
    sjekk("andre tjenester røres ikke", prov("-\t0\tcom.apple.noe\n-\t0\tactions.runner.annet.x\n", ""), ([], []))
    sjekk("riktig mappe til Tor", hjelp("torsmbp-2").count("actions-runner-2"), 2)
    print("\nSelvtest: " + ("ALT OK" if not feil else f"{len(feil)} FEIL"))
    return 1 if feil else 0


if __name__ == "__main__":
    if "--selvtest" in sys.argv:
        sys.exit(selvtest())
    try:
        main()
    except Exception as e:  # noqa: BLE001
        print(f"(byggetjenestene ble ikke sjekket: {type(e).__name__}: {e})")
