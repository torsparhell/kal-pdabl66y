#!/usr/bin/env python3
"""Tors tomme app som alltid ligger klar (Tor 23.12.2026): iPhone og Mac, no.sparhell.ny1, ny2 …

  python3 .github/scripts/reserve.py lag        lager neste reserve (ny<N+1>) av den siste urørte. Én kommando, ingen flagg.
  python3 .github/scripts/reserve.py status     hvilke reserver finnes, og hvilke er tatt i bruk

Bare i workflowene (trenger ASC_KEY_ID, ASC_ISSUER_ID og KEY_PATH):
  reserve.py registrer <bundle-ID>              registrerer ID-en hos Apple når den mangler
  reserve.py finnes <bundle-ID> <IOS|MAC_OS>    skriver mangler=ja til GITHUB_OUTPUT når appen ikke er laget i App Store Connect.
                                                Får den ikke spurt, lastes det opp som i de andre appene.

Urørt = Delt/Start.swift begynner med «// RESERVE» og navnet er «Ny app». Er alle tatt i bruk, hentes skallet slik det sist var
urørt, fra git-historikken. Mappa, workflowen og bundle-ID-en heter ny<N> for alltid: byggenummeret følger workflowens filnavn.
"""
import json, os, pathlib, re, subprocess, sys, time, urllib.error, urllib.parse, urllib.request

ROT = pathlib.Path(__file__).resolve().parents[2]
TOMT_NAVN = "Ny app"


def git(*a, tekst=True):
    return subprocess.run(["git", "-C", str(ROT), *a], capture_output=True, check=True, text=tekst).stdout


def stier(n):
    return [f"ny{n}-ios", f"ny{n}-mac", f".github/workflows/ny{n}-ios.yml", f".github/workflows/ny{n}-mac.yml"]


def nummer():
    """Alle reserver som finnes her eller på main."""
    navn = [p.name for p in ROT.glob("ny*-ios")] + git("ls-tree", "--name-only", "origin/main").split()
    return sorted({int(m.group(1)) for x in navn if (m := re.fullmatch(r"ny(\d+)-ios", x))})


def tom(start, konfig):
    m = re.search(r"^APP_NAVN\s*=\s*(.*?)\s*$", konfig, re.M)
    return start.startswith("// RESERVE") and bool(m) and m.group(1) == TOMT_NAVN


def fra_disk(n):
    ut = {}
    for f in git("ls-files", "-co", "--exclude-standard", "--", *stier(n)).splitlines():
        if (ROT / f).is_file():
            ut[f] = (ROT / f).read_bytes()
    return ut


def fra_commit(sha, n):
    return {f: git("show", f"{sha}:{f}", tekst=False)
            for f in git("ls-tree", "-r", "--name-only", sha, "--", *stier(n)).splitlines()}


def er_tom(filer, n):
    les = lambda f: filer.get(f"ny{n}-ios/{f}", b"").decode()
    return tom(les("Delt/Start.swift"), les("App.xcconfig"))


def kilde(alle):
    """(nummer, filene, hvor de er fra) for den nyeste urørte reserven."""
    for n in reversed(alle):
        filer = fra_disk(n)
        if er_tom(filer, n):
            return n, filer, None
    for n in reversed(alle):
        for sha in git("log", "--format=%H", "--", f"ny{n}-ios", f"ny{n}-mac").split():
            filer = fra_commit(sha, n)
            if er_tom(filer, n):
                return n, filer, sha[:8]
    sys.exit("Fant ingen urørt reserve å lage den neste av, heller ikke i git-historikken (er klonen grunn? git fetch --unshallow).")


def bytt(b, gammel, ny):
    try:
        t = b.decode("utf-8")
    except UnicodeDecodeError:
        return b   # bilder
    return re.sub(rf"\b([Nn])y{gammel}(?=\b|Mac|App|-|_)", rf"\g<1>y{ny}", t).encode()


def lag():
    git("fetch", "-q", "origin", "main")
    alle = nummer()
    gammel, filer, sha = kilde(alle)
    ny = max(alle) + 1
    b = lambda s: bytt(s.encode(), gammel, ny).decode()
    for f, innhold in filer.items():
        ut = ROT / b(f)
        ut.parent.mkdir(parents=True, exist_ok=True)
        ut.write_bytes(bytt(innhold, gammel, ny))
    igjen = [f for f in filer if re.search(rf"[Nn]y{gammel}(?!\d)", b(f) + "\n" + bytt(filer[f], gammel, ny).decode("utf-8", "ignore"))
             and not f.endswith(".png")]
    if igjen:
        sys.exit(f"Noe heter fortsatt ny{gammel} i: {', '.join(igjen)}. Rett dem før du pusher.")
    print(f"Laget ny{ny} av ny{gammel}" + (f" slik den var i {sha}" if sha else "") + f": {len(filer)} filer.")
    if sha:
        print(f"  Hentet fra historikken: sammenlign .github/workflows/ny{ny}-*.yml med en ny workflow (spill-ios/-mac) før du pusher.")
    print(f"""
Nå:
1. git add ny{ny}-ios ny{ny}-mac .github/workflows/ny{ny}-*.yml && git commit -m "Reserve ny{ny}: tom app for iPhone og Mac"
2. python3 .github/scripts/prove.py, og push til main når det er grønt. Bygget registrerer no.sparhell.ny{ny} hos Apple og stopper der.
3. App Store Connect → Apps → «+» → New App (sammen med Tor):
     Platforms: iOS og macOS · Name: Sparhell Ny {ny} · Primary Language: Norwegian · Bundle ID: no.sparhell.ny{ny}
     SKU: ny{ny} · User Access: Full Access
4. Start «Ny{ny} iOS» og «Ny{ny} Mac» én gang til i Actions. Da kommer den i TestFlight.""")


def status():
    git("fetch", "-q", "origin", "main")
    for n in nummer():
        f = fra_disk(n)
        hva = "ikke hentet hit" if not f else "ledig" if er_tom(f, n) else "tatt i bruk"
        print(f"ny{n} (no.sparhell.ny{n}): {hva}")


# ---- App Store Connect (bare i workflowene) ----
def apple(sti, data=None):
    import jwt
    tok = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 600,
                      "aud": "appstoreconnect-v1"}, open(os.environ["KEY_PATH"]).read(), algorithm="ES256",
                     headers={"kid": os.environ["ASC_KEY_ID"]})
    r = urllib.request.Request("https://api.appstoreconnect.apple.com/v1/" + sti, method="POST" if data else "GET",
                               data=json.dumps(data).encode() if data else None,
                               headers={"Authorization": f"Bearer {tok}", "Content-Type": "application/json"})
    return json.load(urllib.request.urlopen(r, timeout=30))


def registrer(bid):
    if any(d["attributes"]["identifier"] == bid for d in apple("bundleIds?" + urllib.parse.urlencode({"filter[identifier]": bid}))["data"]):
        print(f"{bid} er registrert hos Apple fra før")
        return
    try:
        apple("bundleIds", {"data": {"type": "bundleIds", "attributes": {
            "identifier": bid, "name": bid.rsplit(".", 1)[-1].capitalize(), "platform": "IOS"}}})
        print(f"Registrerte {bid} hos Apple")
    except urllib.error.HTTPError as e:
        print(f"::warning::Kunne ikke registrere {bid}: {e.code} {e.read().decode()[:500]}")


def finnes(bid, plattform):
    app = next((d for d in apple("apps?" + urllib.parse.urlencode({"filter[bundleId]": bid}))["data"]
                if d["attributes"]["bundleId"] == bid), None)
    ok = app and apple(f"apps/{app['id']}/appStoreVersions?" + urllib.parse.urlencode({"filter[platform]": plattform, "limit": 1}))["data"]
    if ok:
        print(f"{bid} finnes i App Store Connect for {plattform}")
        return
    print(f"::notice title=Ikke lastet opp::{bid} er ikke laget i App Store Connect for {plattform} ennå. Koden er bygget. "
          "Når appen er laget: start denne workflowen på nytt.")
    with open(os.environ["GITHUB_OUTPUT"], "a") as f:
        f.write("mangler=ja\n")


if __name__ == "__main__":
    kall = {"lag": lag, "status": status, "registrer": registrer, "finnes": finnes}
    if len(sys.argv) < 2 or sys.argv[1] not in kall:
        sys.exit(__doc__)
    kall[sys.argv[1]](*sys.argv[2:])
