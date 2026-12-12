"""Felles for rydd-sertifikater.py og mac-signering.py: hvilke utviklersertifikater byggene selv har laget.

Tor 12.12.2026 («sertifikat: ja»): byggene trekker bare tilbake utviklersertifikater de selv har laget,
aldri Tors egne fra Xcode. Et sertifikat uten merke trekkes aldri tilbake.

Merket er serienummeret, og det settes bare på sertifikater som ligger i byggets EGEN nøkkelring
(MacBooken: den midlertidige bygg-nøkkelringen; GitHub: den ferske maskinen). Der kan bare
xcodebuild i bygget ha lagt dem, så de er garantert byggets egne. Merket lagres to steder:

  - GitHub Actions-mellomlageret, som en tom oppføring med nøkkelen «byggesertifikat-<serie>[-<serie>]».
    Den leses med GitHub-API-et (GH_TOKEN = github.token, actions: read; slettes med actions: write).
    Oppføringer som ikke brukes på 7 dager forsvinner av seg selv.
  - På MacBooken også i fila LOKAL_FIL, skrevet mens arkivet bygges, så merket finnes selv om Macen
    sovner midt i bygget.

Alt her er «beste forsøk»: feil gir tomme svar, aldri unntak ut til bygget.
"""
import json, os, re, subprocess, time, urllib.request

TYPER = {"DEVELOPMENT", "IOS_DEVELOPMENT", "MAC_APP_DEVELOPMENT"}
ASC = "https:" + "//api.appstoreconnect.apple.com/v1"
GH = "https:" + "//api.github.com/repos/"
PREFIKS = "byggesertifikat-"
LOKAL_FIL = os.path.expanduser("~/.kal-byggesertifikater")


def norm(s):
    return (s or "").strip().upper().lstrip("0")


# --- App Store Connect -----------------------------------------------------------------------------
def asc_token():
    import jwt  # PyJWT
    key = open(os.environ["KEY_PATH"]).read()
    now = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 600, "aud": "appstoreconnect-v1"},
                      key, algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def asc(metode, sti, tok):
    req = urllib.request.Request(ASC + sti, method=metode, headers={"Authorization": "Bearer " + tok})
    with urllib.request.urlopen(req, timeout=30) as r:
        body = r.read()
        return json.loads(body) if body else None


def utviklersertifikater(tok):
    data = asc("GET", "/certificates?limit=200&fields[certificates]=certificateType,name,displayName,serialNumber,expirationDate", tok)["data"]
    return [c for c in data if c["attributes"].get("certificateType") in TYPER]


# --- Nøkkelringen ----------------------------------------------------------------------------------
def serier_i_nokkelring(fil=""):
    """Serienumre for «Apple Development»-sertifikater i nøkkelringen (tom = søkelisten, bare på GitHub-maskinene)."""
    if not fil and os.environ.get("RUNNER_ENVIRONMENT") != "github-hosted":
        # Søkelisten på MacBooken inneholder Tors egen pålogging – den skal aldri leses som byggets.
        print("Ingen bygg-nøkkelring oppgitt utenfor GitHub-maskinene – merker ingenting.")
        return []
    cmd = ["security", "find-certificate", "-a", "-p"] + ([fil] if fil else [])
    pem = subprocess.run(cmd, capture_output=True, text=True).stdout
    serier = []
    for blokk in re.findall(r"-----BEGIN CERTIFICATE-----.*?-----END CERTIFICATE-----", pem, re.S):
        ut = subprocess.run(["openssl", "x509", "-noout", "-serial", "-subject"], input=blokk, capture_output=True, text=True).stdout
        m = re.search(r"serial=([0-9A-Fa-f]+)", ut)
        if m and re.search(r"CN\s*=\s*\"?Apple Development", ut):
            serier.append(norm(m.group(1)))
    return sorted(set(serier))


# --- Merkene i GitHub Actions-mellomlageret ---------------------------------------------------------
def _gh(metode, sti):
    tok, repo = os.environ.get("GH_TOKEN", ""), os.environ.get("GITHUB_REPOSITORY", "")
    if not tok or not repo:
        return None
    req = urllib.request.Request(GH + repo + sti, method=metode, headers={
        "Authorization": "Bearer " + tok, "Accept": "application/vnd.github+json", "User-Agent": "sertifikatmerke"})
    with urllib.request.urlopen(req, timeout=20) as r:
        body = r.read()
        return json.loads(body) if body else None


def merker_github():
    """{serie: [cache-id, …]} fra mellomlageret. Tomt hvis token mangler eller API-et feiler."""
    ut = {}
    try:
        svar = _gh("GET", f"/actions/caches?key={PREFIKS}&per_page=100") or {}
        for c in svar.get("actions_caches", []):
            if c.get("key", "").startswith(PREFIKS):
                for s in c["key"][len(PREFIKS):].split("-"):
                    if s:
                        ut.setdefault(norm(s), []).append(c["id"])
    except Exception as e:
        print(f"Fikk ikke lest merkene i mellomlageret: {e}")
    return ut


def slett_merke_github(ider):
    for i in set(ider or []):
        try:
            _gh("DELETE", f"/actions/caches/{i}")
        except Exception as e:
            print(f"Fikk ikke slettet merket {i} (forsvinner av seg selv etter 7 dager): {e}")


# --- Merkene i fila på MacBooken -------------------------------------------------------------------
def merker_lokalt():
    try:
        with open(LOKAL_FIL) as f:
            return {norm(l) for l in f if l.strip()}
    except FileNotFoundError:
        return set()


def skriv_lokalt(serier):
    tmp = LOKAL_FIL + ".tmp"
    with open(tmp, "w") as f:
        f.write("".join(s + "\n" for s in sorted(serier)))
    os.replace(tmp, LOKAL_FIL)


def legg_til_lokalt(serier):
    gamle = merker_lokalt()
    nye = set(serier) - gamle
    if nye:
        skriv_lokalt(gamle | nye)
    return nye


def fjern_lokalt(serier):
    gamle = merker_lokalt()
    if gamle & set(serier):
        skriv_lokalt(gamle - set(serier))
