"""Hva APK-en består av, i megabyte: python3 apk.py <apk>"""
import collections, sys, zipfile
s = collections.Counter()
with zipfile.ZipFile(sys.argv[1]) as z:
    for i in z.infolist():
        d = i.filename.split("/")
        s["/".join(d[:2]) if d[0] == "lib" else "dex" if d[0].endswith(".dex") else d[0] if len(d) > 1 else "annet"] += i.compress_size
    so = sorted(((i.compress_size, i.filename) for i in z.infolist() if i.filename.endswith(".so")), reverse=True)[:12]
print(" | ".join(f"{k} {v / 1e6:.1f} MB" for k, v in s.most_common(8)))
print(", ".join(f"{n.split('/')[-1]} {b / 1e6:.1f}" for b, n in so))
