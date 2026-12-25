"""Melder til databasen at kopien har gått: bare konto-navn, antall og en kode. Ingen e-postinnhold.
Vakta der (epostkopi_vakt) sier fra i feilregisteret når det har gått tre dager uten en hel kopi."""
import json
import secrets
import urllib.error
import urllib.request

from .felles import Feil

FELT = ("konto", "kode", "server", "kopi", "mangler", "nye", "skadet", "sokfeil")


def _rpc(vakt, navn, data):
    r = urllib.request.Request(vakt["adresse"].rstrip("/") + "/rest/v1/rpc/" + navn, data=json.dumps(data).encode(), method="POST",
                               headers={"apikey": vakt["offentligNokkel"], "Content-Type": "application/json"})
    with urllib.request.urlopen(r, timeout=30) as s:
        return json.loads(s.read() or b"null")


def registrer(oppsett, nokler):
    """Lager en egen nøkkel her på maskinen og kobler den til vakta. Den kan bare melde status."""
    n = nokler.les("vakt") or secrets.token_urlsafe(32)
    try:
        svar = _rpc(oppsett.vakt, "epostkopi_registrer", {"p_nokkel": n})
    except (OSError, KeyError, ValueError) as e:
        raise Feil("nett", f"Fikk ikke koblet til vakta ({type(e).__name__})")
    if svar is not True:
        raise Feil("feil", "Vakta er alt koblet til en annen installasjon. Be Claude åpne for en ny")
    nokler.lagre("vakt", n)


MELDINGSFELT = ("kode", "samtaler", "meldinger", "venter", "bunn", "stoppet", "forsvinner", "nye", "fjernet", "utsatt", "macfeil")


def meld_meldinger(oppsett, nokler, status):
    """Meldingskopien: samme nøkkel, egen rad. Bare en kode og antall."""
    n = nokler.les("vakt")
    if not n:
        return False
    try:
        return _rpc(oppsett.vakt, "meldingskopi_meld", {"p_nokkel": n, "p_status": {k: status[k] for k in MELDINGSFELT if k in status}}) is True
    except (OSError, ValueError):
        return False


def meld(oppsett, nokler, resultater):
    n = nokler.les("vakt")
    if not n or not oppsett.vakt:
        return False
    rene = [{k: r[k] for k in FELT if k in r} for r in resultater]
    try:
        return _rpc(oppsett.vakt, "epostkopi_meld", {"p_nokkel": n, "p_status": rene}) is True
    except (OSError, ValueError):
        return False
