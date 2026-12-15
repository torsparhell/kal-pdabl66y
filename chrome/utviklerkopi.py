#!/usr/bin/env python3
"""Lager utviklerkopien av Tors verktøy (Tor 14.12.2026).

Bruk:  python3 chrome/utviklerkopi.py [ut-mappe]   (standard: /mnt/user-data/outputs)

Lager tors-verktoy-utvikling.zip med alt i chrome/ unntatt .md og .py. I manifestet får navnet
«(utvikling)» bak, og version_name viser versjon og commit, så Tor ser hvilken kopi han har.

Hvorfor: Chrome Web Store bruker en til to dager på hver gjennomgang. Utviklerkopien ligger
upakket på Windows-PC-en «visning» i C:\\Users\\Tor\\Claude-prosjekter\\tors-verktoy-utvikling, lastet inn
med «Last inn upakket» på kontoen Tor tester med. Etter HVER push til chrome/:
  1. python3 chrome/utviklerkopi.py
  2. device_commit_files: /mnt/user-data/outputs/tors-verktoy-utvikling.zip →
     C:\\Users\\Tor\\Claude-prosjekter\\tors-verktoy-utvikling.zip
  3. device_bash (IKKE unzip: den sletter filene først, og sletting er sperret i mappa – skriv over i stedet):
     cd $HOME/mnt/Claude-prosjekter && python3 -c "import zipfile,os
     z=zipfile.ZipFile('tors-verktoy-utvikling.zip')
     for i in z.infolist():
         if i.is_dir(): continue
         m=os.path.join('tors-verktoy-utvikling',i.filename); os.makedirs(os.path.dirname(m),exist_ok=True)
         open(m,'wb').write(z.read(i))"
     (infolist er i zip-rekkefølge, så utvikling.txt skrives sist.)
  4. Utviklerkopien ser selv at utvikling.txt er ny og laster seg inn på nytt innen et minutt – men bare når
     ingen fane spiller lyd (så YouTube ikke avbrytes). Si til Tor at ny versjon er lagt i mappa.
"""
import json, pathlib, subprocess, sys, zipfile

her = pathlib.Path(__file__).parent
ut = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "/mnt/user-data/outputs")
ut.mkdir(parents=True, exist_ok=True)
sha = subprocess.run(["git", "-C", str(her), "rev-parse", "--short", "HEAD"], capture_output=True, text=True).stdout.strip()
m = json.loads((her / "manifest.json").read_text())
m["name"] = m["name"] + " (utvikling)"
# «alarms» trengs bare i utviklerkopien (sjekker mappa hvert minutt). Den står ikke i butikkens manifest, fordi
# en tillatelse uten begrunnelse i Personvern-fanen stopper publiseringen (0.6.4–0.6.8 ble aldri publisert, 15.12.2026).
if "alarms" not in m["permissions"]:
    m["permissions"].append("alarms")
m["version_name"] = f"{m['version']} utvikling {sha}"
fil = ut / "tors-verktoy-utvikling.zip"
with zipfile.ZipFile(fil, "w", zipfile.ZIP_DEFLATED) as z:
    for p in sorted(her.rglob("*")):
        if p.is_dir() or p.suffix in (".md", ".py") or "__pycache__" in p.parts:
            continue
        rel = p.relative_to(her).as_posix()
        if rel == "manifest.json":
            z.writestr(rel, json.dumps(m, indent=2, ensure_ascii=False) + "\n")
        else:
            z.write(p, rel)
    # Skrives SIST i zip-fila, så unzip legger den sist: når den endres, er alle de andre filene på plass.
    # bakgrunn.js leser den hvert minutt og laster utvidelsen på nytt når den er ny (Tor 14.12.2026).
    z.writestr("utvikling.txt", m["version_name"] + "\n")
print(fil, m["version_name"])
