#!/usr/bin/env python3
"""Hard sjekk etter kontrolløren (trening/agent/kontroll.md) i byggejobben «Trening → Claude» (Løft og 75 Hard, 14.12.2026).
Kopi av vaner-android/agent/kontroll.py med appmappe som argument.

Bruk: kontroll.py <kontrollmappe> <ut-mappe> <startpunkt> <head-før-kontroll> <runde 1|2> <appmappe>

Stoler ikke på kontrolløren alene: et krav som står som «bygget» godtas bare når
  - filene det viser til faktisk er endret i denne endringen, og
  - testfunksjonen det viser til finnes i Funksjonstester.kt OG er lagt til/endret i denne endringen.
Ellers blir kravet «mangler».

Skriver til $GITHUB_OUTPUT: mangler=0|1, stopp=0|1.
Runde 2 (siste): mangler noe fortsatt, skrives <ut>/mangler-antall (bare et tall – ingen av Elisabeths ord,
ut-mappa lastes opp som artefakt). Mangler kontroll.json, eller er repoet endret under kontrollen, skrives <ut>/kontroll-stopp.
"""
import json, os, re, subprocess, sys

kmappe, ut, start, head_for, runde, appmappe = sys.argv[1:7]
PAKKE = {"loft-android": "loft", "hard75-android": "hard75", "symptomer-android": "symptomer"}[appmappe]
TEST = f"{appmappe}/app/src/test/java/no/sparhell/{PAKKE}/Funksjonstester.kt"


def git(*a):
    return subprocess.run(["git", *a], capture_output=True, text=True).stdout


def utdata(**kv):
    f = os.environ.get("GITHUB_OUTPUT")
    linjer = "".join(f"{k}={v}\n" for k, v in kv.items())
    if f:
        open(f, "a").write(linjer)
    print(linjer, end="")


def stopp(grunn):
    print(f"::error::Kontrollen stoppet: {grunn}")
    open(os.path.join(ut, "kontroll-stopp"), "w").write(grunn + "\n")
    utdata(mangler=0, stopp=1)
    sys.exit(0)


# Kontrolløren skal ikke ha endret noe.
if git("rev-parse", "HEAD").strip() != head_for or git("status", "--porcelain", "--", appmappe).strip():
    stopp("kontrolløren endret repoet")

sti = os.path.join(kmappe, "kontroll.json")
try:
    k = json.load(open(sti))
    krav = k["krav"]
    assert isinstance(krav, list)
except Exception as e:  # noqa: BLE001
    stopp(f"kontroll.json mangler eller er ugyldig ({e.__class__.__name__})")

endret = set(git("diff", "--name-only", f"{start}..HEAD").split())
testdiff = git("diff", "-U0", f"{start}..HEAD", "--", TEST)
testfil = open(TEST).read() if os.path.exists(TEST) else ""
nye_testlinjer = "\n".join(l for l in testdiff.splitlines() if l.startswith("+"))

mangler = 0
for kr in krav:
    if kr.get("status") == "ikke_app":
        continue
    if kr.get("status") == "bygget":
        filer = kr.get("filer") or []
        test = (kr.get("test") or "").strip().strip("`")
        feil = []
        if not filer or not all(f in endret for f in filer):
            feil.append("filene er ikke endret i denne endringen")
        if not test or test not in testfil:
            feil.append("testen finnes ikke")
        elif test not in testdiff:
            feil.append("testen er ikke ny eller endret nå")
        if feil:
            kr["status"] = "mangler"
            kr["mangler"] = (kr.get("mangler") or "") + " [kontroll.py: " + "; ".join(feil) + "]"
    # «fantes» (15.12.2026): det hun ba om lå allerede i appen før denne endringen (typisk ved «prøv igjen», eller når
    # hun ber om noe som er laget før). Godtas bare når filene fantes ved startpunktet og testen finnes i Funksjonstester.kt.
    # Før ble dette «mangler», og hun fikk beskjed om at noe ikke var laget selv om det var der (75 Hard, vann fra Vaner).
    if kr.get("status") == "fantes":
        filer = kr.get("filer") or []
        test = (kr.get("test") or "").strip().strip("`")
        fantes = bool(filer) and all(subprocess.run(["git", "cat-file", "-e", f"{start}:{f}"], capture_output=True).returncode == 0 for f in filer)
        if fantes and test and test in testfil:
            continue
        kr["status"] = "mangler"
        kr["mangler"] = (kr.get("mangler") or "") + " [kontroll.py: «fantes» uten at filene fantes fra før eller uten test]"
    if kr.get("status") != "bygget":
        mangler += 1

if not k.get("patchnotes_ok", False):
    mangler += 1
    k.setdefault("krav", []).append({"nr": 0, "status": "mangler",
                                     "mangler": "patchnotes lover noe som ikke er bygget: " + k.get("patchnotes_feil", "")})

json.dump(k, open(sti, "w"), ensure_ascii=False, indent=1)
print(f"Runde {runde}: {len(krav)} krav, {mangler} mangler.")
# Hvorfor (Tor 21.12.2026): «1 krav mangler etter to runder» kom fire ganger på en uke uten at loggen sa hvorfor.
# Skriver bare nummer, status, filene og den tekniske grunnen fra kontroll.py – aldri Elisabeths ord eller kravteksten.
for i, kr in enumerate(krav, 1):
    teknisk = re.findall(r"\[kontroll\.py: ([^\]]*)\]", kr.get("mangler") or "")
    print(f"  krav {i}: {kr.get('status')} · filer={len(kr.get('filer') or [])} · test={'ja' if (kr.get('test') or '').strip() else 'nei'}"
          + (f" · {teknisk[-1]}" if teknisk else (" · kontrolløren sier mangler" if kr.get("status") == "mangler" else "")))
if mangler and runde == "2":
    open(os.path.join(ut, "mangler-antall"), "w").write(str(mangler))
utdata(mangler=1 if mangler else 0, stopp=0)
