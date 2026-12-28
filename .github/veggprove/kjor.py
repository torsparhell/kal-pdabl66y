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
    d["UISupportedInterfaceOrientations"] = [RETNING[retning]]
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


def kjor(udid, del_, app, lenge="0", ny=True, tid=240):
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
            env={**os.environ, "SIMCTL_CHILD_VP_DEL": del_, "SIMCTL_CHILD_VP_LENGE": lenge})
    pid = int(r.stdout.split()[-1]) if r.returncode == 0 else 0
    if not pid:
        print("Startet ikke:", r.stdout, r.stderr)
    ok, frist = False, time.time() + tid + int(lenge)
    lever = True
    while pid and time.time() < frist:
        t = les(ut)
        ok = "FERDIG" in t
        if ok or "FEIL:" in t:
            break
        try:
            os.kill(pid, 0)
        except OSError:
            lever = False
            break
        time.sleep(0.5)
    print("\n".join(l for l in les(ut).splitlines() if l.startswith("VP")))
    if not ok:
        print("\n".join(l[:400] for l in les(feil).splitlines() if "atal error" in l) or les(feil)[-1000:])
        if pid and lever and "FEIL:" not in les(ut):
            # Henger: hvor står trådene?
            print("HENGER i", round(time.time() - frist + tid + int(lenge)), "s. Last på Macen:", os.getloadavg())
            subprocess.run(["sample", str(pid), "2", "-mayDie", "-file", f"{TMP}/vp-sample.txt"], capture_output=True)
            print("\n".join(l[:230] for l in les(f"{TMP}/vp-sample.txt").splitlines() if l.strip())[:60000])
        for _ in range(30 if not lever else 1):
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
# Grenen veggprove/hjem-bil: bare varmen i bilen, mot en falsk server (to minutter)
BARE_BIL = os.environ.get("GITHUB_REF_NAME", "").endswith("-bil")
sim("boot", PAD)
sim("bootstatus", PAD, "-b")
for d in ("bil-gammel", "bil-signert", "bil-uten"):
    svar[d] = kjor(PAD, d, APP)
# Grenen veggprove/hjem-heng: mange starter etter hverandre, og hvor trådene står når en henger
if os.environ.get("GITHUB_REF_NAME", "").endswith("-heng"):
    app, henger = lag("staaende"), 0
    # Med koden hentet over nett, som på Tors skjermer
    henger += not kjor(PAD, "nett-rn-swift", app, tid=60)
    for i in range(40):
        henger += not kjor(PAD, "nettstart-rn-swift", app, ny=False, tid=60)
    print(f"IPAD: {henger} av 41 starter hang eller stoppet")
    sys.exit(1 if henger else 0)
if BARE_BIL:
    print("IPAD: " + ", ".join(f"{k} {'OK' if v else 'STOPPET'}" for k, v in svar.items()))
    sys.exit(0 if all(svar.values()) else 1)
# Appen frøs i omtrent hver tredje start til 0.8.3: flere starter etter hverandre
svar["åtte starter"] = all([kjor(PAD, "start-rn-swift", APP, tid=60) for _ in range(8)])
for retning in RETNING:
    app = lag(retning)
    for d in ["utlogget", "vanlig", "vanlig igjen", "rn", "rn-swift"]:
        svar[f"{d} {retning}"] = kjor(PAD, d.split()[0], app, LENGE if retning == "liggende" and d in ("vanlig", "rn") else "0", ny=d != "vanlig igjen")
app = f"{TMP}/vp-liggende/{os.path.basename(APP)}"
for n in ("0", "1", "2", "24"):
    svar[f"matrise {n}"] = kjor(PAD, f"matrise-{n}", app)
sim("shutdown", PAD)
sim("boot", DUO)
sim("bootstatus", DUO, "-b")
for d in ("speil", "speil-rn", "speil-rn-swift"):
    svar[f"iPhone Duo {d}"] = kjor(DUO, d, APP)
print("IPAD: " + ", ".join(f"{k} {'OK' if v else 'STOPPET'}" for k, v in svar.items()))
sys.exit(0 if all(svar.values()) else 1)
