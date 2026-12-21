#!/usr/bin/env python3
"""Komprimering av vedlegg i Supabase Storage (Tor 14.12.2026, ctx dok-komprimering).

--maal: måler bare. Laster ned filene over MIN_MB, krymper bildene i en kopi og sjekker at teksten er lik.
Skriver resultatet i public.komprimering_maaling og i jobbens sammendrag. Endrer ingenting i Storage.

Regel: tekst og vektorgrafikk røres aldri. Bilder: lengste side høyst 1600 px, JPEG 75–80 %. Teller som sparing
bare når fila blir minst 30 % mindre og teksten er identisk. Mulige bilag (kvittering, faktura, reiseregning …)
merkes «bilag» og skal ikke byttes.
"""
import hashlib
import io, json, os, re, subprocess, sys, tempfile, urllib.request, zipfile

REF = "oqdjxiokzjepznvhbvkn"
API = "https://api.supabase.com/v1/projects/" + REF
URL = "https://" + REF + ".supabase.co"
MAKS = 1600
BILAG = re.compile(r"kvitter|faktura|invoice|receipt|bilag|reiseregning|reise- og diett|diettskjema|utlegg|ehf", re.I)


def kall(url, metode="GET", data=None, hoder=None):
    req = urllib.request.Request(url, data=data, method=metode, headers=hoder or {})
    with urllib.request.urlopen(req, timeout=300) as r:
        return r.read()


def token_hoder():
    return {"Authorization": "Bearer " + os.environ["SUPABASE_ACCESS_TOKEN"], "Content-Type": "application/json",
            "User-Agent": "kal-pdabl66y-komprimering"}


def sql(q):
    return json.loads(kall(API + "/database/query", "POST", json.dumps({"query": q}).encode(), token_hoder()))


def service_nokkel():
    for k in json.loads(kall(API + "/api-keys?reveal=true", hoder=token_hoder())):
        if k.get("name") == "service_role" and k.get("api_key"):
            print("::add-mask::" + k["api_key"])
            return k["api_key"]
    sys.exit("Fant ikke service-nøkkelen")


def tekst_pdf(data):
    with tempfile.NamedTemporaryFile(suffix=".pdf") as f:
        f.write(data); f.flush()
        r = subprocess.run(["pdftotext", "-q", f.name, "-"], capture_output=True)
        return r.stdout


def krymp_bilde(img):
    from PIL import Image, ImageOps
    img = ImageOps.exif_transpose(img)
    if img.mode not in ("RGB", "L"):
        img = img.convert("RGB")
    if max(img.size) > MAKS:
        img.thumbnail((MAKS, MAKS), Image.LANCZOS)
    b = io.BytesIO(); img.save(b, "JPEG", quality=78, optimize=True, progressive=True)
    return b.getvalue(), img.size, img.mode


def komprimer_pdf(data):
    import pikepdf
    pdf = pikepdf.open(io.BytesIO(data))
    n = 0
    for side in pdf.pages:
        for _, raw in side.images.items():
            try:
                pi = pikepdf.PdfImage(raw)
                if pi.width * pi.height < 250_000 or pi.bits_per_component == 1:
                    continue   # små bilder og svart-hvitt-skann (CCITT/JBIG2) lar vi være
                if str(raw.get("/ColorSpace", "")) in ("/DeviceCMYK",):
                    continue
                ny, (w, h), mode = krymp_bilde(pi.as_pil_image())
                if len(ny) >= len(raw.read_raw_bytes()):
                    continue
                raw.write(ny, filter=pikepdf.Name.DCTDecode)
                raw.Width, raw.Height, raw.BitsPerComponent = w, h, 8
                raw.ColorSpace = pikepdf.Name.DeviceRGB if mode == "RGB" else pikepdf.Name.DeviceGray
                for k in ("/DecodeParms", "/Decode"):
                    if k in raw:
                        del raw[k]
                n += 1
            except Exception:
                continue
    ut = io.BytesIO()
    pdf.save(ut, compress_streams=True, object_stream_mode=pikepdf.ObjectStreamMode.generate)
    ut = ut.getvalue()
    return ut, n, tekst_pdf(data) == tekst_pdf(ut)


def komprimer_bilde(data):
    from PIL import Image
    ny, _, _ = krymp_bilde(Image.open(io.BytesIO(data)))
    return ny, 1, True


def komprimer_office(data):
    """docx/pptx/xlsx: bare bildene i media-mappa krympes, i samme format (så lenkene i dokumentet virker)."""
    from PIL import Image
    inn = zipfile.ZipFile(io.BytesIO(data))
    ut = io.BytesIO(); n = 0
    with zipfile.ZipFile(ut, "w", zipfile.ZIP_DEFLATED) as z:
        for info in inn.infolist():
            b = inn.read(info.filename)
            if "/media/" in info.filename and len(b) > 200_000 and info.filename.lower().endswith((".jpg", ".jpeg", ".png")):
                try:
                    img = Image.open(io.BytesIO(b))
                    if max(img.size) > MAKS:
                        img.thumbnail((MAKS, MAKS), Image.LANCZOS)
                    bb = io.BytesIO()
                    if info.filename.lower().endswith(".png"):
                        img.save(bb, "PNG", optimize=True)
                    else:
                        img.convert("RGB").save(bb, "JPEG", quality=78, optimize=True)
                    if len(bb.getvalue()) < len(b):
                        b = bb.getvalue(); n += 1
                except Exception:
                    pass
            z.writestr(info, b)
    return ut.getvalue(), n, True   # xml-en (teksten) er ikke rørt


def main():
    min_bytes = int(float(os.environ.get("MIN_MB", "1")) * 1048576)
    nokkel = service_nokkel()
    filer = sql(f"""select bucket_id, name, metadata->>'mimetype' mime, (metadata->>'size')::bigint sz, metadata->>'eTag' etag
                    from storage.objects where (metadata->>'size')::bigint > {min_bytes}
                      and bucket_id <> 'trening'   -- Elisabeths treningsapper røres ikke (gjennomgang 21.12.2026)
                    order by sz desc""")
    sett = {}
    rader = []
    for f in filer:
        b, navn, mime, sz, etag = f["bucket_id"], f["name"], f["mime"] or "", f["sz"], f["etag"]
        kategori = "bilag" if BILAG.search(navn) else "vanlig"
        nokkel_kopi = (etag, sz)
        if nokkel_kopi in sett:
            rader.append((b, navn, mime, sz, None, None, None, "kopi", "Samme fil som " + sett[nokkel_kopi]))
            continue
        sett[nokkel_kopi] = b + "/" + navn
        try:
            data = kall(f"{URL}/storage/v1/object/{b}/{urllib.request.quote(navn)}",
                        hoder={"apikey": nokkel, "Authorization": "Bearer " + nokkel})
            low = navn.lower()
            if mime == "application/pdf" or low.endswith(".pdf"):
                ny, n, lik = komprimer_pdf(data)
            elif mime.startswith("image/") or low.endswith((".jpg", ".jpeg", ".png", ".heic")):
                ny, n, lik = komprimer_bilde(data)
            elif low.endswith((".docx", ".pptx", ".xlsx")):
                ny, n, lik = komprimer_office(data)
            else:
                rader.append((b, navn, mime, sz, None, None, 0, kategori, "Filtypen røres ikke")); continue
            rader.append((b, navn, mime, sz, len(ny), lik, n, kategori, None))
            # Loggen er offentlig (offentlig repo): aldri filnavn, bare bøtte, filtype og en kort kode (gjennomgang 21.12.2026)
            kode = hashlib.sha256(navn.encode()).hexdigest()[:8]
            print(f"{sz/1048576:6.1f} MB → {len(ny)/1048576:6.1f} MB  {'tekst lik' if lik else 'TEKST ULIK'}  {kategori:6}  {b}/{kode}{os.path.splitext(navn)[1][:6]}")
        except Exception as e:
            rader.append((b, navn, mime, sz, None, None, None, kategori, "Feil: " + str(e)[:200]))

    def lit(v):
        if v is None:
            return "null"
        if isinstance(v, bool):
            return "true" if v else "false"
        if isinstance(v, int):
            return str(v)
        return "'" + str(v).replace("'", "''") + "'"
    for i in range(0, len(rader), 50):
        verdier = ",".join("(" + ",".join(lit(x) for x in r) + ",now())" for r in rader[i:i + 50])
        sql("insert into public.komprimering_maaling (bucket, sti, mime, for_bytes, etter_bytes, tekst_lik, bilder, kategori, merknad, malt) values "
            + verdier + " on conflict (bucket, sti) do update set for_bytes=excluded.for_bytes, etter_bytes=excluded.etter_bytes, "
            "tekst_lik=excluded.tekst_lik, bilder=excluded.bilder, kategori=excluded.kategori, merknad=excluded.merknad, malt=now()")

    mb = lambda x: x / 1048576
    total = sum(r[3] for r in rader)
    godt = [r for r in rader if r[4] is not None and r[5] and r[7] == "vanlig" and r[4] <= 0.7 * r[3]]
    spart = sum(r[3] - r[4] for r in godt)
    kopier = sum(r[3] for r in rader if r[7] == "kopi")
    sammendrag = (f"## Komprimering – måling\n\n"
                  f"- Filer over {mb(min_bytes):.0f} MB: {len(rader)} ({mb(total):.1f} MB)\n"
                  f"- Kan krympes minst 30 % med lik tekst (ikke bilag): {len(godt)} filer, sparer **{mb(spart):.1f} MB**\n"
                  f"- Kopier av samme fil (blant de store): {mb(kopier):.1f} MB\n"
                  f"- Mulige bilag (røres ikke): {sum(1 for r in rader if r[7] == 'bilag')}\n"
                  f"- Tekst ulik etter krymping (byttes ikke): {sum(1 for r in rader if r[5] is False)}\n")
    print(sammendrag)
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        open(os.environ["GITHUB_STEP_SUMMARY"], "a").write(sammendrag)


if __name__ == "__main__":
    if "--maal" not in sys.argv:
        sys.exit("Bruk: komprimer.py --maal (bytting er ikke laget ennå – venter på Tors ja)")
    main()
