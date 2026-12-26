#!/usr/bin/env python3
"""Virtuelle biter av kodebasen for kodegjennomgang på API-kreditten (Tor 21.12.2026).

Ingenting flyttes: en bit er bare en liste over filer én Sonnet-jobb leser. Bitene regnes ut på nytt fra
repoet hver gang, så de følger med når koden vokser.

  python3 .github/scripts/gjennomgang-biter.py            # oversikt: bit, filer, anslag tokens
  python3 .github/scripts/gjennomgang-biter.py <bit>      # filene i biten, én per linje

Regler:
- Én familie per app: alle utgavene (iPhone, Mac, nett, Android) i samme bit, så «funksjoner»-brillene kan se om
  noe mangler i en utgave.
- En familie over TAK tokens deles på undermapper, og en undermappe over TAK deles på filer (i sortert rekkefølge,
  så samme fil havner i samme bit fra gang til gang så lenge koden ikke vokser mye).
- Små ting uten egen app samles i «diverse».
"""
import os, subprocess, sys
sys.path.insert(0, __import__("os").path.dirname(__import__("os").path.abspath(__file__)))
import tegnsett  # noqa: E402,F401 – UTF-8 også på Windows-PC-en (26.12.2026)

TAK = 150_000          # tokens per bit – nok til at Sonnet har plass til regler, kode og funn i samme samtale
TEGN_PER_TOKEN = 3.5

FAMILIER = {
    "almanakk": ["almanakk-ios", "almanakk-mac", "almanakk"],
    "gjoreliste": ["gjoreliste-ios", "gjoreliste-mac", "gjoreliste"],
    "brev": ["brev-ios", "brev-mac", "brev", "brev-lytter"],
    "brev-windows": ["brev-windows"],
    "regnskap": ["regnskap-ios", "regnskap-mac"],
    "mote": ["mote-ios", "mote-mac", "mote-web"],
    "jobb": ["jobb-ios", "jobb-android"],
    "budsjett": ["budsjett-ios", "budsjett-mac"],
    "hjem": ["hjem-ios", "hjem-mac", "hjem-android", "hjem"],
    "loft": ["loft-ios", "loft-android", "trening"],
    "elisabeth": ["hard75-android", "symptomer-android", "symptomer", "mat-android", "mat", "elisabeth-felles", *(f"e{n}-android" for n in range(1, 100))],
    "vaner": ["vaner-android"],
    "ro": ["ro-ios", "ro-mac"],
    "handle": ["handle-ios", "handle-mac", "handle-android"],
    "spill": ["spill-ios", "spill-mac"],
    "mat": ["mat-ios"],
    "ny": [f"ny{n}-{p}" for n in range(1, 100) for p in ("ios", "mac")],   # Tors tomme reserver (reserve.py)
    "chrome": ["chrome", "chrome-side"],
    "felles": ["felles"],
    "supabase": ["supabase"],
    "oppsett": [".github"],
    "diverse": ["visning", "beeper-lytter", "snarveier", "voidlink-ios"],
}

# Filer som avgjør tilgang (verify_jwt i edge-kart.json, rettigheter i .entitlements) leses selv om de ellers hoppes over
# (gjennomgang 21.12.2026)
ALLTID_KODE = ("supabase/edge-kart.json",)
ALLTID_ENDELSE = (".entitlements",)
IKKE_KODE = (".png", ".jpg", ".jpeg", ".gif", ".pdf", ".ico", ".json", ".lock", ".svg", ".ttf", ".otf", ".woff", ".woff2",
             ".mp3", ".wav", ".zip", ".pbxproj", ".xcuserstate", ".plist", ".storyboard", ".xib", ".resolved", ".md", ".txt",
             ".csv", ".jar", ".webp", ".keystore", ".p8", ".mobileprovision", ".xcstrings", ".strings", ".entitlements")
IKKE_MAPPE = ("node_modules/", "vendor/", "Pods/", "build/", "dist/", ".gradle/", "xcassets/")


def tok(f):
    try:
        return int(os.path.getsize(f) / TEGN_PER_TOKEN)
    except OSError:
        return 0


def kodefiler():
    ut = subprocess.run(["git", "ls-files"], capture_output=True, text=True, check=True).stdout.split("\n")
    return sorted(f for f in ut if f and (f in ALLTID_KODE or f.lower().endswith(ALLTID_ENDELSE) or (not f.lower().endswith(IKKE_KODE) and not any(m in f for m in IKKE_MAPPE)))
                  and "gradlew" not in f and f.rsplit("/", 1)[-1] not in (".gitignore", "LICENSE", "gradle.properties"))


def del_opp(navn, filer, dybde):
    """Del en liste filer i biter under TAK: først på mappe på nivå «dybde», så på filer."""
    if sum(tok(f) for f in filer) <= TAK:
        return [(navn, filer)]
    grupper = {}
    for f in filer:
        deler = f.split("/")
        nokkel = "/".join(deler[:dybde + 1]) if len(deler) > dybde + 1 else "(filer)"
        grupper.setdefault(nokkel, []).append(f)
    if len(grupper) > 1:
        # Slå sammen små mapper så vi ikke får mange bittesmå biter
        biter, gjeldende, sum_g = [], [], 0
        for nokkel in sorted(grupper):
            g = grupper[nokkel]
            t = sum(tok(f) for f in g)
            if t > TAK:
                biter.extend(del_opp(nokkel.split("/")[-1], g, dybde + 1))
                continue
            if sum_g + t > TAK and gjeldende:
                biter.append((None, gjeldende))
                gjeldende, sum_g = [], 0
            gjeldende += g
            sum_g += t
        if gjeldende:
            biter.append((None, gjeldende))
        return [(f"{navn}-{i + 1}", b) for i, (_, b) in enumerate(biter)]
    # Én mappe eller bare filer: del på filer
    biter, gjeldende, sum_g = [], [], 0
    for f in filer:
        t = tok(f)
        if sum_g + t > TAK and gjeldende:
            biter.append(gjeldende)
            gjeldende, sum_g = [], 0
        gjeldende.append(f)
        sum_g += t
    if gjeldende:
        biter.append(gjeldende)
    return [(f"{navn}-{i + 1}", b) for i, b in enumerate(biter)]


def pakk(fam, deler):
    """Slå små biter i samme familie sammen (største først) så vi får færre og jevnere biter under TAK."""
    if len(deler) == 1:
        return [(fam, deler[0])]
    deler = sorted(deler, key=lambda b: -sum(tok(f) for f in b))
    sekker = []
    for d in deler:
        t = sum(tok(f) for f in d)
        for s in sekker:
            if s[0] + t <= TAK:
                s[0] += t
                s[1].extend(d)
                break
        else:
            sekker.append([t, list(d)])
    if len(sekker) == 1:
        return [(fam, sorted(sekker[0][1]))]
    return [(f"{fam}-{i + 1}", sorted(s[1])) for i, s in enumerate(sekker)]


def biter():
    alle = kodefiler()
    brukt, ut = set(), []
    for fam, mapper in FAMILIER.items():
        filer = [f for f in alle if f.split("/")[0] in mapper]
        brukt.update(filer)
        if filer:
            ut.extend(pakk(fam, [b for _, b in del_opp(fam, filer, 1)]))
    rest = [f for f in alle if f not in brukt and "/" in f]
    if rest:
        ut.extend(del_opp("ukjent", rest, 1))
    return ut


if __name__ == "__main__":
    os.chdir(subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True).stdout.strip() or ".")
    b = biter()
    if len(sys.argv) > 1:
        treff = [f for n, f in b if n == sys.argv[1]]
        if not treff:
            sys.exit(f"Ukjent bit «{sys.argv[1]}». Gyldige: {', '.join(n for n, _ in b)}")
        print("\n".join(treff[0]))
    else:
        tot = 0
        for n, f in b:
            t = sum(tok(x) for x in f)
            tot += t
            print(f"{n:22} {len(f):4} filer  ~{t / 1000:5.0f}k tokens")
        print(f"{'SUM':22} {sum(len(f) for _, f in b):4} filer  ~{tot / 1000:5.0f}k tokens, {len(b)} biter")
