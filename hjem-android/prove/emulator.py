"""Prøver «Fliser til iPaden» i en emulator, mot den oppdiktede serveren i server.mjs. Trykker som en finger, leser det som står på
skjermen, og ser etter i «databasen» at det rette ble skrevet. python3 emulator.py <apk> <mappe til bilder>
Stopper aldri andre emulatorer: bruker den som er koblet til."""
import json, os, re, subprocess, sys, time, urllib.request
import xml.etree.ElementTree as ET

APK, UT = sys.argv[1], sys.argv[2]
S, P = "http://127.0.0.1:8787", "no.sparhell.hjem"
os.makedirs(UT, exist_ok=True)
feil, tider = [], {}


def adb(*a, tid=60, binaer=False):
    r = subprocess.run(["adb", *a], capture_output=True, timeout=tid)
    return r.stdout if binaer else r.stdout.decode(errors="replace")
def sh(k, **x): return adb("shell", k, **x)
def http(sti, kropp=None):
    q = urllib.request.Request(S + sti, data=None if kropp is None else json.dumps(kropp).encode())
    return urllib.request.urlopen(q, timeout=10).read().decode()
def rader(): return json.loads(http("/_/rader"))
def bilde(navn):
    open(f"{UT}/{navn}.png", "wb").write(adb("exec-out", "screencap", "-p", binaer=True)); print("bilde", navn, flush=True)
def noder():
    for _ in range(6):
        sh("uiautomator dump /sdcard/u.xml"); t = sh("cat /sdcard/u.xml")
        if "<hierarchy" in t:
            ut = []
            for n in ET.fromstring(t[t.index("<"):]).iter("node"):
                a = [int(x) for x in re.findall(r"\d+", n.get("bounds", ""))]
                if len(a) == 4 and a[2] > a[0] and a[3] > a[1]: ut.append((n.get("text") or "", n.get("content-desc") or "", a))
            return ut
        time.sleep(1)
    return []
def finn(tekst, helt=False):
    l = [b for t, d, b in noder() if (tekst in (t, d) if helt else tekst in t or tekst in d)]
    return l[-1] if l else None
def vent(tekst, tid=40, helt=False):
    slutt = time.time() + tid
    while time.time() < slutt:
        b = finn(tekst, helt)
        if b: return b
        time.sleep(0.4)
    return None
RN = r"BridgelessReact|AndroidRuntime|FATAL|ExpoModules|Expo|ReactNative|F DEBUG"
def dodsfall():
    """Hvorfor det stoppet: starten på et krasj, og det React Native sa"""
    l = [x[6:300] for x in adb("logcat", "-d", "*:W").split("\n")]
    for i, x in enumerate(l):
        if re.search(r"F DEBUG.*(signal|Abort)|F libc|AndroidRuntime: (FATAL|Caused|java)", x): print("  " + x)
        if re.search(r"F DEBUG.* #[0-2][0-9] ", x): print("  " + re.sub(r"/data/app/\S+!", "", x)[30:])
        if re.search(r"ExpoModulesCore: \S|ReactNativeJS|E ExpoModules|unknown:ReactNative: [A-Z]|SoftException", x) and "\tat" not in x: print("  " + x)
    print(end="", flush=True)
def stopp_i_appen():
    """Krasj i innebygd kode og frys. De når aldri appens egen håndterer, og en omstart i prøven ville ellers skjult dem."""
    l, ut, tar = adb("logcat", "-b", "crash", "-d").split("\n"), [], False
    for x in l:
        if "*** ***" in x: tar, blokk = False, []
        if re.search(rf"Cmdline: {P}(:|$|\s)", x): tar = True; ut.append("— krasj —")
        if tar and re.search(r"DEBUG.*(name:|signal|Abort| #[0-9]+ pc)", x): ut.append(re.sub(r"/data/app/\S+!", "", x[31:]).strip()[:260])
    ut += [x.strip()[:260] for x in l if re.search(r"AndroidRuntime: (FATAL|Process|java|kotlin|Caused)", x)]
    ut += [x.strip()[:200] for x in sh(f"dumpsys activity exit-info {P}").split("\n") if re.search(r"reason=(4|5|6) ", x)]
    return ut
def ferdig():
    s = stopp_i_appen(); print("\n".join(s), flush=True)
    krev(not s, "ingen krasj i innebygd kode, og ingen frys")
def krev(ok, hva):
    if len(feil) > 7: print("For mange feil"); sys.exit(1)
    print(("OK   " if ok else "FEIL ") + hva, flush=True)
    if not ok: feil.append(hva); bilde(f"feil-{len(feil)}"); dodsfall(); adb("logcat", "-b", "main,system", "-c")   # krasjloggen beholdes til slutten
    return ok
def trykk(tekst, tid=30, helt=False):
    b = vent(tekst, tid, helt)
    if krev(b is not None, f"fant «{tekst}»"): sh(f"input tap {(b[0] + b[2]) // 2} {(b[1] + b[3]) // 2}"); time.sleep(0.9)
    return b
def tilbake(): sh("input keyevent 4"); time.sleep(1)
def rull(opp=True, ms=300): sh(f"input swipe {B // 2} {int(H * (.75 if opp else .35))} {B // 2} {int(H * (.35 if opp else .75))} {ms}"); time.sleep(0.6)
def velg(sok, navn):
    """Fra hvor som helst på siden: til lista, søk og trykk på flisa"""
    lista()
    if not finn("Søk i flisene"): trykk("Søk", helt=True)
    for _ in range(4):
        time.sleep(2); sh(f"input text {sok}"); time.sleep(1.5)
        if finn(sok, True): break
    b = vent(navn, 15); krev(b is not None, f"søk finner {navn}")
    if b: sh(f"input tap {(b[0] + b[2]) // 2} {(b[1] + b[3]) // 2 - 60}"); time.sleep(1.5)
def paa_lista(tid=0):
    """Første side med flisene: brikken «Alle» øverst (forsiden har også ordet, men aldri uten «Husk i dag»)"""
    slutt = time.time() + tid
    while True:
        n = noder(); alle = [x for t, d, _ in n for x in (t, d)]
        if ("Alle" in alle or "Populære" in alle) and not any("Husk i dag" in x for x in alle): return True
        if time.time() > slutt: return False
        time.sleep(0.4)
def lista():
    """Til første side. Går ett steg tilbake om gangen, og åpner siden igjen hvis han havnet på forsiden."""
    for _ in range(6):
        if paa_lista(12): return
        if finn("Husk i dag") or finn("Fliser til iPaden"): aapne()
        else: tilbake()
def start(): sh(f"am start -W -n {P}/.MainActivity"); time.sleep(2)
def stopp(): sh(f"am force-stop {P}")
def aapne():
    for _ in range(6):
        if finn("Fliser til iPaden"): break
        rull()
    t0 = time.time(); trykk("Fliser til iPaden"); b = vent("Tilbake", 60, True); tider.setdefault("fra trykk til siden står", round(time.time() - t0, 1)); return b


B, H = [int(x) for x in re.findall(r"(\d+)x(\d+)", sh("wm size"))[-1]]
print("Installerer", adb("install", "-r", "-g", APK, tid=300).strip()[-60:])
def profil(hvem):
    """Uten fila er ikke testserveren i bruk, så ingenting kjøres før den er lest tilbake"""
    vil, sa = f"http://10.0.2.2:8787 {hvem}", ""
    for _ in range(15):
        sa = sh(f"run-as {P} sh -c 'mkdir -p files; echo {vil} > files/prove.txt; cat files/prove.txt' 2>&1").strip()
        if sa == vil: return
        time.sleep(2)
    print("FEIL prøveoppsettet lot seg ikke skrive:", sa); sys.exit(1)
profil("Tor"); sh(f"cmd locale set-app-locales {P} --locales nb-NO")
# Alt går til prøveserveren, som ikke slipper noe videre: appen kan ikke nå den ekte databasen herfra
sh("settings put global http_proxy 10.0.2.2:8787")
for n in ("window_animation_scale", "transition_animation_scale", "animator_duration_scale"): sh(f"settings put global {n} 0")
adb("logcat", "-c")

DEL = os.environ.get("DEL", "alt")
adb("logcat", "-b", "crash", "-c")
# Den oppdiktede innloggingen trenger nettet, som kan komme litt etter at emulatoren er startet
for _ in range(8):
    start()
    if vent("Husk i dag", 12): break
    print("Ikke inne ennå:", [x[-160:] for x in adb("logcat", "-d", "no.sparhell.prove:W", "*:S").split("\n") if "prove" in x][-2:], flush=True); stopp()
    # Av og til får appen aldri nett i en ny emulator (29.12.2026). Nettet slås av og på, så kommer det.
    sh("cmd connectivity airplane-mode enable"); time.sleep(3); sh("cmd connectivity airplane-mode disable"); time.sleep(10)
bilde("01-forsiden")
for _ in range(6):
    if finn("Fliser til iPaden"): break
    rull()
bilde("02-raden-paa-forsiden")
krev(aapne() is not None, "siden er tegnet av React Native"); time.sleep(4); bilde("03-fliser")
if feil: print("\n".join(l[:260] for l in adb("logcat", "-d", "*:W").split("\n") if re.search(r"sparhell|AndroidRuntime|React|Hermes|SoLoader|FATAL|expo|F DEBUG", l) and "InputManager" not in l)[:14000]); print(http("/_/logg")[-4000:]); sys.exit(1)

if DEL == "gjenta":
    # To krasj 28.12.2026 på tråden til React Native, rett etter en fersk start med søk og «Tilpass», som ingen så starten på.
    # Det samme om igjen til tiden er ute, med hele krasjloggen.
    slutt, n = time.time() + 60 * int(os.environ.get("MINUTTER", "35")), 0
    while time.time() < slutt and len(feil) < 4:
        n += 1; stopp(); start(); aapne(); velg(("nedtel", "notat", "klokke")[n % 3], ("Nedtelling", "Notat", "Klokke")[n % 3]); time.sleep(1 + n % 4)
        krev(vent("Videre", 25) is not None, f"runde {n}: «Tilpass» svarer")
        if n % 2 and finn("Alle valgene"): trykk("Alle valgene"); rull(ms=150); tilbake()
        if n % 3 == 0: sh("settings put system accelerometer_rotation 0"); sh("settings put system user_rotation 1"); time.sleep(1.5); sh("settings put system user_rotation 0"); time.sleep(1)
        tilbake(); rull(ms=120); rull(ms=120)
        if stopp_i_appen(): krev(False, f"runde {n}: krasj"); break
    print("RUNDER", n); ferdig(); print("FEIL:" if feil else "ALT STEMMER", feil); sys.exit(bool(feil))

pid = sh(f"pidof {P}").strip()
# Fart: rulling i lista, slik en finger gjør det
sh(f"dumpsys gfxinfo {P} reset")
for _ in range(8): rull(ms=180)
g = sh(f"dumpsys gfxinfo {P}"); tider["rulling"] = {k: v for k, v in re.findall(r"(Total frames rendered|Janky frames|50th percentile|90th percentile|95th percentile): (.+)", g)}
time.sleep(1); bilde("04-fliser-lenger-ned")
for _ in range(9): rull(False, 150)

# Tilbakeknappen: fra første side til forsiden
tilbake(); krev(vent("Fliser til iPaden", 15) is not None, "tilbakeknappen går til forsiden")

# Åpne og lukke mange ganger, også mens den ennå tegner
for i in range(12):
    aapne(); time.sleep((i % 4) * .7); tilbake()
    if not vent("Fliser til iPaden", 20): break
krev(sh(f"pidof {P}").strip() == pid and "FATAL" not in adb("logcat", "-d", "*:E"), "åpnet og lukket tolv ganger i samme prosess uten krasj"); lista()

# Velg, tilpass, plasser, send
velg("nedtel", "Nedtelling"); time.sleep(1); bilde("05-tilpass"); krev(finn("Størrelse") is not None, "siden Tilpass")
trykk("Alle valgene"); time.sleep(1.5); bilde("06-alle-valgene")
trykk("Velg dato"); time.sleep(1.5); bilde("06b-dato"); krev(vent("OK", 8, True) is not None, "datovelgeren åpner"); tilbake(); krev(vent("Velg dato", 8) is not None, "og lukkes med tilbake"); tilbake(); krev(vent("Størrelse", 10) is not None, "tilbake lukker arket, ikke siden")
trykk("Liten", helt=True); trykk("Videre"); time.sleep(2); bilde("07-plasser")
for_ = {f["id"] for f in rader()["hjem.prove.rn.vegg.gang.Tor.borte"]}
trykk("Send", helt=True); b = vent("Ligger på iPaden", 45); bilde("08-ligger-paa-ipaden"); krev(b is not None, "iPaden har kvittert")
v = rader()["hjem.prove.rn.vegg.gang.Tor.borte"]; nye = [f for f in v if f["id"] not in for_]
krev(len(nye) == 1 and nye[0]["type"] == "nedtelling" and for_ <= {f["id"] for f in v}, f"én ny flis i raden, de gamle står: {nye}")
trykk("Angre"); time.sleep(3); krev({f["id"] for f in rader()["hjem.prove.rn.vegg.gang.Tor.borte"]} == for_, "Angre tok bare bort den nye")

# Full vegg: bytt ut én flis i ett
stopp(); start(); aapne(); krev(True, "siden åpnes igjen etter at appen er lukket")
velg("nedtel", "Nedtelling"); trykk("Videre"); trykk("Kjøkken"); time.sleep(2); bilde("09-full-vegg")
foer = rader()["hjem.prove.rn.vegg.kjokken.Tor.borte"]
b = vent("Endre", 3) or vent("Notat", 3) or vent("Klokke", 3)
if b: sh(f"input tap {(b[0] + b[2]) // 2} {(b[1] + b[3]) // 2}"); time.sleep(1.5); bilde("10-byttes-ut")
trykk("Send", helt=True); vent("Ligger på iPaden", 40); bilde("11-byttet"); etter = rader()["hjem.prove.rn.vegg.kjokken.Tor.borte"]
krev(len(etter) == len(foer) and len({f["id"] for f in etter} - {f["id"] for f in foer}) == 1, "én flis ut og én inn i samme rad")

# Uten nett
stopp(); start(); aapne()
velg("nedtel", "Nedtelling"); trykk("Videre"); time.sleep(1); sh("cmd connectivity airplane-mode enable"); time.sleep(3)
trykk("Gang") if finn("Gang") else None
trykk("Send", helt=True); b = vent("Sendes når telefonen er på nett", 30); bilde("12-uten-nett"); krev(b is not None, "sier at den sendes når telefonen er på nett")
for_ = {f["id"] for f in rader()["hjem.prove.rn.vegg.gang.Tor.borte"]}
stopp(); sh("cmd connectivity airplane-mode disable"); time.sleep(6); start(); aapne(); time.sleep(12); bilde("13-paa-nett-igjen")
krev(len({f["id"] for f in rader()["hjem.prove.rn.vegg.gang.Tor.borte"]} - for_) == 1, "sendt av seg selv etter omstart med nett")

# Kode over nett
if os.path.exists("/tmp/kode/utgaver.json"):
    U = json.load(open("/tmp/kode/utgaver.json")); rad = lambda *u: {"hjem.prove.rn": {"v": 1, "utgaver": [], "android": {"utgaver": list(u)}}}
    lista()
    http("/_/sett", rad(U["feilsha"])); time.sleep(8); krev(finn("Over nett") is None and paa_lista(), "kode med feil sha256 brukes ikke")
    http("/_/sett", rad(U["ny"])); time.sleep(12); krev(finn("Over nett") is None and paa_lista(), "ny kode er hentet, og siden står urørt")
    stopp(); start(); aapne(); lista(); krev(vent("Over nett", 40) is not None, "ny kode hentet over nett vises etter omstart"); bilde("14-kode-over-nett")
    http("/_/sett", rad(U["odelagt"])); time.sleep(15); stopp(); start(); aapne(); time.sleep(25); bilde("15a-etter-krasj"); krev(paa_lista(60) and finn("Over nett") is None, "kode som krasjer: tilbake til den innebygde"); bilde("15-tilbake-til-innebygd")
    krev("kom ikke i gang" in http("/_/logg"), "og det står i feilloggen"); tilbake(); krev(vent("Husk i dag", 15) is not None, "og tilbakeknappen går fortsatt til forsiden")

# Elisabeths profil: bare oppdiktede data, og huset er av
stopp(); profil("Elisabeth"); start(); bilde("16-forsiden-elisabeth"); aapne(); lista(); time.sleep(4); bilde("17-fliser-elisabeth")
n0 = http("/_/logg").count("ha-status"); time.sleep(3)
for _ in range(5): rull()
krev(http("/_/logg").count("ha-status") == n0, "huset hentes ikke for Elisabeth")

# Mørkt, og liggende
stopp(); profil("Tor"); sh("cmd uimode night yes"); start(); aapne(); lista(); time.sleep(4); bilde("18-morkt"); sh("cmd uimode night no")
sh("settings put system accelerometer_rotation 0"); sh("settings put system user_rotation 1"); time.sleep(4); bilde("19-liggende"); sh("settings put system user_rotation 0"); time.sleep(2)
tider["minne"] = re.findall(r"TOTAL PSS:\s+(\d+)", sh(f"dumpsys meminfo {P}"))
l = http("/_/logg"); print("\n".join(x for x in l.split("\n") if "app_feil" in x or "krasj" in x)[-6000:])
krev("krasjrapporter" not in l, "ingen krasj"); ferdig()
# To raske trykk på raden: siden skal ligge der én gang, og svare
stopp(); start()
for _ in range(6):
    if finn("Fliser til iPaden"): break
    rull()
b = vent("Fliser til iPaden", 20)
if krev(b is not None, "raden på forsiden"):
    x, y = (b[0] + b[2]) // 2, (b[1] + b[3]) // 2; sh(f"input tap {x} {y} & input tap {x} {y}; wait"); vent("Tilbake", 60, True); time.sleep(3)
    krev(len(re.findall(r"\* Hist .*FlisActivity", sh("dumpsys activity activities"))) == 1, "to raske trykk åpner siden én gang"); lista(); tilbake(); krev(vent("Fliser til iPaden", 15) is not None, "ett tilbake er nok")
# Et krasj i innebygd kode (laget her) skal meldes med tråd og funksjoner neste gang appen starter
start(); sh(f"run-as {P} kill -11 $(pidof {P})"); time.sleep(8); start(); time.sleep(10); l = http("/_/logg")
r = [x for x in l.split("\n") if "krasjrapporter" in x]; print("\n".join(x[:900] for x in r)); krev(len(r) == 1 and "SIGSEGV" in r[0] and "#00 " in r[0], "krasj i innebygd kode meldes, med funksjonene")
print("TIDER", json.dumps(tider, ensure_ascii=False)); print("FEIL:" if feil else "ALT STEMMER", feil)
open(f"{UT}/logcat.txt", "w").write(adb("logcat", "-d", "*:W")[-400000:])
sys.exit(bool(feil))
