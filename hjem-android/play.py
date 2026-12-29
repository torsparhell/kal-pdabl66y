"""Setter navnet på Hjemme i Google Play og spør Google om utgaven ligger i intern testing: play.py <pakke> <navn> <laveste versjonskode>
Bruker de samme delene som Elisabeths apper (trening/ny-app), men med pakkenavnet gitt her. Kjøres av hjem-android.yml."""
import json, os, pathlib, sys
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1] / "trening/ny-app"))
import play_navn, play_spor

pakke, navn, minst = sys.argv[1], sys.argv[2], int(sys.argv[3])
play_navn.pakke = play_spor.pakke = lambda app: pakke
token, feil = play_navn.tilgang(json.loads(os.environ["PLAY_SERVICE_ACCOUNT_JSON"])), []
try:
    play_navn.sett("hjem", navn, token); print(f"Navnet i Google Play er «{navn}».")
except RuntimeError as e:
    feil.append(f"Navnet i Google Play ble ikke byttet: {e}")
try:
    v = play_spor.ute(play_spor.utgaver("hjem", token), minst)
    if v: print(f"Bekreftet av Google: versjonskode {v} er ute i intern testing for {pakke}.")
    else: feil.append("Utgaven ligger ikke i intern testing.")
except RuntimeError as e:
    feil.append(f"Google Play svarte ikke som ventet: {e}")
for f in feil: print("::error::" + f)
sys.exit(bool(feil))
