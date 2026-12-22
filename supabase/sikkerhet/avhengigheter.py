#!/usr/bin/env python3
"""Fast sikkerhetsprøve: slår opp alle npm-pakkene i Edge-funksjonene mot npm sin liste over kjente feil (22.12.2026).
Lager en midlertidig package-lock.json per pakke. Installerer og kjører ingenting. exit 1 ved middels eller verre.
  python3 supabase/sikkerhet/avhengigheter.py
"""
import collections, json, pathlib, re, subprocess, sys, tempfile
ROT = pathlib.Path(__file__).resolve().parents[2]
bruk = collections.defaultdict(set)
for m in ("supabase/functions", "regnskap-ios/supabase", "budsjett-ios/supabase", "trening/supabase", "vaner-android/supabase"):
    for f in (ROT / m).rglob("*.ts"):
        for navn, v in re.findall(r'["\']npm:((?:@[\w.-]+/)?[\w.-]+)@([\w.^~-]+)', f.read_text()):
            bruk[(navn, v)].add(str(f.relative_to(ROT)))
galt = 0
for (navn, v), filer in sorted(bruk.items()):
    with tempfile.TemporaryDirectory() as d:
        (pathlib.Path(d) / "package.json").write_text(json.dumps({"name": "prove", "version": "1.0.0", "dependencies": {navn: v}}))
        i = subprocess.run(["npm", "i", "--package-lock-only", "--ignore-scripts"], cwd=d, capture_output=True, text=True)
        r = subprocess.run(["npm", "audit", "--json"], cwd=d, capture_output=True, text=True)
        try:
            funn = json.loads(r.stdout)["vulnerabilities"] if i.returncode == 0 else None
        except Exception:  # noqa: BLE001
            funn = None
    if funn is None:
        print(f"UKJENT  {navn}@{v}: fikk ikke svar"); galt = 1; continue
    verst = [f"{n} ({x['severity']}): " + "; ".join(sorted({y["title"] for y in x["via"] if isinstance(y, dict)})) for n, x in funn.items() if x["severity"] in ("moderate", "high", "critical")]
    print(("FEIL    " if verst else "OK      ") + f"{navn}@{v} ({len(filer)} filer)" + "".join("\n          " + x for x in verst))
    galt |= bool(verst)
sys.exit(int(galt))
