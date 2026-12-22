"""Lager epostkopi.zip: koden, bibliotekene fra krav.txt og Google-klienten. Samme pakke på Windows og Linux.
python bygg_pakke.py <ut.zip>. Google-klienten kommer fra BREV_GOOGLE_CLIENT_ID og BREV_GOOGLE_CLIENT_SECRET
(som i Brev for Windows). Uten dem bygges pakken uten Google-innlogging. Lik kode gir lik kontrollsum."""
import json
import os
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

her = Path(__file__).resolve().parent
filer = {f"epostkopi/{f.name}": f.read_bytes().replace(b"\r\n", b"\n") for f in (her / "epostkopi").iterdir() if f.suffix in (".py", ".json")}
filer.pop("epostkopi/klient.json", None)
if os.environ.get("BREV_GOOGLE_CLIENT_ID"):
    filer["epostkopi/klient.json"] = json.dumps({"id": os.environ["BREV_GOOGLE_CLIENT_ID"],
                                                  "hemmelighet": os.environ["BREV_GOOGLE_CLIENT_SECRET"]}).encode()
with tempfile.TemporaryDirectory() as t:
    subprocess.run([sys.executable, "-m", "pip", "download", "-q", "--no-deps", "--only-binary=:all:", "--require-hashes",
                    "-r", str(her / "krav.txt"), "-d", t], check=True)
    for hjul in Path(t).glob("*.whl"):
        with zipfile.ZipFile(hjul) as z:
            filer |= {n: z.read(n) for n in z.namelist() if not n.endswith("/")}
with zipfile.ZipFile(sys.argv[1], "w", zipfile.ZIP_DEFLATED) as z:
    for navn in sorted(filer):
        z.writestr(zipfile.ZipInfo(navn, (2026, 1, 1, 0, 0, 0)), filer[navn], zipfile.ZIP_DEFLATED)
print(sys.argv[1], len(filer), "filer")
