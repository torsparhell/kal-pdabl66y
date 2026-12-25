"""Melder til databasen at kopien har gått: bare antall og en kode, aldri filnavn. Vakta der (bildekopi_vakt) sier fra i
feilregisteret når det har gått flere dager uten en hel kopi. Nøkkelen kan bare melde status."""
import json
import secrets
import urllib.request

FELT = ("icloud", "kopi", "mangler", "nye", "borte", "uleselig", "tapt")


def _rpc(vakt, navn, data):
    r = urllib.request.Request(vakt["adresse"].rstrip("/") + "/rest/v1/rpc/" + navn, data=json.dumps(data).encode(), method="POST",
                               headers={"apikey": vakt["offentligNokkel"], "Content-Type": "application/json"})
    with urllib.request.urlopen(r, timeout=30) as s:
        return json.loads(s.read() or b"null")


def meld(o, status):
    if not o.vakt:
        return True
    fil = o.rot / "nokler" / "vakt.nokkel"
    try:
        if not fil.exists():
            n = secrets.token_urlsafe(32)
            if _rpc(o.vakt, "bildekopi_registrer", {"p_nokkel": n}) is not True:
                return False
            fil.parent.mkdir(exist_ok=True)
            fil.write_text(n, "ascii")
        rene = {k: int(status[k]) for k in FELT if status.get(k) is not None}
        return _rpc(o.vakt, "bildekopi_meld", {"p_nokkel": fil.read_text("ascii"), "p_status": {"kode": status["kode"], **rene}}) is True
    except (OSError, KeyError, ValueError):
        return False
