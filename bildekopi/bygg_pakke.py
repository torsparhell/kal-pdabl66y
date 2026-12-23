"""Lager bildekopi.zip. Bare vår egen kode, ingen biblioteker. python bygg_pakke.py <ut.zip>. Lik kode gir lik kontrollsum,
også på en annen maskin (ukomprimert, faste datoer)."""
import hashlib
import sys
import zipfile
from pathlib import Path

her = Path(__file__).resolve().parent / "bildekopi"
with zipfile.ZipFile(sys.argv[1], "w", zipfile.ZIP_STORED) as z:
    for f in sorted(f for f in her.iterdir() if f.suffix in (".py", ".json")):
        i = zipfile.ZipInfo(f"bildekopi/{f.name}", (2026, 1, 1, 0, 0, 0))
        i.create_system = 0
        z.writestr(i, f.read_bytes().replace(b"\r\n", b"\n"))
print(hashlib.sha256(Path(sys.argv[1]).read_bytes()).hexdigest())
