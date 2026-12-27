#!/usr/bin/env python3
"""Leser køen til arkivet på MacBooken (23.12.2026). Startes av .github/workflows/arkiv-ocr.yml, se README.md.

Repoet og loggen er offentlige: her skrives BARE antall og tider, aldri filnavn, ID-er, mapper, tekst eller feilmeldinger fra filene.
Beviset på hvem vi er (GitHubs OIDC-token) og Google-tokenet sendes til curl på standard inn, så de ikke står i prosesslista.

RETT FRA GOOGLE (27.12.2026): er det slått på i arkivet, kommer filene rett fra Google Disk med en egen lesetilgang til de to diskene.
Virker ikke det, stopper kjøringen og sier fra – den gamle veien gjennom Supabase brukes aldri som reserve.
  kjor.py                les køen
  kjor.py prov-tilgang   kontroller tilgangen, les ingenting fra køen
"""
import collections, hashlib, json, os, pathlib, re, shutil, subprocess, sys, time, urllib.parse

ADRESSE = "https://oqdjxiokzjepznvhbvkn.supabase.co/functions/v1/arkiv-indekser"
MAPPE = pathlib.Path(os.environ["ARKIV_TMP"])
LESER = os.environ["LESER"]
MAKS_MIN = float(os.environ.get("MAKS_MIN") or 20)      # ingen ny fil startes etter dette
MAKS_FILER = int(os.environ.get("MAKS_FILER") or 100000)
FIL_MIN = 40                                            # en stor skannet perm kan ta tid
PRIORITET = ["/usr/sbin/taskpolicy", "-b", "/usr/bin/nice", "-n", "15"]

DEL_SEK = 240                                           # store PDF-er leses i omganger på fire minutter, så ingenting går tapt ved avbrudd
HENT_DEL = 64 * 1024 * 1024
MAKS_BYTES = 2 * 1024 ** 3
LEDIG = 5 * 1024 ** 3                                   # så mye skal være ledig på disken etter nedlastingen
STS = "https://sts.googleapis.com/v1/token"
IAM = "https://iamcredentials.googleapis.com/v1/projects/-/serviceAccounts/"
DRIVE = "https://www.googleapis.com/drive/v3/"
LESE = "https://www.googleapis.com/auth/drive.readonly"
PROTO = "=https"
VENT = 5                                                # sekunder mellom forsøk (ganger antall forsøk)

MIN_BATTERI = 20                                        # leser også på batteri, så lenge det er over 20 % (Tor 25.12.2026)

_token = {}
_google = (0.0, "")


class Stopp(Exception):
    """Noe som ikke er fila sin feil: legg den tilbake og avslutt. kode: tilgang | disk | plass_mac | nett"""
    def __init__(self, kode):
        super().__init__(kode)
        self.kode = kode


class Utlopt(Exception):
    """Google-tokenet gjelder ikke lenger."""


def lite_batteri(tekst=None):
    if tekst is None:
        tekst = subprocess.run(["/usr/bin/pmset", "-g", "batt"], capture_output=True, text=True).stdout
    prosent = re.search(r"(\d+)%", tekst)
    return "Battery Power" in tekst and (not prosent or int(prosent[1]) <= MIN_BATTERI)


def token(mottaker="arkiv-ocr"):
    """GitHubs bevis på hvem vi er. Gjelder bare for mottakeren det er laget til."""
    if time.time() - _token.get(mottaker, (0.0, ""))[0] > 200:
        url = os.environ["ACTIONS_ID_TOKEN_REQUEST_URL"] + "&audience=" + urllib.parse.quote(mottaker, safe="")
        r = subprocess.run(["/usr/bin/curl", "-sf", "--max-time", "30", "--retry", "3", "-K", "-", url], capture_output=True, text=True,
                           input=f'header = "Authorization: Bearer {os.environ["ACTIONS_ID_TOKEN_REQUEST_TOKEN"]}"\n')
        try:
            _token[mottaker] = (time.time(), json.loads(r.stdout)["value"])
        except (ValueError, KeyError):
            return None     # nettet er borte (Macen sov, 24.12.2026): kall() prøver igjen
    return _token[mottaker][1]


def kall(inn, ut=None, forsok=4):
    """Svarer (statuskode, svarhoder). Innholdet skrives til fila `ut`."""
    data = MAPPE / "inn.json"
    data.write_text(json.dumps(inn, ensure_ascii=False), encoding="utf-8")
    ut = ut or MAPPE / "svar.json"
    kode = 0
    for n in range(forsok):
        bevis = token()
        if not bevis:
            time.sleep(10 * (n + 1))
            continue
        r = subprocess.run(["/usr/bin/curl", "-s", "--max-time", "170", "-K", "-", "-D", str(MAPPE / "hoder"), "-o", str(ut), "-w", "%{http_code}",
                            "-H", "content-type: application/json", "--data-binary", f"@{data}", ADRESSE],
                           capture_output=True, text=True, input=f'header = "Authorization: Bearer {bevis}"\n')
        kode = int(r.stdout or 0) if r.returncode == 0 else 0
        if kode and kode < 500:
            break
        time.sleep(5 * (n + 1))
    return kode, (MAPPE / "hoder").read_text(errors="replace").lower() if (MAPPE / "hoder").exists() else ""


# ---------- Rett fra Google ----------
def sitat(s):
    return '"' + str(s).replace("\\", "\\\\").replace('"', '\\"') + '"'


def curl(url, ut, hode=None, kropp=None, omrade=None, maks=120):
    """Ett kall. Alt som er hemmelig eller peker på en fil, går på standard inn. Svarer statuskoden (0 = kom ikke fram)."""
    linjer = ["url = " + sitat(url), "output = " + sitat(ut), "proto = " + sitat(PROTO)]
    if hode:
        linjer.append("header = " + sitat("Authorization: Bearer " + hode))
    if omrade:
        linjer.append("range = " + sitat(omrade))
    if kropp is not None:
        linjer += ["header = " + sitat("content-type: application/json"), "data-raw = " + sitat(json.dumps(kropp))]
    pathlib.Path(ut).unlink(missing_ok=True)
    r = subprocess.run(["/usr/bin/curl", "-q", "-g", "-s", "--connect-timeout", "20", "--speed-limit", "2000", "--speed-time", "60", "--max-time", str(maks), "-w", "%{http_code}", "-K", "-"],
                       capture_output=True, text=True, input="\n".join(linjer) + "\n")
    return int(r.stdout or 0) if r.returncode == 0 else 0


def grunn_i(fil):
    """Googles korte grunn (aldri skrevet ut)."""
    try:
        f = json.loads(pathlib.Path(fil).read_text(encoding="utf-8")[:20000])["error"]
        return (f.get("errors") or [{}])[0].get("reason") or f.get("status") or ""
    except (ValueError, KeyError, OSError, AttributeError, TypeError):
        return ""


FORBIGAAENDE = ("rateLimitExceeded", "userRateLimitExceeded", "sharingRateLimitExceeded", "downloadQuotaExceeded", "backendError", "internalError")
BARE_FILA = ("cannotDownloadAbusiveFile", "fileNotDownloadable")


def google_kall(url, hode=None, kropp=None, omrade=None, ut=None, maks=120):
    """Prøver igjen når nettet eller Google svikter. Nektes vi adgang, stopper alt. Svarer None når bare denne fila ikke kan hentes."""
    ut = ut or MAPPE / "google.json"
    for n in range(5):
        kode = curl(url, ut, hode, kropp, omrade, maks)
        if kode in (200, 206):
            return ut
        grunn = grunn_i(ut)
        ut.unlink(missing_ok=True)
        if kode == 401 and hode:
            raise Utlopt()
        if 400 <= kode < 500 and kode not in (408, 429) and grunn not in FORBIGAAENDE:
            if grunn in BARE_FILA:
                return None
            raise Stopp("tilgang")
        time.sleep(VENT * (n + 1))
    raise Stopp("nett")


def google_token(d, nytt=False):
    """GitHubs bevis byttes mot et Google-token som bare kan lese i Disk og varer høyst en time. Ingen nøkkel er lagret noe sted."""
    global _google
    if nytt or time.time() - _google[0] > 45 * 60:
        bevis = token("https://iam.googleapis.com/" + d["tilbyder"])
        if not bevis:
            raise Stopp("nett")
        svar = MAPPE / "google.json"
        try:
            google_kall(STS, kropp={"grantType": "urn:ietf:params:oauth:grant-type:token-exchange", "audience": "//iam.googleapis.com/" + d["tilbyder"],
                                    "scope": "https://www.googleapis.com/auth/cloud-platform", "requestedTokenType": "urn:ietf:params:oauth:token-type:access_token",
                                    "subjectTokenType": "urn:ietf:params:oauth:token-type:jwt", "subjectToken": bevis})
            bytte = json.loads(svar.read_text())["access_token"]
            google_kall(IAM + d["konto"] + ":generateAccessToken", hode=bytte, kropp={"scope": [LESE], "lifetime": "3600s"})
            _google = (time.time(), json.loads(svar.read_text())["accessToken"])
        except (Utlopt, ValueError, KeyError):
            raise Stopp("tilgang")
        finally:
            svar.unlink(missing_ok=True)
    return _google[1]


def google(d, sti, **a):
    try:
        return google_kall(DRIVE + sti, hode=google_token(d), **a)
    except Utlopt:
        try:
            return google_kall(DRIVE + sti, hode=google_token(d, nytt=True), **a)
        except Utlopt:
            raise Stopp("tilgang")


def google_json(d, sti):
    ut = google(d, sti)
    if ut is None:
        raise Stopp("tilgang")
    try:
        return json.loads(ut.read_text(encoding="utf-8"))
    except ValueError:
        raise Stopp("nett")
    finally:
        ut.unlink(missing_ok=True)


def hent_direkte(jobb, fil):
    """Henter fila i deler. Google må selv si at den ligger på en av de to diskene, og størrelse og kontrollsum må stemme."""
    d = jobb["direkte"]
    adr = "files/" + urllib.parse.quote(d["fil"], safe="")
    m = google_json(d, adr + "?supportsAllDrives=true&fields=driveId,trashed,size,md5Checksum")
    if not m.get("driveId") or m["driveId"] not in d["disker"] or m["driveId"] != d["disk"]:
        raise Stopp("disk")
    storrelse, md5 = int(m.get("size") or 0), m.get("md5Checksum")
    if m.get("trashed") or not md5 or md5 != d["md5"] or not 0 < storrelse <= MAKS_BYTES:
        return False            # endret eller slettet akkurat nå
    if shutil.disk_usage(MAPPE).free < storrelse + LEDIG:
        raise Stopp("plass_mac")
    for _ in range(2):          # feil kontrollsum: hent den én gang til
        sum_, del_ = hashlib.md5(), MAPPE / "del"
        with fil.open("wb") as f:
            while f.tell() < storrelse:
                til = min(f.tell() + HENT_DEL, storrelse) - 1
                fikk = google(d, adr + "?alt=media&supportsAllDrives=true", omrade=f"{f.tell()}-{til}", ut=del_, maks=1800)
                if fikk is None:
                    return False
                if del_.stat().st_size != til - f.tell() + 1:
                    break       # Google ga noe annet enn det vi ba om
                with del_.open("rb") as inn:
                    for bit in iter(lambda: inn.read(1024 * 1024), b""):
                        f.write(bit)
                        sum_.update(bit)
                del_.unlink()
        del_.unlink(missing_ok=True)
        if fil.stat().st_size == storrelse and sum_.hexdigest() == md5:
            return True
    return False


def prov_tilgang():
    """Ser vi de to diskene, og bare dem? Leser én byte av én fil på hver disk for å se at lesing virker. Skriver bare antall."""
    kode, _ = kall({"handling": "mac_tilgang"})
    if kode != 200:
        print("::error::" + ("Oppsettet fra Google er ikke lagt inn i arkivet ennå." if kode == 409 else f"Arkivet svarte {kode or 'ikke'}."))
        return 1
    d = json.loads((MAPPE / "svar.json").read_text())
    tall = {"vare": 0, "lesbare": 0, "andre": 0, "losefiler": 0, "skrive": 0}
    try:
        side = ""
        while side is not None:
            l = google_json(d, "drives?pageSize=100&fields=nextPageToken,drives(id,capabilities(canAddChildren,canManageMembers,canDeleteDrive))" + side)
            for x in l.get("drives", []):
                tall["vare" if x["id"] in d["disker"] else "andre"] += 1
                tall["skrive"] += any((x.get("capabilities") or {}).values())
            side = "&pageToken=" + urllib.parse.quote(l["nextPageToken"], safe="") if l.get("nextPageToken") else None
        # Filer som er delt med kontoen utenom diskene
        l = google_json(d, "files?corpora=user&pageSize=100&fields=files(id,driveId)")
        tall["losefiler"] = sum(x.get("driveId") not in d["disker"] for x in l.get("files", []))
        for disk in d["disker"]:
            if not tall["vare"]:
                break
            q = urllib.parse.quote("trashed = false and mimeType = 'application/pdf'", safe="")
            try:
                l = google_json(d, f"files?corpora=drive&driveId={urllib.parse.quote(disk, safe='')}&includeItemsFromAllDrives=true&supportsAllDrives=true&pageSize=1&fields=files(id,driveId)&q={q}")
                for x in l.get("files", []):
                    fikk = google(d, f"files/{urllib.parse.quote(x['id'], safe='')}?alt=media&supportsAllDrives=true", omrade="0-0")
                    tall["lesbare"] += x.get("driveId") == disk and fikk is not None and fikk.stat().st_size == 1
            except Stopp as s:
                if s.kode == "nett":
                    raise       # ellers: den disken kan ikke leses, og tallene sier det
        (MAPPE / "google.json").unlink(missing_ok=True)
    except Stopp as s:
        print("::error::" + ("Google slapp oss ikke inn. Er oppsettet kjørt ferdig? Nye tilganger kan bruke noen minutter." if s.kode == "tilgang" else "Fikk ikke svar fra Google – prøv igjen."))
        kall({"handling": "mac_tilgang_svar", **tall})
        return 1
    kode, _ = kall({"handling": "mac_tilgang_svar", **tall})
    ok = kode == 200 and json.loads((MAPPE / "svar.json").read_text()).get("ok") is True
    tekst = (f"Ser {tall['vare']} av de {len(d['disker'])} arkivdiskene (kan lese filer på {tall['lesbare']}). Andre disker: {tall['andre']}. "
             f"Filer utenom diskene: {tall['losefiler']}. Disker den kan endre: {tall['skrive']}. " + ("GODKJENT." if ok else "IKKE GODKJENT."))
    print(tekst if ok else "::error::" + tekst)
    with open(os.environ.get("GITHUB_STEP_SUMMARY", os.devnull), "a") as f:
        f.write(tekst + "\n")
    return 0 if ok else 1


# ---------- Gjennom Supabase (når direkte ikke er slått på) ----------
def hent(jobb, fil):
    """Henter innholdet i deler på 24 MB. Nedskalerte bilder kommer hele i ett svar (x-hel)."""
    with fil.open("wb") as f:
        while True:
            fra, del_ = f.tell(), MAPPE / "del"
            kode, hoder = kall({"handling": "mac_fil", "billett": jobb["billett"], "fra": fra}, del_)
            if kode != 200 or not del_.exists() or not del_.stat().st_size:
                return False
            f.write(del_.read_bytes())
            del_.unlink()
            if "x-hel: ja" in hoder or f.tell() >= jobb["bytes"]:
                return True


def les_fil(jobb, fil, ut, start, tall):
    """Leser fila og leverer teksten. Svarer grunnen til at det feilet, None når den er ferdig, eller «pause» når resten tas neste gang."""
    fra, t0 = int(jobb.get("fra_side") or 1), time.time()
    biter = "direkte" in jobb           # bare direkte modus tar vare på halvleste filer
    while True:
        ut.unlink(missing_ok=True)
        t1 = time.time()
        try:
            arg = [str(fra), str(DEL_SEK)] if biter else []
            k = subprocess.run(PRIORITET + [LESER, str(fil), jobb["type"], str(ut)] + arg, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                               timeout=DEL_SEK + 600 if biter else FIL_MIN * 60).returncode
        except subprocess.TimeoutExpired:
            return "tid"
        finally:
            tall["les"] += time.time() - t1
        if k != 0 or not ut.exists():
            return {3: "last", 4: "ugyldig"}.get(k, "stoppet")
        svar = json.loads(ut.read_text(encoding="utf-8"))
        n = len(svar["sider"])
        if not n:
            return "ugyldig"
        ferdig = not biter or fra - 1 + n >= svar["totalt"]
        if ferdig:
            kode, _ = kall({"handling": "mac_tekst", "billett": jobb["billett"], "fra": fra, "ms": round((time.time() - t0) * 1000), **svar})
        else:
            kode, _ = kall({"handling": "mac_del", "billett": jobb["billett"], "fra": fra, "md5": jobb["direkte"]["md5"], "sider": svar["sider"]})
        if not kode:
            raise Stopp("nett")
        if kode != 200:
            return "levering"
        tall["sider"] += n
        fra += n
        if ferdig:
            return None
        if time.time() - start > MAKS_MIN * 60 or lite_batteri():
            return "pause"


def main():
    start, tall, maalt, tid_nett, mb = time.time(), collections.Counter(), {"les": 0.0, "sider": 0}, 0.0, 0.0
    stopp, igjen, forste, paa_rad = "tid", 0, True, 0
    while time.time() - start < MAKS_MIN * 60 and sum(tall.values()) < MAKS_FILER:
        if lite_batteri():
            stopp = "batteri"
            break
        kode, _ = kall({"handling": "mac_neste", "start": forste})
        forste = False
        if not kode:
            stopp = "nett"
            break
        if kode != 200:
            print(f"::error::Arkivet svarte {kode or 'ikke'} på «neste fil».")
            stopp = "feil"
            break
        jobb = json.loads((MAPPE / "svar.json").read_text())
        igjen = jobb.get("igjen", 0)
        if "stopp" in jobb:
            stopp = jobb["stopp"]
            break
        fil, ut, t0 = MAPPE / "fil", MAPPE / "ut.json", time.time()
        try:
            hentet = hent_direkte(jobb, fil) if "direkte" in jobb else hent(jobb, fil)
            tid_nett += time.time() - t0
            if hentet:
                mb += fil.stat().st_size / 1048576
                grunn = les_fil(jobb, fil, ut, start, maalt)
            else:
                grunn = "henting"
        except Stopp as s:
            igjen += 1
            kall({"handling": "mac_tilbake", "billett": jobb["billett"]})
            stopp = "nett" if s.kode == "nett" else "feil"
            if stopp == "feil":
                kall({"handling": "mac_stopp", "kode": s.kode})
                hvorfor = {"tilgang": "Google ga ikke lesetilgang", "disk": "Google sier at en fil ligger utenfor de to diskene", "plass_mac": "For lite ledig plass på MacBooken"}[s.kode]
                print(f"::error::{hvorfor} – stopper. Ingenting er hentet gjennom Supabase i stedet.")
            break
        finally:
            for f in (fil, ut, MAPPE / "del", MAPPE / "google.json", MAPPE / "inn.json"):
                f.unlink(missing_ok=True)
            shutil.rmtree(MAPPE / "pakket-ut", ignore_errors=True)
        if grunn == "pause":
            igjen += 1
            kall({"handling": "mac_tilbake", "billett": jobb["billett"]})
            tall[f"{jobb['type']} halvlest"] += 1
            continue
        if grunn:
            kall({"handling": "mac_feil", "billett": jobb["billett"], "kode": grunn})
        tall[f"{jobb['type']} {'lest' if grunn is None else 'feilet: ' + grunn}"] += 1
        paa_rad = 0 if grunn is None else paa_rad + 1
        if paa_rad >= 8:
            print("::error::Åtte filer på rad feilet – stopper.")
            stopp = "feil"
            break
    minutter = (time.time() - start) / 60
    tekst = (f"{sum(tall.values())} filer, {maalt['sider']} sider på {minutter:.1f} min (lesing {maalt['les'] / 60:.1f}, henting {tid_nett / 60:.1f}), {mb:.0f} MB hentet. "
             f"Stoppet: {stopp}. Igjen i køen: {igjen}. " + ", ".join(f"{k} {v}" for k, v in sorted(tall.items())))
    print(tekst)
    for navn, linje in (("GITHUB_STEP_SUMMARY", tekst), ("GITHUB_OUTPUT", f"stopp={stopp}\nigjen={igjen}")):
        with open(os.environ.get(navn, os.devnull), "a") as f:
            f.write(linje + "\n")
    return 1 if stopp == "feil" else 0


if __name__ == "__main__":
    sys.exit(prov_tilgang() if sys.argv[1:] == ["prov-tilgang"] else main())
