"""Lager epostkopi.zip: koden og bibliotekene fra krav.txt og krav-krypto.txt. Samme pakke på Windows og Linux, uten hemmeligheter.
python bygg_pakke.py <ut.zip>. Lik kode gir lik kontrollsum."""
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

her = Path(__file__).resolve().parent
filer = {f"epostkopi/{f.name}": f.read_bytes().replace(b"\r\n", b"\n") for f in (her / "epostkopi").iterdir() if f.suffix in (".py", ".json")}
with tempfile.TemporaryDirectory() as t:
    subprocess.run([sys.executable, "-m", "pip", "download", "-q", "--no-deps", "--only-binary=:all:", "--require-hashes",
                    "-r", str(her / "krav.txt"), "-d", t], check=True)
    for hjul in Path(t).glob("*.whl"):
        with zipfile.ZipFile(hjul) as z:
            filer |= {n: z.read(n) for n in z.namelist() if not n.endswith("/")}
# Bare til Python på Windows (maskinkode), i en egen mappe tekst.py ser i på Windows
with tempfile.TemporaryDirectory() as t:
    subprocess.run([sys.executable, "-m", "pip", "download", "-q", "--no-deps", "--only-binary=:all:", "--require-hashes", "--platform", "win_amd64",
                    "--python-version", "3.14", "--implementation", "cp", "--abi", "abi3", "-r", str(her / "krav-krypto.txt"), "-d", t], check=True)
    for hjul in Path(t).glob("*.whl"):
        with zipfile.ZipFile(hjul) as z:
            filer |= {"kun-windows/" + n: z.read(n) for n in z.namelist() if not n.endswith(("/", ".pyi")) and "/SelfTest/" not in n}
with zipfile.ZipFile(sys.argv[1], "w", zipfile.ZIP_DEFLATED) as z:
    for navn in sorted(filer):
        z.writestr(zipfile.ZipInfo(navn, (2026, 1, 1, 0, 0, 0)), filer[navn], zipfile.ZIP_DEFLATED)
print(sys.argv[1], len(filer), "filer")
