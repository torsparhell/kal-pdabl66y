#!/usr/bin/env python3
"""Spør Google Play hva som ligger i intern testing for en app hun har bestilt, eller for reserven (23.12.2026).

  PLAY_SERVICE_ACCOUNT_JSON=… python3 trening/ny-app/play_spor.py e1 [<laveste versjonskode>]

Skriver utgavene slik Google oppgir dem. Exit 1 når ingen ferdig utgave har versjonskoden eller en høyere (koden er minutter siden 1970).
Endrer ingenting: den påbegynte endringen API-et krever, forkastes."""
import json, os, re, sys
from play_navn import API, http, tilgang


def utgaver(app, token, kall=http):
    rot, hode = f"{API}no.sparhell.{app}/edits", {"Authorization": f"Bearer {token}", "Content-Type": "application/json"}

    def k(metode, sti="", data=None):
        kode, t = kall(metode, rot + sti, data, hode)
        if kode >= 300:
            try: grunn = str(json.loads(t)["error"]["message"])[:300]
            except Exception: grunn = ""  # noqa: BLE001
            raise RuntimeError(f"{kode} {grunn}")
        return json.loads(t) if t.strip() else {}
    e = k("POST", "", b"{}")["id"]
    try:
        return k("GET", f"/{e}/tracks/internal").get("releases", [])
    finally:
        try: k("DELETE", f"/{e}")
        except Exception: pass  # noqa: BLE001


def ute(liste, minst):
    """Den høyeste versjonskoden som er ute for testerne, eller None."""
    koder = [int(v) for u in liste if u.get("status") == "completed" for v in u.get("versionCodes", [])]
    return max((v for v in koder if v >= minst), default=None)


if __name__ == "__main__":
    if len(sys.argv) not in (2, 3) or not re.fullmatch(r"e[1-9][0-9]{0,2}", sys.argv[1]):
        sys.exit(__doc__)
    try:
        liste = utgaver(sys.argv[1], tilgang(json.loads(os.environ["PLAY_SERVICE_ACCOUNT_JSON"])))
    except Exception as e:  # noqa: BLE001
        sys.exit(f"::error::Google Play svarte ikke som ventet: {e if isinstance(e, RuntimeError) else e.__class__.__name__}")
    for u in liste:
        print(f"Google Play, intern testing: {u.get('name')} · {u.get('status')} · versjonskode {', '.join(u.get('versionCodes', [])) or 'ingen'}")
    v = ute(liste, int(sys.argv[2]) if len(sys.argv) == 3 else 0)
    if v is None:
        sys.exit("::error::Utgaven ligger ikke i intern testing.")
    print(f"Bekreftet av Google: versjonskode {v} er ute i intern testing for no.sparhell.{sys.argv[1]}.")
