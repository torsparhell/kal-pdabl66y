"""Stopper når et ikon koden bruker, ikke har et navn i ikoner.ts, eller når navnet ikke finnes hos Google. Kjøres i hjem-rn."""
import glob, json, re, sys
sf = set(re.findall(r"'([a-z0-9.]+)'", "".join(open(p, encoding="utf-8").read() for p in glob.glob("node_modules/sf-symbols-typescript/dist/*.d.ts")).replace('"', "'")))
google = json.load(open("node_modules/expo-symbols/src/android/symbols.json"))
kart = dict((a or b, m) for a, b, m in re.findall(r"(?:'([a-z0-9.]+)'|\b([a-z0-9]+)): '([a-z0-9_]+)'", open("ikoner.ts", encoding="utf-8").read().split("NAVN: Record<string, string> = {")[1].split("\n};")[0]))
feil = [f"finnes ikke hos Google: {k} → {m}" for k, m in kart.items() if m not in google]
def har(s): return s in kart or re.sub(r"\.fill$", "", s) in kart
# Ord som også er vanlige ord i koden
VANLIGE = {"function", "left", "right", "sum", "ring", "alt", "app", "number", "square"}
for p in glob.glob("**/*.ts*", recursive=True):
    if "node_modules" in p or "/prove" in p or p.startswith("ikon"): continue
    for s in set(re.findall(r"""['"`]([a-z0-9][a-z0-9.]+)['"`]""", open(p, encoding="utf-8").read())):
        if s in sf and s not in VANLIGE and not har(s): feil.append(f"{p}: {s} mangler i ikoner.ts")
print("\n".join(sorted(set(feil))) or f"Alle ikonene finnes ({len(kart)} navn)")
sys.exit(bool(feil))
