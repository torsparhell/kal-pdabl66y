#!/usr/bin/env python3
"""Leser køen til arkivet på MacBooken (23.12.2026). Startes av .github/workflows/arkiv-ocr.yml, se README.md.

Repoet og loggen er offentlige: her skrives BARE antall og tider, aldri filnavn, ID-er, mapper, tekst eller feilmeldinger fra filene.
Beviset på hvem vi er (GitHubs OIDC-token) sendes til curl på standard inn, så det ikke står i prosesslista.
"""
import collections, json, os, pathlib, re, subprocess, sys, time

ADRESSE = "https://oqdjxiokzjepznvhbvkn.supabase.co/functions/v1/arkiv-indekser"
MAPPE = pathlib.Path(os.environ["ARKIV_TMP"])
LESER = os.environ["LESER"]
MAKS_MIN = float(os.environ.get("MAKS_MIN") or 20)      # ingen ny fil startes etter dette
MAKS_FILER = int(os.environ.get("MAKS_FILER") or 100000)
FIL_MIN = 40                                            # en stor skannet perm kan ta tid
PRIORITET = ["/usr/sbin/taskpolicy", "-b", "/usr/bin/nice", "-n", "15"]

MIN_BATTERI = 20                                        # leser også på batteri, så lenge det er over 20 % (Tor 25.12.2026)

_token = (0.0, "")


def lite_batteri(tekst=None):
    if tekst is None:
        tekst = subprocess.run(["/usr/bin/pmset", "-g", "batt"], capture_output=True, text=True).stdout
    prosent = re.search(r"(\d+)%", tekst)
    return "Battery Power" in tekst and (not prosent or int(prosent[1]) <= MIN_BATTERI)


def token():
    global _token
    if time.time() - _token[0] > 200:
        url = os.environ["ACTIONS_ID_TOKEN_REQUEST_URL"] + "&audience=arkiv-ocr"
        r = subprocess.run(["/usr/bin/curl", "-sf", "--max-time", "30", "--retry", "3", "-K", "-", url], capture_output=True, text=True,
                           input=f'header = "Authorization: Bearer {os.environ["ACTIONS_ID_TOKEN_REQUEST_TOKEN"]}"\n')
        try:
            _token = (time.time(), json.loads(r.stdout)["value"])
        except (ValueError, KeyError):
            return None     # nettet er borte (Macen sov, 24.12.2026): kall() prøver igjen
    return _token[1]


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


def main():
    start, tall, sider, tid_les, tid_nett, mb = time.time(), collections.Counter(), 0, 0.0, 0.0, 0.0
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
        ut.unlink(missing_ok=True)
        grunn = None
        if not hent(jobb, fil):
            grunn = "henting"
        else:
            mb += fil.stat().st_size / 1048576
            t1 = time.time()
            tid_nett += t1 - t0
            try:
                k = subprocess.run(PRIORITET + [LESER, str(fil), jobb["type"], str(ut)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=FIL_MIN * 60).returncode
                grunn = None if k == 0 and ut.exists() else {3: "last", 4: "ugyldig"}.get(k, "stoppet")
            except subprocess.TimeoutExpired:
                grunn = "tid"
            tid_les += time.time() - t1
        if grunn is None:
            svar = json.loads(ut.read_text(encoding="utf-8"))
            kode, _ = kall({"handling": "mac_tekst", "billett": jobb["billett"], "ms": round((time.time() - t0) * 1000), **svar})
            if not kode:        # filen legges tilbake i køen av seg selv
                stopp = "nett"
                break
            if kode == 200:
                sider += len(svar["sider"])
            else:
                grunn = "levering"
        if grunn:
            kall({"handling": "mac_feil", "billett": jobb["billett"], "kode": grunn})
        tall[f"{jobb['type']} {'lest' if grunn is None else 'feilet: ' + grunn}"] += 1
        for f in (fil, ut):
            f.unlink(missing_ok=True)
        paa_rad = 0 if grunn is None else paa_rad + 1
        if paa_rad >= 8:
            print("::error::Åtte filer på rad feilet – stopper.")
            stopp = "feil"
            break
    minutter = (time.time() - start) / 60
    tekst = (f"{sum(tall.values())} filer, {sider} sider på {minutter:.1f} min (lesing {tid_les / 60:.1f}, henting {tid_nett / 60:.1f}), {mb:.0f} MB hentet. "
             f"Stoppet: {stopp}. Igjen i køen: {igjen}. " + ", ".join(f"{k} {v}" for k, v in sorted(tall.items())))
    print(tekst)
    for navn, linje in (("GITHUB_STEP_SUMMARY", tekst), ("GITHUB_OUTPUT", f"stopp={stopp}\nigjen={igjen}")):
        with open(os.environ.get(navn, os.devnull), "a") as f:
            f.write(linje + "\n")
    return 1 if stopp == "feil" else 0


if __name__ == "__main__":
    sys.exit(main())
