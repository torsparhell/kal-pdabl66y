"""Skriver små utgaver av bildene til loggen (base64), og henter dem ut igjen: bilder.py <mappe> | bilder.py --hent <logg> <mappe>"""
import base64, glob, io, os, re, sys

if sys.argv[1] == "--hent":
    d = {}
    for l in open(sys.argv[2], encoding="utf-8", errors="replace"):
        m = re.search(r"BILDE (\S+) (\S+)\s*$", l)
        if m: d.setdefault(m[1], []).append(m[2])
    os.makedirs(sys.argv[3], exist_ok=True)
    for n, x in d.items(): open(os.path.join(sys.argv[3], n + ".jpg"), "wb").write(base64.b64decode("".join(x)))
    print(len(d), "bilder")
else:
    from PIL import Image
    for f in sorted(glob.glob(sys.argv[1] + "/*.png")):
        i = Image.open(f).convert("RGB"); i.thumbnail((1100, 1100)); b = io.BytesIO(); i.save(b, "JPEG", quality=72)
        t = base64.b64encode(b.getvalue()).decode()
        for k in range(0, len(t), 4000): print("BILDE", os.path.basename(f)[:-4], t[k:k + 4000])
