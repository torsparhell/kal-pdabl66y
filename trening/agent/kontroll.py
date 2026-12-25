#!/usr/bin/env python3
"""Hard sjekk etter kontrolløren (trening/agent/kontroll.md) i byggejobben «Trening → Claude» (Løft og 75 Hard, 14.12.2026).
Kopi av vaner-android/agent/kontroll.py med appmappe som argument.

Bruk: kontroll.py <kontrollmappe> <ut-mappe> <startpunkt> <head-før-kontroll> <runde 1|2> <appmappe>

Stoler ikke på kontrolløren alene: et krav som står som «bygget» godtas bare når
  - filene det viser til faktisk er endret i denne endringen, og
  - testfunksjonen det viser til finnes i Funksjonstester.kt OG er lagt til/endret i denne endringen.
Ellers blir kravet «mangler».

Skriver til $GITHUB_OUTPUT: mangler=0|1, stopp=0|1.
Runde 2 (siste): mangler noe fortsatt, skrives <ut>/mangler-antall og <ut>/mangler-ids (bare tall og id-er – ingen av
Elisabeths ord, ut-mappa lastes opp som artefakt). Publiseringen lar meldingene i mangler-ids stå som «ny» (22.12.2026:
5 av 13 oppdateringer gikk ut mens kontrollen sa at noe manglet, og ønsket ble likevel merket som ferdig). Sier kontrolløren
«bygget», men testen ikke er ny, er det en testmangel, ikke et ønske som mangler: det teller bare i runde 1.
Lover patchnotes noe som ikke er laget også i runde 2, byttes teksten ut med en nøytral setning. Mangler kontroll.json, eller er repoet endret under kontrollen, skrives <ut>/kontroll-stopp.
"""
import json, os, re, subprocess, sys

kmappe, ut, start, head_for, runde, appmappe = sys.argv[1:7]
PAKKE = re.fullmatch(r"([a-z0-9]+)-android", appmappe)[1]  # pakka heter alltid no.sparhell.<nøkkel>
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

endret = set(git("diff", "--name-only", "-z", f"{start}..HEAD").split("\0"))
testdiff = git("diff", "-U0", f"{start}..HEAD", "--", TEST)
testfil = open(TEST).read() if os.path.exists(TEST) else ""
nye_testlinjer = "\n".join(l for l in testdiff.splitlines() if l.startswith("+"))

mangler = 0
bare_test = 0
mangler_ids = []
# Ikonet til en app hun har bestilt (23.12.2026): appen skal ha nettopp den tegningen hun valgte. Workflowen legger svaret fra databasen i ikon.json.
valgt, ikon_feil, ikon_ok = os.path.join(kmappe, "ikon.json"), "", False
if os.path.exists(valgt):
    r = subprocess.run([sys.executable, "trening/ny-app/ikon.py", PAKKE, "--sjekk", valgt], capture_output=True, text=True)
    ikon_ok = r.returncode == 0 and "Appen har ikonet" in r.stdout
    if r.returncode:
        ikon_feil = "; ".join(r.stdout.split("\n")[:3]).strip("; ") or "kunne ikke sjekkes"
IKONFILER = re.compile(re.escape(appmappe) + r"/app/src/main/res/(drawable/(ikon_forgrunn|ikon_monokrom|ic_varsel)|values/ikon|mipmap-anydpi-v26/ikon)\.xml")
for kr in krav:
    if kr.get("status") == "ikke_app":
        continue
    if kr.get("status") == "bygget":
        filer = kr.get("filer") or []
        test = (kr.get("test") or "").strip().strip("`")
        feil = []
        # Bare ikonet: sjekken over er beviset, og filene lages av jobben selv. Da trengs ingen funksjonstest.
        if ikon_ok and filer and all(IKONFILER.fullmatch(f) and f in endret for f in filer):
            continue
        if not filer or not all(f in endret for f in filer):
            feil.append("filene er ikke endret i denne endringen")
        if not test or test not in testfil:
            feil.append("testen finnes ikke")
        elif test not in testdiff:
            feil.append("testen er ikke ny eller endret nå")
        if feil and runde == "2" and feil == ["testen er ikke ny eller endret nå"]:
            bare_test += 1  # koden er endret og kontrolløren har sett den; bare testen er gammel
            continue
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
        mid = str(kr.get("melding_id") or "").strip().lower()
        mangler_ids.append(mid if re.fullmatch(r"[0-9a-f-]{36}", mid) else "alle")

# Et ønske kontrolløren ikke har vurdert, er ikke kontrollert: det skal ikke merkes som ferdig (22.12.2026, ko-elisabeth-07).
# Gjelder bare når noe er bygget nå – et svar uten endring er byggerens egen vurdering.
if git("rev-parse", os.environ.get("START_SHA") or start).strip() != git("rev-parse", "HEAD").strip():
    try:
        svar_ider = {str(i).lower() for i in json.load(open(os.path.join(ut, "svar.json"))).get("ids") or []}
    except Exception:  # noqa: BLE001 – uten svar.json lager «Lag patch» den av det kontrollen har godtatt
        svar_ider = set()
    for mid in sorted(svar_ider - {str(kr.get("melding_id") or "").strip().lower() for kr in krav}):
        mangler += 1
        mangler_ids.append(mid if re.fullmatch(r"[0-9a-f-]{36}", mid) else "alle")
        krav.append({"nr": len(krav) + 1, "melding_id": mid, "status": "mangler", "mangler": "kontrollen har ikke vurdert denne meldingen: les den, og bygg det som eventuelt mangler"})

if ikon_feil:
    mangler += 1
    mangler_ids.append("alle")
    krav.append({"nr": len(krav) + 1, "status": "mangler", "mangler": "appen har ikke ikonet hun valgte. Kjør trening/agent/trening.sh ikon og trening/ny-app/ikon.py slik "
                 f"trening/ny-app/regler.md sier [kontroll.py: ikonet: {ikon_feil}]"})

# Første utgave av en app hun har bestilt (23.12.2026): skjermen «Appen din lages nå» skal være byttet ut med innholdet, ellers får hun beskjed om at
# appen er klar og ser den samme skjermen. Et rent ikonbytte før innholdet er laget, stoppes også: bestillingen står da fortsatt i kø.
TOM = re.compile(r"\bStartskjerm\s*\(|\btomApp\s*=\s*true")
if re.fullmatch(r"e\d+", PAKKE):
    igjen = [os.path.relpath(os.path.join(m, f)) for m, _, ff in os.walk(f"{appmappe}/app/src/main/java") for f in ff if f.endswith(".kt") and TOM.search(open(os.path.join(m, f), encoding="utf-8").read())]
    if igjen:
        mangler += 1
        mangler_ids.append("alle")
        krav.append({"nr": len(krav) + 1, "status": "mangler", "mangler": "den tomme appen er ikke byttet ut: ta bort Startskjerm() og AppInfo.tomApp = true, og vis innholdet hun ba om "
                     f"(trening/ny-app/regler.md) [kontroll.py: tom app igjen i {', '.join(igjen)}]"})

# Ord eller tall fra henne skal aldri inn i det offentlige repoet (22.12.2026). Runde 1: byggeren skriver om. Runde 2: stopp.
PRIVAT = ".github/scripts/privat-sjekk.py"
if os.path.exists(PRIVAT) and subprocess.run([sys.executable, PRIVAT, os.environ.get("START_SHA") or start], capture_output=True).returncode == 1:
    if runde == "2":
        stopp("endringen gjengir ord eller tall fra henne (privat-sjekk.py)")
    mangler += 1
    krav.append({"nr": 0, "status": "mangler", "mangler": "endringen gjengir hennes ord eller tall fra kontoen. Kjør python3 .github/scripts/privat-sjekk.py "
                 "<startpunktet>, skriv om det den peker på, også i commit-meldingen (git reset --soft <startpunktet> og commit på nytt)"})

patchnotes_feil = not k.get("patchnotes_ok", False)
if patchnotes_feil and runde == "2":
    # Siste runde: aldri slipp en patchnote som lover noe som ikke er laget. Nøytral tekst i stedet for å stoppe det som er ferdig.
    pn = f"{appmappe}/app/src/main/assets/patchnotes.json"
    try:
        noter = json.load(open(pn))
        if pn in endret and noter:
            noter[0]["punkter"] = ["Forbedringer og rettinger i appen."]
            open(pn, "w").write(json.dumps(noter, ensure_ascii=False, indent=2) + "\n")
            subprocess.run(["git", "-c", "user.name=Claude", "-c", "user.email=noreply@anthropic.com", "commit", "-q",
                            "-m", "Patchnotes: nøytral tekst (kontrollen fant et løfte om noe som ikke er laget)", "--", pn], check=True)
            print("Patchnotes byttet til nøytral tekst.")
    except Exception as e:  # noqa: BLE001
        stopp(f"patchnotes lover noe som ikke er laget, og kunne ikke rettes ({e.__class__.__name__})")
elif patchnotes_feil:
    mangler += 1
    k.setdefault("krav", []).append({"nr": 0, "status": "mangler",
                                     "mangler": "patchnotes lover noe som ikke er bygget: " + k.get("patchnotes_feil", "")})

json.dump(k, open(sti, "w"), ensure_ascii=False, indent=1)
print(f"Runde {runde}: {len(krav)} krav, {mangler} mangler." + (f" ({bare_test} bygget, men uten ny test)" if bare_test else ""))
# Hvorfor (Tor 21.12.2026): «1 krav mangler etter to runder» kom fire ganger på en uke uten at loggen sa hvorfor.
# Skriver bare nummer, status, filene og den tekniske grunnen fra kontroll.py – aldri Elisabeths ord eller kravteksten.
for i, kr in enumerate(krav, 1):
    teknisk = re.findall(r"\[kontroll\.py: ([^\]]*)\]", kr.get("mangler") or "")
    print(f"  krav {i}: {kr.get('status')} · filer={len(kr.get('filer') or [])} · test={'ja' if (kr.get('test') or '').strip() else 'nei'}"
          + (f" · {teknisk[-1]}" if teknisk else (" · kontrolløren sier mangler" if kr.get("status") == "mangler" else "")))
if mangler and runde == "2":
    open(os.path.join(ut, "mangler-antall"), "w").write(str(mangler))
    open(os.path.join(ut, "mangler-ids"), "w").write("\n".join(sorted(set(mangler_ids))) + "\n")
open(os.path.join(kmappe, f"ferdig-{runde}"), "w").close()  # kontrollen kom i mål (sjekkes i «Lag patch»)
utdata(mangler=1 if mangler else 0, stopp=0)
