#!/usr/bin/env python3
"""Kjører Release-utgaven av Hjemme i simulatoren, del for del, og skriver ut krasjrapporten med navn (hjem-vegg-prove.yml).
Rødt når appen stopper eller en del ikke blir ferdig."""
import glob, json, os, plistlib, shutil, subprocess, sys, time

PAD, DUO, APP, BUNDLE = os.environ["UDID"], os.environ["UDID_DUO"], os.environ["APPSTI"], "no.sparhell.hjem"
TMP = os.environ["RUNNER_TEMP"]
LENGE = os.environ.get("VP_LENGE") or "0"   # sekunder veggen står åpen i de liggende prøvene
RETNING = {"liggende": "UIInterfaceOrientationLandscapeRight", "staaende": "UIInterfaceOrientationPortrait"}


def lag(retning):
    """Samme app, låst til én retning: simulatoren kan ikke snus fra kommandolinja"""
    ut = f"{TMP}/vp-{retning}/{os.path.basename(APP)}"
    shutil.rmtree(os.path.dirname(ut), ignore_errors=True)
    shutil.copytree(APP, ut, symlinks=True)
    with open(ut + "/Info.plist", "rb") as f:
        d = plistlib.load(f)
    for k in [k for k in d if k.startswith("UISupportedInterfaceOrientations")]:
        del d[k]
    d["UISupportedInterfaceOrientations"] = list(RETNING.values()) if retning == "begge" else [RETNING[retning]]
    d["UIRequiresFullScreen"] = True
    with open(ut + "/Info.plist", "wb") as f:
        plistlib.dump(d, f)
    subprocess.run(["codesign", "-f", "-s", "-", "--preserve-metadata=entitlements,identifier", ut], check=True, capture_output=True)
    return ut


def sim(*a, **k):
    return subprocess.run(["xcrun", "simctl", *a], capture_output=True, text=True, **k)


def rapporter():
    return set(glob.glob(os.path.expanduser("~/Library/Logs/DiagnosticReports/**/Hjem*.ips"), recursive=True))


def les(sti):
    try:
        return open(sti, encoding="utf-8", errors="replace").read()
    except OSError:
        return ""


def vis(fil, udid):
    kropp = les(fil).split("\n", 1)[-1]
    if udid not in kropp:   # en annen jobbs simulator på samme maskin
        return False
    d = json.loads(kropp)
    print("KRASJ:", d.get("exception", {}).get("type"), d.get("termination", {}).get("indicator"))
    t = next((t for t in d["threads"] if t.get("triggered")), d["threads"][0])
    for i, r in enumerate(t["frames"][:80]):
        b = d["usedImages"][r["imageIndex"]].get("name", "?")
        print(f"{i:3} {b:22} {(r.get('symbol') or hex(r['imageOffset']))[:230]} {r.get('sourceFile', '')}:{r.get('sourceLine', '')}")
    return True


VALG = {}
UTMAPPE = f"{TMP}/vp-bilder"


def bilder(udid, del_, tatt):
    """«BILDE navn» fra appen: et ekte skjermbilde, med tastaturet"""
    for l in les(f"{TMP}/vp-ut.txt").splitlines():
        if ": BILDE " in l and l not in tatt:
            tatt.add(l)
            time.sleep(0.6)
            os.makedirs(f"{UTMAPPE}/{del_}", exist_ok=True)
            fil = f"{UTMAPPE}/{del_}/{l.split(': BILDE ')[1].strip()}.png"
            for valg in ([VALG[udid]] if udid in VALG else ([], ["--display=internal"], ["--display=external"], ["--display=1"], ["--display=2"], ["--display=0"])):
                r = sim("io", udid, "screenshot", *valg, "--type=png", fil)
                if not r.returncode and os.path.getsize(fil) > 60000:
                    VALG[udid] = valg
                    break
            if r.returncode:
                print("Skjermbilde feilet:", r.stderr[-300:])


def kjor(udid, del_, app, lenge="0", ny=True, kode=""):
    tatt = set()
    print(f"::group::{del_}")
    if ny:
        sim("uninstall", udid, BUNDLE)
        r = sim("install", udid, app)
        if r.returncode:
            print(r.stderr[-500:])
        for t in ("location", "photos", "microphone", "camera"):
            sim("privacy", udid, "grant", t, BUNDLE)
    foer = rapporter()
    ut, feil = f"{TMP}/vp-ut.txt", f"{TMP}/vp-feil.txt"
    for f in (ut, feil):
        open(f, "w").close()
    r = sim("launch", f"--stdout={ut}", f"--stderr={feil}", udid, BUNDLE, "-AppleLanguages", "(nb)", "-AppleLocale", "nb_NO",
            env={**os.environ, "SIMCTL_CHILD_VP_DEL": del_, "SIMCTL_CHILD_VP_LENGE": lenge, "SIMCTL_CHILD_VP_KODE": kode, "SIMCTL_CHILD_VP_MOTOR": os.environ.get("VP_MOTOR", "")})
    pid = int(r.stdout.split()[-1]) if r.returncode == 0 else 0
    if not pid:
        print("Startet ikke:", r.stdout, r.stderr)
    ok, frist = False, time.time() + 240 + int(lenge)
    while pid and time.time() < frist:
        bilder(udid, f"{del_}-{kode}", tatt)
        t = les(ut)
        ok = "FERDIG" in t
        if ok or "FEIL:" in t:
            break
        try:
            os.kill(pid, 0)
        except OSError:
            break
        time.sleep(0.5)
    print("\n".join(l for l in les(ut).splitlines() if l.startswith("VP")))
    if not ok:
        print("\n".join(l[:400] for l in les(feil).splitlines() if "atal error" in l) or les(feil)[-1000:])
        for _ in range(30):
            if any(vis(f, udid) for f in rapporter() - foer):
                break
            time.sleep(1)
        else:
            print("Ingen krasjrapport fra simulatoren")
        print(f"::error::Hjemme i Release ({del_}): appen stoppet eller ble ikke ferdig")
    sim("terminate", udid, BUNDLE)
    print("::endgroup::", flush=True)
    return ok


svar = {}
KODER = os.environ.get("VP_KODER", "foer").split()
sim("boot", PAD); sim("bootstatus", PAD, "-b"); sim("ui", PAD, "appearance", "light")
app = lag("begge")
svar["iPad"] = kjor(PAD, "rn-bilder-3", app, "150", kode="bro5")
sim("shutdown", PAD)
sim("boot", DUO); sim("bootstatus", DUO, "-b"); sim("ui", DUO, "appearance", "light")
svar["Duo lås"] = kjor(DUO, "speil-rn-laas-3", APP, "60", kode="bro5")
svar["Duo omstart"] = kjor(DUO, "speil-rn-igjen-3", APP, "60", ny=False, kode="bro5")
svar["Duo"] = kjor(DUO, "speil-rn-bilder-3", APP, "150", kode="bro5")
print("IPAD: " + ", ".join(f"{k} {'OK' if v else 'STOPPET'}" for k, v in svar.items()))
sys.exit(0 if all(svar.values()) else 1)
