#!/usr/bin/env python3
"""Bytter navnet i Google Play til det Elisabeth har valgt, rett før utgaven med innholdet sendes dit (23.12.2026).

  PLAY_SERVICE_ACCOUNT_JSON=… python3 trening/ny-app/play_navn.py e1

Leser app_navn i verdier.xml i appen, så navnet i butikken og på telefonen alltid er det samme. Skriver {"app":…,"navn":…} når navnet står
riktig i Google Play (også når det gjorde det fra før), og exit 1 ellers. Da får Tor beskjed om å bytte det for hånd. Bare e1, e2 ….
Tjenestekontoen må ha lov til å endre butikkoppføringen («Manage store presence»)."""
import base64, json, os, pathlib, re, subprocess, sys, tempfile, time, urllib.error, urllib.parse, urllib.request
import xml.etree.ElementTree as ET

ROT = pathlib.Path(__file__).resolve().parents[2]
API = "https://androidpublisher.googleapis.com/androidpublisher/v3/applications/"
b64 = lambda b: base64.urlsafe_b64encode(b).rstrip(b"=").decode()


def appnavn(app, rot=ROT):
    x = ET.parse(rot / f"{app}-android/app/src/main/res/values/verdier.xml").getroot().find("string[@name='app_navn']")
    n = re.sub(r"\\(['\"@?\\])", r"\1", (x.text or "").strip())
    if not 1 <= len(n) <= 30:
        raise ValueError("app_navn må ha 1–30 tegn")
    return n


def pakke(app, rot=ROT):
    """Pakkenavnet i Google Play står i appen. Vanligvis no.sparhell.<nøkkel>, men en app kan ha tatt over en annen tom app (28.12.2026)."""
    f = rot / f"{app}-android/app/build.gradle.kts"
    m = re.findall(r'^\s*applicationId = "(no\.sparhell\.[a-z][a-z0-9]*)"', f.read_text(encoding="utf-8"), re.M) if f.exists() else []
    if len(m) > 1:
        raise ValueError("applicationId står flere ganger")
    return m[0] if m else f"no.sparhell.{app}"


def http(metode, url, data=None, hode=None):
    r = urllib.request.Request(url, method=metode, data=data, headers=hode or {})
    try:
        with urllib.request.urlopen(r, timeout=60) as s:
            return s.status, s.read().decode()
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode()


def tilgang(k):
    naa = int(time.time())
    krav = {"iss": k["client_email"], "scope": "https://www.googleapis.com/auth/androidpublisher", "aud": "https://oauth2.googleapis.com/token", "iat": naa, "exp": naa + 600}
    t = b64(json.dumps({"alg": "RS256", "typ": "JWT"}).encode()) + "." + b64(json.dumps(krav).encode())
    with tempfile.TemporaryDirectory() as d:
        f = pathlib.Path(d) / "k"; f.touch(0o600); f.write_text(k["private_key"])
        s = subprocess.run(["openssl", "dgst", "-sha256", "-sign", str(f)], input=t.encode(), capture_output=True, check=True).stdout
    kode, svar = http("POST", "https://oauth2.googleapis.com/token", urllib.parse.urlencode({"grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer", "assertion": f"{t}.{b64(s)}"}).encode())
    if kode != 200:
        raise RuntimeError(f"innlogging hos Google: {kode}")
    return json.loads(svar)["access_token"]


def sett(app, navn, token, kall=http):
    """Sann når navnet står riktig. En påbegynt endring forkastes når noe svikter, så den aldri blir med i neste opplasting."""
    rot, hode = f"{API}{pakke(app)}/edits", {"Authorization": f"Bearer {token}", "Content-Type": "application/json"}

    def k(metode, sti="", data=None):
        kode, t = kall(metode, rot + sti, None if data is None else json.dumps(data).encode(), hode)
        if kode >= 300:
            # Bare statusen og Googles korte grunn, aldri hele svaret
            try: grunn = str(json.loads(t)["error"]["message"])[:200]
            except Exception: grunn = ""  # noqa: BLE001
            raise RuntimeError(f"{metode} {sti.split('?')[0].rsplit('/', 1)[-1] or 'edits'}: {kode} {grunn}")
        return json.loads(t) if t.strip() else {}
    e = k("POST", "", {})["id"]
    try:
        sprak = k("GET", f"/{e}/details")["defaultLanguage"]
        gml = next((x for x in k("GET", f"/{e}/listings").get("listings", []) if x.get("language") == sprak), None)
        if gml and gml.get("title") == navn:
            k("DELETE", f"/{e}"); return True
        k("PUT", f"/{e}/listings/{sprak}", {**(gml or {"language": sprak}), "title": navn})
        k("POST", f"/{e}:commit")
        return True
    except Exception:
        try: k("DELETE", f"/{e}")
        except Exception: pass  # noqa: BLE001
        raise


if __name__ == "__main__":
    if len(sys.argv) != 2 or not re.fullmatch(r"e[1-9][0-9]{0,2}", sys.argv[1]):
        sys.exit(__doc__)
    app = sys.argv[1]
    try:
        navn = appnavn(app); sett(app, navn, tilgang(json.loads(os.environ["PLAY_SERVICE_ACCOUNT_JSON"])))
    except Exception as e:  # noqa: BLE001
        sys.exit(f"Navnet i Google Play ble ikke byttet: {e if isinstance(e, (RuntimeError, ValueError)) else e.__class__.__name__}")
    print(json.dumps({"app": app, "navn": navn}, ensure_ascii=False))
