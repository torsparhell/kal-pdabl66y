"""Hele veien med oppdiktede filer. Den falske Google-tjeneren svarer både kjor.py og Edge-funksjonen. Startes av kjor.sh."""
import contextlib, hashlib, http.server, importlib.util, io, json, os, pathlib, re, shlex, subprocess, sys, tempfile, threading, urllib.parse

HER = pathlib.Path(__file__).resolve().parent
TMP = pathlib.Path(tempfile.mkdtemp(prefix="arkiv-direkte-kjor.", dir=os.environ["TESTER_TMP"]))
GOOGLE = f"http://127.0.0.1:{os.environ['GOOGLE_PORT']}"
D1, D2, ANNEN = "DISKEN_EN_1", "DISKEN_TO_2", "FREMMED_DISK"
LINJE = "ARKIV projects/123456789/locations/global/workloadIdentityPools/arkiv-github/providers/github arkiv-leser@arkivleser-0a1b2c3d.iam.gserviceaccount.com"
TILBYDER, KONTO = LINJE.split()[1:]


class Google:
    """Tilstanden testene skrur på."""
    def __init__(self):
        self.filer, self.disker, self.lose = {}, [D1, D2], []
        self.sts = self.iam = 200
        self.fil_feil = None        # (kode, grunn) på nedlasting
        self.odelegg = 0            # så mange nedlastinger får feil innhold
        self.fremmed = False        # Google sier til Macen at fila ligger et annet sted
        self.skrive = False
        self.kall = []
        self.utlopt = 0


G = Google()


class Tjener(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *_):
        pass

    def svar(self, o, kode=200):
        b = o if isinstance(o, bytes) else json.dumps(o).encode()
        self.send_response(kode)
        self.send_header("content-length", str(len(b)))
        self.end_headers()
        self.wfile.write(b)

    def feil(self, kode, grunn):
        self.svar({"error": {"code": kode, "errors": [{"reason": grunn}]}}, kode)

    def do_POST(self):
        kropp = self.rfile.read(int(self.headers["content-length"]))
        G.kall.append(self.path)
        if self.path.startswith("/edge/oauth2"):
            return self.svar({"access_token": "edge-token"})
        k = json.loads(kropp)
        if self.path == "/sts":
            ok = k["subjectToken"] == "bevis.https://iam.googleapis.com/" + TILBYDER and k["audience"] == "//iam.googleapis.com/" + TILBYDER
            return self.svar({"access_token": "bytte"}) if ok and G.sts == 200 else self.feil(G.sts if G.sts != 200 else 400, "invalid")
        if self.path == f"/iam/{KONTO}:generateAccessToken":
            ok = self.headers["authorization"] == "Bearer bytte" and k["scope"] == ["https://www.googleapis.com/auth/drive.readonly"]
            return self.svar({"accessToken": "leser"}) if ok and G.iam == 200 else self.feil(G.iam if G.iam != 200 else 400, "forbidden")
        self.feil(404, "x")

    def do_GET(self):
        u = urllib.parse.urlparse(self.path)
        q = {k: v[0] for k, v in urllib.parse.parse_qs(u.query).items()}
        G.kall.append(self.path)
        if u.path == "/oidc":
            assert self.headers["authorization"] == "Bearer forespoersel"
            return self.svar({"value": "bevis." + q["audience"]})
        edge = u.path.startswith("/edge/")
        sti = u.path.split("/drive/v3/")[-1]
        if self.headers["authorization"] != ("Bearer edge-token" if edge else "Bearer leser"):
            return self.feil(401, "authError")
        if not edge and G.utlopt:
            G.utlopt -= 1
            return self.feil(401, "authError")
        if sti == "drives":
            return self.svar({"drives": [{"id": d, "capabilities": {"canAddChildren": G.skrive, "canManageMembers": False}} for d in G.disker]})
        if sti == "files":
            if q["corpora"] == "user":
                return self.svar({"files": [{"id": x} for x in G.lose]})
            if q["driveId"] not in G.disker:
                return self.feil(404, "notFound")
            return self.svar({"files": [{"id": i, "driveId": f["disk"]} for i, f in G.filer.items() if f["disk"] == q["driveId"]][:1]})
        f = G.filer.get(sti.split("/")[1])
        if not f:
            return self.feil(404, "notFound")
        if q.get("alt") != "media":
            return self.svar({"driveId": ANNEN if G.fremmed and not edge else f["disk"], "trashed": False, "size": str(len(f["data"])), "md5Checksum": hashlib.md5(f["data"]).hexdigest()})
        assert not edge, "filinnhold ble hentet gjennom Supabase"
        if G.fil_feil:
            return self.feil(*G.fil_feil)
        a, b = map(int, re.fullmatch(r"bytes=(\d+)-(\d+)", self.headers["range"]).groups())
        d = f["data"][a:b + 1]
        if G.odelegg:
            G.odelegg -= 1
            d = bytes([d[0] ^ 1]) + d[1:]
        self.svar(d, 206)


threading.Thread(target=http.server.ThreadingHTTPServer(("127.0.0.1", int(os.environ["GOOGLE_PORT"])), Tjener).serve_forever, daemon=True).start()

# Leseren på Macen, byttet med en liten etterligning: fila er JSON med én tekst per side. LES_SIDER = så mange sider per omgang
leser = TMP / "leser.py"
leser.write_text('''#!/usr/bin/env python3
import json, os, sys, time
d = open(sys.argv[1], "rb").read()[5:].strip()
try: s = json.loads(d)
except ValueError: sys.exit(4)
fra = int(sys.argv[4]); n = int(os.environ.get("LES_SIDER", "999"))
if os.environ.get("HENG"): time.sleep(5)
json.dump({"medSidetall": True, "totalt": len(s), "sider": [{"t": t, "ocr": True, "maal": {"konf": 0.9}} for t in s[fra - 1:fra - 1 + n]]}, open(sys.argv[3], "w"))
''')
leser.chmod(0o755)
os.environ.update(ARKIV_TMP=str(TMP / "arbeid"), LESER=str(leser), ACTIONS_ID_TOKEN_REQUEST_URL=GOOGLE + "/oidc?x=1", ACTIONS_ID_TOKEN_REQUEST_TOKEN="forespoersel", GITHUB_OUTPUT=str(TMP / "github"))
(TMP / "arbeid").mkdir()
spes = importlib.util.spec_from_file_location("kjor", HER.parent / "kjor.py")
K = importlib.util.module_from_spec(spes)
spes.loader.exec_module(K)
K.ADRESSE = f"http://127.0.0.1:{os.environ['EDGE_PORT']}"
K.STS, K.IAM, K.DRIVE, K.PROTO, K.PRIORITET, K.VENT, K.LEDIG, K.HENT_DEL = GOOGLE + "/sts", GOOGLE + "/iam/", GOOGLE + "/drive/v3/", "=http", [], 0, 0, 100
K.lite_batteri = lambda tekst=None: False


def sql(q):
    r = subprocess.run(shlex.split(os.environ["PSQL"]) + ["-qAt", "-v", "ON_ERROR_STOP=1", "-c", q], capture_output=True, text=True)
    if r.returncode:
        raise RuntimeError(r.stderr)
    return r.stdout.strip()


def pdf(*sider):
    return b"%PDF\n" + json.dumps(sider).encode()


NAVN = "Hemmelig tittel om Kari"


def ny(filer, direkte=True):
    global G
    G.__init__()
    K._token, K._google, K.MAKS_MIN = {}, (0.0, ""), 20
    os.environ.pop("LES_SIDER", None)
    G.filer = {i: {"disk": d, "data": data} for i, (d, data) in filer.items()}
    sql(f"""truncate arkiv.dokument, arkiv.kjoringslogg, arkiv.trafikk, arkiv.oppsett cascade; update cron.job set active = false;
      insert into arkiv.oppsett values ('disker', '{{"{D1}":"En","{D2}":"To"}}'), ('google_konto_id', 'k1'), ('google_klient_id', 'x'), ('trafikk_mb_dogn', '0'), ('trafikk_mb_30d', '0'), ('plass_mb', '440');
      """ + "".join(f"insert into arkiv.dokument (drive_id, disk, tittel, mime, mappesti, endret, storrelse, type, status, mac) values ('{i}', 'En', '{NAVN}', 'application/pdf', 'Sti', now(), {len(f['data'])}, 'pdf', 'venter', 'ko');" for i, f in G.filer.items()))
    if direkte:
        sql(f"select arkiv.direkte_sett('{LINJE}'); select arkiv.oppsett_sett('direkte', 'paa')")


LOGG = []


def gaa(hva=None):
    ut = io.StringIO()
    with contextlib.redirect_stdout(ut):
        kode = (hva or K.main)()
    LOGG.append(ut.getvalue())
    igjen = sorted(p.name for p in (TMP / "arbeid").iterdir())
    krev("arbeidsmappa er tømt for innhold", not {"fil", "del", "ut.json", "google.json"} & set(igjen), igjen)
    return kode, ut.getvalue()


antall = 0


def krev(navn, ok, mer=""):
    global antall
    antall += 1
    if not ok:
        print("FEIL ", navn, mer)
        sys.exit(1)


def status(i="fil_a"):
    return sql(f"select status || '|' || coalesce(mac, '-') || '|' || mac_forsok from arkiv.dokument where drive_id = '{i}'")


lang = pdf(*[f"Side {n} om blåbær og årsmøte på Ås \u0000 med mer tekst" for n in range(1, 8)])
tekst_i = lambda i="fil_a": sql(f"select string_agg(side || ':' || substr(tekst, 1, 6), ',' order by nr) from arkiv.bit where dokument = '{i}'")

# 1. Vanlig: to filer på hver sin disk, i flere deler, uten at noe telles som trafikk
ny({"fil_a": (D1, lang), "fil_b": (D2, pdf("Kort side med litt tekst i"))})
kode, ut = gaa()
krev("begge lest", kode == 0 and status() == "ok|ferdig|0" and status("fil_b") == "ok|ferdig|0", ut + status())
krev("alle sidene", tekst_i() == ",".join(f"{n}:Side {n}" for n in range(1, 8)), tekst_i())
krev("ingen trafikk gjennom Supabase", sql("select count(*) from arkiv.trafikk") == "0")
krev("hentet i deler", sum("alt=media" in k for k in G.kall) >= 4)
krev("sluttet fordi køen er tom", "stopp=tom\nigjen=0" in (TMP / "github").read_text())
krev("nattlig oppdatering røres ikke uten direkte_start", sql("select count(*) from cron.job where active") == "0")

# 2. Stor fil: avbrytes av tiden, fortsetter der den slapp
ny({"fil_a": (D1, lang)})
os.environ["LES_SIDER"] = "3"
start = K.time.time
klokke = [0.0]
K.time.time = lambda: start() + klokke[0]
ekte = K.kall


def kall_og_tid(inn, *a):
    if inn["handling"] == "mac_del":
        klokke[0] += 1300
    return ekte(inn, *a)


K.kall = kall_og_tid
kode, ut = gaa()
krev("pause teller ikke som forsøk", kode == 0 and status() == "venter|ko|0" and "halvlest 1" in ut and "Stoppet: tid. Igjen i køen: 1" in ut, ut + status())
krev("sidene er tatt vare på", sql("select fra_side || '+' || antall from arkiv.mac_del") == "1+3")
K.kall = ekte
kode, ut = gaa()
krev("ferdig i neste kjøring", status() == "ok|ferdig|0" and "4 sider" in ut and sql("select count(*) from arkiv.mac_del") == "0", ut)
krev("riktig rekkefølge etter avbrudd", tekst_i() == ",".join(f"{n}:Side {n}" for n in range(1, 8)), tekst_i())
K.time.time = start

# 3. Fila er endret siden den ble halvlest: begynner på nytt
ny({"fil_a": (D1, lang)})
sql("insert into arkiv.mac_del values ('fil_a', 1, 3, 'gammel', '[{\"t\":\"gammelt\"},{\"t\":\"g\"},{\"t\":\"g\"}]')")
gaa()
krev("gamle sider brukes ikke", tekst_i().startswith("1:Side 1") and tekst_i().count(":") == 7, tekst_i())

# 4. Feil kontrollsum: én gang rettes av seg selv, hver gang gir feil og ingen tekst
ny({"fil_a": (D1, pdf("Kort side med litt tekst i"))})
G.odelegg = 1
gaa()
krev("hentet på nytt etter feil kontrollsum", status() == "ok|ferdig|0")
ny({"fil_a": (D1, pdf("Kort side med litt tekst i"))})
G.odelegg = 99
kode, ut = gaa()
krev("feil kontrollsum stopper fila", status() == "feil|feil|2" and sql("select count(*) from arkiv.bit") == "0" and "feilet: henting" in ut, status() + ut)

# 5. Ting som skal stoppe alt: fila legges tilbake, og den gamle veien brukes aldri
for navn, sett, ord_ in (("feil disk", {"fremmed": True}, "utenfor"), ("Google-byttet nektes", {"sts": 403}, "lesetilgang"), ("robotkontoen nektes", {"iam": 403}, "lesetilgang"),
                         ("ikke lov å laste ned", {"fil_feil": (403, "cannotDownloadFile")}, "lesetilgang"), ("ser ikke fila", {"fil_feil": (404, "notFound")}, "lesetilgang")):
    ny({"fil_a": (D1, lang), "fil_b": (D2, lang)})
    G.__dict__.update(sett)
    kode, ut = gaa()
    krev(navn + ": stopper med feil", kode == 1 and "::error::" in ut and ord_ in ut, ut)
    krev(navn + ": fila er tilbake i køen uten forsøk", status() == "venter|ko|0" and status("fil_b") == "venter|ko|0", status())
    krev(navn + ": ingenting gjennom Supabase", sql("select count(*) from arkiv.trafikk") == "0" and sql("select count(*) from arkiv.kjoringslogg where handling = 'mac_stopp'") == "1")
    if navn == "feil disk":
        krev("innholdet ble aldri hentet", not any("alt=media" in k for k in G.kall))
sql("select public.arkiv_vakt()")
krev("nattvakta sier fra", "MacBooken stoppet: Google ga ikke lesetilgang" in sql("select tekst from feiljakt_funn"))

# 6. Forbigående feil: prøver igjen, og gir seg som «nett» uten å telle det på fila. Utløpt tilgang fornyes
ny({"fil_a": (D1, lang)})
G.fil_feil = (403, "userRateLimitExceeded")
kode, ut = gaa()
krev("travel Google er ikke en feil", kode == 0 and status() == "venter|ko|0" and "Stoppet: nett" in ut, ut)
ny({"fil_a": (D1, lang)})
G.utlopt = 1
gaa()
krev("utløpt tilgang fornyes", status() == "ok|ferdig|0")
ny({"fil_a": (D1, lang)})
G.fil_feil = (403, "cannotDownloadAbusiveFile")
gaa()
krev("én sperret fil gis opp alene", status() == "feil|feil|2")
ny({"fil_a": (D1, b"%PDF\ntull")})
gaa()
krev("ødelagt fil gis opp", status() == "feil|feil|2" and sql("select grunn from arkiv.side") == "fila kan ikke åpnes")

# 7. Direkte er ikke på: takene på null stopper alt som før, og Macen får ingen fil-ID
ny({"fil_a": (D1, lang)}, direkte=False)
kode, ut = gaa()
krev("uten direkte: stopper på taket", "Stoppet: trafikk" in ut and status() == "venter|ko|0", ut)
ny({"fil_a": (D1, lang)})
sql("select arkiv.mac_neste()")
b = sql("select mac_billett from arkiv.dokument")
krev("den gamle veien er stengt i direkte modus", K.kall({"handling": "mac_fil", "billett": b, "fra": 0})[0] == 409)
sql("delete from arkiv.oppsett where nokkel = 'direkte_konto'")
krev("på uten oppsett: stopper", K.kall({"handling": "mac_neste"}, forsok=1)[0] == 500)

# 8. Kontrollen av tilgangen, og at lesingen ikke kan startes før den er bestått
start_ = "select arkiv.direkte_start()"
ny({"fil_a": (D1, lang), "fil_b": (D2, lang)}, direkte=False)
kode, ut = gaa(K.prov_tilgang)
krev("kontroll uten oppsett", kode == 1 and "ikke lagt inn" in ut, ut)
sql(f"select arkiv.direkte_sett('{LINJE}')")
for navn, sett in (("bare én disk", {"disker": [D1]}), ("ingen disker", {"disker": []}), ("en disk for mye", {"disker": [D1, D2, ANNEN]}), ("løse filer", {"lose": ["x"]}),
                   ("kan skrive", {"skrive": True}), ("kan ikke laste ned", {"fil_feil": (403, "cannotDownloadFile")}), ("slipper ikke inn", {"iam": 403})):
    f, G.__dict__["filer"] = G.filer, G.filer
    G.__init__(); G.filer = f; K._google = (0.0, "")
    G.__dict__.update(sett)
    kode, ut = gaa(K.prov_tilgang)
    krev("kontroll: " + navn + " gir nei", kode == 1 and "::error::" in ut, ut)
    try:
        sql(start_)
        krev("start skulle vært nektet: " + navn, False)
    except RuntimeError as e:
        krev("start nektes", "ikke kontrollert" in str(e))
f = G.filer
G.__init__(); G.filer = f; K._google = (0.0, "")
kode, ut = gaa(K.prov_tilgang)
krev("kontroll: godkjent", kode == 0 and "Ser 2 av de 2" in ut and "Andre disker: 0" in ut and "GODKJENT." in ut, ut)
krev("kontrollen rører ikke køen", status() == "venter|ko|0")
krev("start går", "2 filer i kø" in sql(start_))
krev("bare vakta er på mens køen leses", sql("select string_agg(jobname, ',') from cron.job where active") == "arkiv-vakt")
gaa()
krev("nattlig oppdatering slås på når alt er lest", status() == "ok|ferdig|0" and sql("select string_agg(jobname, ',' order by jobname) from cron.job where active") == "arkiv-finn,arkiv-vakt")
sql("update cron.job set active = false")
gaa()
krev("slått av senere forblir av", sql("select count(*) from cron.job where active") == "0")
for feil in ("tull", LINJE.replace("ARKIV ", ""), LINJE + " x", LINJE.replace("iam.gserviceaccount.com", "ond.example")):
    try:
        sql(f"select arkiv.direkte_sett('{feil}')")
        krev("feil linje skulle vært nektet", False)
    except RuntimeError:
        pass

# 9. Loggen er offentlig
alt = "".join(LOGG)
for hemmelig in (NAVN, "Kari", "fil_a", "fil_b", D1, D2, ANNEN, TILBYDER, KONTO, "123456789", "leser@", "bytte", "bevis.", "blåbær", "forespoersel"):
    krev("aldri i loggen: " + hemmelig, hemmelig not in alt)
print(f"ok    kjor.py, Edge og databasen: {antall} kontroller")
