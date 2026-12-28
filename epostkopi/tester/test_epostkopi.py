"""python -m unittest discover -s tester -t .   (fra epostkopi/). Bruker aldri nettet, bare oppdiktede e-poster."""
import csv
import importlib.resources
import io
import json
import os
import shutil
import sqlite3
import subprocess
import sys
import tempfile
import threading
import time
import unittest
import urllib.error
import urllib.parse
import urllib.request
import zipfile
from pathlib import Path
from unittest import mock

from epostkopi import felles, google, imap, indeks, lenke, tailnett, tekst, tjeneste, vakt
from epostkopi.__main__ import main
from epostkopi.hemmelig import Nokler
from epostkopi.lager import Lager, les_hode
from tester import proveserver as ps


def pdf(tekst_):
    inn = f"BT /F1 12 Tf 50 700 Td ({tekst_}) Tj ET".encode()
    deler = [b"<</Type/Catalog/Pages 2 0 R>>", b"<</Type/Pages/Kids[3 0 R]/Count 1>>",
             b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 600 800]/Contents 4 0 R/Resources<</Font<</F1 5 0 R>>>>>>",
             b"<</Length %d>>stream\n%s\nendstream" % (len(inn), inn), b"<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>"]
    ut, pos = b"%PDF-1.4\n", []
    for i, d in enumerate(deler, 1):
        pos.append(len(ut))
        ut += b"%d 0 obj%s endobj\n" % (i, d)
    x = len(ut)
    ut += b"xref\n0 6\n0000000000 65535 f \n" + b"".join(b"%010d 00000 n \n" % p for p in pos)
    return ut + b"trailer<</Size 6/Root 1 0 R>>\nstartxref\n%d\n%%%%EOF" % x


def docx(tekst_):
    b = io.BytesIO()
    with zipfile.ZipFile(b, "w") as z:
        z.writestr("word/document.xml", f"<w:document><w:body><w:p><w:r><w:t>{tekst_}</w:t></w:r></w:p></w:body></w:document>")
    return b.getvalue()


class Grunn(unittest.TestCase):
    def setUp(self):
        self.rot = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.rot, ignore_errors=True)
        i, g = ps.standard()
        self.imap, self.gmail = ps.start(ps.Imap(i)), ps.start(ps.Gmail(g))
        self.addCleanup(self.imap.server_close)
        self.addCleanup(self.gmail.server_close)
        self.addCleanup(self.imap.shutdown)
        self.addCleanup(self.gmail.shutdown)
        self.skriv_oppsett()
        n = Nokler(self.rot / "nokler")
        n.lagre("sparhell", "hemmelig")
        n.lagre("gmail", "fornyer-1")

    def skriv_oppsett(self, **ekstra):
        (self.rot / "oppsett.json").write_text(json.dumps({
            "minsteLedigGB": 0, "maksMbit": 0, "indeks": True, "nyeKontoer": False, "googleKlient": "x.apps.googleusercontent.com", "kontoer": [
                {"navn": "sparhell", "type": "imap", "bruker": "ola@example.com", "tjener": "127.0.0.1",
                 "port": self.imap.server_address[1], "tls": False},
                {"navn": "gmail", "type": "gmail", "bruker": "ola@gmail.example", "proveserver": self.gmail.server_port}], **ekstra}), "utf-8")

    def kjor(self, *a):
        with mock.patch("epostkopi.felles.lav_prioritet"):
            return main(["--oppsett", str(self.rot / "oppsett.json"), *a])

    def db(self, sql, *a):
        db = sqlite3.connect(self.rot / "data" / "kopi.sqlite")
        try:
            return db.execute(sql, a).fetchall()
        finally:
            db.close()

    def filer(self, konto):
        return sorted((self.rot / "data" / konto).rglob("*.eml"))


class Kopi(Grunn):
    def test_hel_kopi_ett_eksemplar_og_bare_lesing(self):
        self.assertEqual(self.kjor("hent"), 0)
        self.assertEqual(len(self.filer("sparhell")), 5)      # 6 plasser, men e-post 1 ligger i to mapper
        self.assertEqual(len(self.filer("gmail")), 22)
        self.assertEqual(self.db("select count(*) from kilde where konto='sparhell'"), [(6,)])
        # Byte for byte som på serveren
        self.assertIn(ps.epost(4), [f.read_bytes() for f in self.filer("sparhell")])
        # Alt serverne ble bedt om
        verb = {k.split(" ")[0] if not k.startswith("UID") else " ".join(k.split(" ")[:2]) for k in self.imap.logg}
        self.assertLessEqual(verb, {"CAPABILITY", "LOGIN", "LIST", "EXAMINE", "UID SEARCH", "UID FETCH", "LOGOUT"})
        self.assertFalse([k for k in self.imap.logg if "BODY[" in k])      # bare BODY.PEEK, som ikke merker som lest
        self.assertEqual({k for k in self.gmail.logg if not k.startswith("GET ")}, {"POST /token"})
        # Gmail-etiketter, uten UNREAD
        self.assertEqual({n for n, in self.db("select distinct navn from etikett")}, {"INBOX", "SENT", "SPAM", "Forening/Årsmøte"})
        logg = (self.rot / "logg/logg.txt").read_text("utf-8")
        for hemmelig in ("Prøve", "kari", "hemmelig", "fornyer-1", "Arkiv"):
            self.assertNotIn(hemmelig, logg)

    def test_andre_gang_henter_bare_nytt_og_slettet_blir_liggende(self):
        self.kjor("hent")
        self.imap.logg.clear()
        del self.imap.mapper["INBOX"][2], self.gmail.poster["g6"]
        self.imap.mapper["INBOX"][8] = ps.epost(50)
        self.assertEqual(self.kjor("hent"), 0)
        self.assertEqual([k for k in self.imap.logg if "BODY" in k], ["UID FETCH 8 (BODY.PEEK[])"])
        self.assertEqual(len(self.filer("sparhell")), 6)
        self.assertEqual(len(self.filer("gmail")), 22)
        self.assertEqual(self.db("select count(*) from kilde where borte is not null"), [(2,)])
        with open(self.rot / "data/sparhell/oversikt.csv", encoding="utf-8-sig") as f:
            rader = list(csv.DictReader(f, delimiter=";"))
        self.assertEqual([r["Emne"] for r in rader if r["Slettet i postkassen"]], ["Prøve nr. 2 æøå"])
        self.assertTrue((self.rot / "data/sparhell" / rader[0]["Fil"]).exists())

    def test_brudd_midt_i_fortsetter_neste_gang(self):
        self.imap.kutt_etter = 4
        self.assertEqual(self.kjor("hent"), 1)
        self.assertEqual(len(self.filer("gmail")), 22)         # den andre kontoen går likevel
        self.imap.kutt_etter = None
        self.assertEqual(self.kjor("hent"), 0)
        self.assertEqual(len(self.filer("sparhell")), 5)
        self.assertFalse(list(self.rot.rglob("*.ny")))

    def test_ny_uidvalidity_gir_ikke_dobbelt(self):
        self.kjor("hent")
        self.imap.gyldig = 8
        self.assertEqual(self.kjor("hent"), 0)
        self.assertEqual(len(self.filer("sparhell")), 5)

    def test_skadet_fil_hentes_paa_nytt(self):
        self.kjor("hent")
        f, g = self.filer("sparhell")[0], self.filer("gmail")[0]
        hel = f.read_bytes()
        f.write_bytes(b"X" + hel[1:])       # samme størrelse, feil innhold
        g.unlink()
        self.assertEqual(self.kjor("hent"), 0)
        self.assertEqual(f.read_bytes(), hel)
        self.assertTrue(g.exists())

    def test_google_grenser_og_feil(self):
        self.gmail.feil = [429, 403, 500]
        self.assertEqual(self.kjor("hent"), 0)
        Nokler(self.rot / "nokler").lagre("gmail", "utgått")
        self.assertEqual(self.kjor("hent"), 1)
        self.assertIn("gmail: logg-inn.", (self.rot / "logg/logg.txt").read_text("utf-8"))

    def test_full_disk_stopper_uten_skade(self):
        self.skriv_oppsett(minsteLedigGB=10 ** 9)
        self.assertEqual(self.kjor("hent"), 1)
        self.assertIn("sparhell: plass.", (self.rot / "logg/logg.txt").read_text("utf-8"))

    def test_flyttes_til_ny_maskin(self):
        """Bare datamappa kopieres. Ny innlogging, ingen ny henting, søket virker."""
        self.kjor("hent")
        ny = self.rot / "ny maskin"
        shutil.copytree(self.rot / "data", ny / "epost")
        d = json.loads((self.rot / "oppsett.json").read_text("utf-8"))
        d["datamappe"] = "epost"
        (ny / "oppsett.json").write_text(json.dumps(d), "utf-8")
        n = Nokler(ny / "nokler")
        self.assertIsNone(n.les("gmail"))
        n.lagre("sparhell", "hemmelig")
        n.lagre("gmail", "fornyer-1")
        self.imap.logg.clear()
        self.gmail.logg.clear()
        with mock.patch("epostkopi.felles.lav_prioritet"):
            self.assertEqual(main(["--oppsett", str(ny / "oppsett.json"), "hent"]), 0)
        self.assertFalse([k for k in self.imap.logg if "FETCH" in k] + [k for k in self.gmail.logg if "/messages/" in k])
        s = indeks.Sok(ny / "epost")
        self.addCleanup(s.lukk)
        self.assertEqual(len(s.finn("prøve")["treff"]), 26)

    def test_filnavn_gyldige_overalt(self):
        self.kjor("hent")
        for f in self.filer("gmail") + self.filer("sparhell"):
            self.assertRegex(f.relative_to(self.rot / "data").as_posix(), r"^[a-z]+/\d{4}/\d\d/\d{8}-\d{6}-[0-9a-f]{16}\.eml$")

    def test_odelagt_oversikt_lages_paa_nytt(self):
        """Av reserven og filene. E-post som er slettet i postkassen, kan fortsatt søkes i."""
        self.kjor("hent")
        self.imap.mapper["INBOX"][8] = ps.epost(50, "Etter reserven")
        reserve = (self.rot / "data/kopi-forrige.sqlite").read_bytes()
        self.kjor("hent")
        del self.imap.mapper["INBOX"][8], self.gmail.poster["g6"]
        for med_reserve in (True, False):
            (self.rot / "data/kopi.sqlite").write_bytes(b"tull" * 5000)
            (self.rot / "data/kopi-forrige.sqlite").write_bytes(reserve if med_reserve else b"tull" * 5000)
            self.assertEqual(self.kjor("hent"), 0)
            self.assertIn("laget på nytt", (self.rot / "logg/logg.txt").read_text("utf-8"))
            self.assertEqual((len(self.filer("sparhell")), len(self.filer("gmail"))), (6, 22))
            self.assertEqual(self.db("select count(*), count(distinct sti) from melding"), [(28, 28)])
            s = indeks.Sok(self.rot / "data")
            self.assertEqual([t["emne"] for t in s.finn("reserven")["treff"]], ["Etter reserven"])
            s.lukk()
        self.assertEqual(len(list((self.rot / "data").glob("kopi-odelagt-*"))) >= 2, True)

    def test_oversikt_som_er_borte(self):
        """Skal ikke gi en tom ny oversikt, og så en tom reserve."""
        self.kjor("hent")
        del self.gmail.poster["g6"]
        (self.rot / "data/kopi.sqlite").unlink()
        self.assertEqual(self.kjor("hent"), 0)
        self.assertEqual(self.db("select count(*) from melding"), [(27,)])

    def test_status_og_indeks_lager_ikke_en_tom_oversikt(self):
        """Kontrollrunden 26.12.2026: ellers ble reserven ikke brukt, og så skrevet over med en tom."""
        self.kjor("hent")
        del self.gmail.poster["g6"]
        (self.rot / "data/kopi.sqlite").unlink()
        with mock.patch.object(sys, "stderr", None):
            self.assertEqual((self.kjor("status"), self.kjor("indeks")), (2, 2))
        self.assertFalse((self.rot / "data/kopi.sqlite").exists())
        Lager(self.rot / "data").lukk()        # og er det likevel blitt en tom oversikt: reserven brukes
        self.assertEqual(self.kjor("hent"), 0)
        self.assertEqual(self.db("select count(*) from melding"), [(27,)])
        self.assertEqual(self.db("select count(*) from kilde where borte is not null"), [(1,)])
        reserve = sqlite3.connect(self.rot / "data/kopi-forrige.sqlite")
        self.addCleanup(reserve.close)
        self.assertEqual(reserve.execute("select count(*) from melding").fetchall(), [(27,)])

    def test_laast_fil_er_ikke_skadet(self):
        """Virusprogrammet holder en hel fil et øyeblikk. Den skal stå i fred, også når e-posten er slettet i postkassen."""
        self.kjor("hent")
        for m in self.imap.mapper.values():
            m.clear()
        ekte = open

        def laast(fil, *a, **k):
            if str(fil).endswith(".eml") and "sparhell" in str(fil):
                raise PermissionError(13, "holdt av et annet program")
            return ekte(fil, *a, **k)
        with mock.patch("epostkopi.lager.open", laast, create=True):
            self.assertEqual(self.kjor("hent"), 0)
        self.assertEqual((len(self.filer("sparhell")), len(list((self.rot / "data/sparhell").rglob("*.skadet")))), (5, 0))
        self.assertEqual(self.kjor("hent"), 0)
        self.assertNotIn("skadet", (self.rot / "logg/logg.txt").read_text("utf-8"))

    def test_skadet_fil_som_ikke_kan_flyttes_stopper_ikke_resten(self):
        self.kjor("hent")
        f = self.filer("sparhell")[0]
        f.write_bytes(b"X" + f.read_bytes()[1:])
        self.gmail.poster["ny"] = (ps.epost(77, "Kom samme dag"), ["INBOX"])
        ekte = os.replace

        def laast(fra, til):
            if str(til).endswith(".skadet"):
                raise PermissionError(13, "holdt av et annet program")
            return ekte(fra, til)
        with mock.patch("epostkopi.lager.os.replace", laast):
            self.kjor("hent")
        self.assertEqual(len(self.filer("gmail")), 23, "den andre kontoen hentes likevel")
        self.assertNotIn("Uventet feil", (self.rot / "logg/logg.txt").read_text("utf-8"))

    def test_hel_fil_som_ble_lagt_til_side_settes_tilbake(self):
        """Det som alt er rammet: e-posten er slettet i postkassen, og den hele fila heter .skadet."""
        self.kjor("hent")
        for m in self.imap.mapper.values():
            m.clear()
        self.kjor("hent")
        for f in self.filer("sparhell"):
            f.rename(f.with_suffix(".skadet"))
        self.assertEqual(self.kjor("hent"), 0)
        self.assertEqual((len(self.filer("sparhell")), len(list((self.rot / "data/sparhell").rglob("*.skadet")))), (5, 0))

    def test_reserve_som_ikke_lar_seg_skrive_meldes(self):
        sendt = []
        self.skriv_oppsett(vakt={"adresse": "http://x", "offentligNokkel": "p"})
        Nokler(self.rot / "nokler").lagre("vakt", "v" * 43)
        with mock.patch("epostkopi.vakt._rpc", lambda v, n, d: sendt.append(d["p_status"]) or True), \
                mock.patch.object(Lager, "ta_reserve", side_effect=felles.Feil("disk", "Fikk ikke skrevet reserven av oversikten (PermissionError)")):
            self.assertEqual(self.kjor("hent"), 1)
        self.assertEqual({r["kode"] for r in sendt[0]}, {"disk"})

    def test_rar_html_henger_ikke(self):
        for s in ("<a " * 300_000, "<title " * 200_000, "<style " * 200_000):
            start = time.monotonic()
            tekst.fra_html(s)
            self.assertLess(time.monotonic() - start, 10)

    def test_stopper_aldri_stille(self):
        sendt = []
        self.skriv_oppsett(vakt={"adresse": "http://x", "offentligNokkel": "p"})
        Nokler(self.rot / "nokler").lagre("vakt", "v" * 43)
        with mock.patch("epostkopi.vakt._rpc", lambda v, n, d: sendt.append(d["p_status"]) or True), \
                mock.patch.object(Lager, "kontroller_filer", side_effect=RuntimeError("hemmelig emne")):
            self.assertEqual(self.kjor("hent"), 1)
        self.assertEqual([(r["konto"], r["kode"]) for r in sendt[0]], [("sparhell", "feil"), ("gmail", "feil")])
        logg = (self.rot / "logg/logg.txt").read_text("utf-8")
        self.assertIn("Uventet feil (RuntimeError", logg)
        self.assertNotIn("hemmelig", logg)

    def test_bare_en_om_gangen(self):
        with felles.EnOmGangen(self.rot / "logg/henting.las"):
            self.assertEqual(self.kjor("hent"), 2)

    def test_rare_hoder(self):
        for raa in (b"", b"Date: tull\r\nSubject: =?utf-8?B?!!?=\r\n\r\nx", b"\xff\xfe\x00", b"Date: Mon, 1 Jan 1900 00:00:00 +0000\r\nFrom: \xe6\r\n\r\n"):
            self.assertEqual(les_hode(raa, 1_600_000_000)[1], 1_600_000_000)


class Oppgradering(Grunn):
    """Oppsettfila på Visning ble laget av 1.0 med to kontoer. Kasserer kom i 1.3 (Tor 23.12.2026)."""

    def setUp(self):
        super().setUp()
        self.fil = self.rot / "oppsett.json"
        self.mal = json.loads(importlib.resources.files("epostkopi").joinpath("mal.json").read_text("utf-8"))

    def gammelt(self, **ekstra):
        """Som 1.0–1.2 skrev den, med valg Tor kan ha endret"""
        d = {**self.mal, "kontoer": self.mal["kontoer"][:2], "maksMbit": 80, "indeks": True, "egetFelt": "står", **ekstra}
        self.fil.write_text(json.dumps(d), "utf-8-sig")       # med BOM, som etter Notisblokk
        return d

    def navn(self):
        with mock.patch("builtins.print") as ut:
            self.assertEqual(self.kjor("lag-oppsett"), 0)
        navn = ut.call_args.args[0].split("\n")       # det installasjonsskriptet går gjennom
        self.assertEqual(navn, [k["navn"] for k in self.les()["kontoer"]])
        return navn

    def les(self):
        return json.loads(self.fil.read_text("utf-8-sig"))

    def test_ny_konto_kommer_inn_og_resten_staar(self):
        for_ = self.gammelt()
        self.assertEqual(self.navn(), ["gmail", "sparhell", "kasserer", "batblib"])
        d = self.les()
        self.assertEqual({k: v for k, v in d.items() if k not in ("kontoer", "malkontoer")}, {k: v for k, v in for_.items() if k != "kontoer"})
        self.assertEqual(d["kontoer"][:2], for_["kontoer"])
        self.assertEqual(d["kontoer"][2], self.mal["kontoer"][2])
        # Bare den nye mangler innlogging
        self.assertEqual([self.kjor("er-logget-inn", k) for k in ("gmail", "sparhell", "kasserer")], [0, 0, 1])
        innhold = self.fil.read_bytes()
        self.navn()
        self.assertEqual(self.fil.read_bytes(), innhold, "andre gang endres ingenting")
        self.assertFalse(list(self.rot.glob("*.ny")))

    def test_konto_som_er_tatt_bort_kommer_ikke_tilbake(self):
        self.gammelt()
        self.navn()
        d = self.les()
        d["kontoer"] = [k for k in d["kontoer"] if k["navn"] != "kasserer"]
        self.fil.write_text(json.dumps(d), "utf-8")
        self.assertEqual(self.navn(), ["gmail", "sparhell", "batblib"])
        self.gammelt(kontoer=self.mal["kontoer"][:1])         # sparhell tatt bort før 1.3
        self.assertEqual(self.navn(), ["gmail", "kasserer", "batblib"])

    def test_samme_konto_under_annet_navn_legges_ikke_til(self):
        egen = {**self.mal["kontoer"][2], "navn": "forening", "bruker": self.mal["kontoer"][2]["bruker"].upper()}
        self.gammelt(kontoer=[egen])
        self.assertEqual(self.navn(), ["forening", "batblib"])

    def test_helt_ny_installasjon_og_proveoppsett(self):
        self.fil.unlink()
        self.assertEqual(self.navn(), ["gmail", "sparhell", "kasserer", "batblib"])
        self.assertEqual(self.les()["malkontoer"], ["gmail", "sparhell", "kasserer", "batblib"])
        self.skriv_oppsett()
        for_ = self.fil.read_bytes()
        self.assertEqual(self.navn(), ["sparhell", "gmail"])
        self.assertEqual(self.fil.read_bytes(), for_, "prøveoppsettet får aldri ekte kontoer")

    def test_hele_veien_med_en_tredje_konto(self):
        """Ikke logget inn: de andre går som før. Logget inn: bare den nye hentes, og søket virker mens den hentes."""
        self.assertEqual(self.kjor("hent"), 0)
        d = self.les()
        d["kontoer"].append({**d["kontoer"][1], "navn": "forening", "bruker": "styret@example.com"})
        self.fil.write_text(json.dumps(d), "utf-8")
        sendt = []
        self.skriv_oppsett(kontoer=d["kontoer"], vakt={"adresse": "http://x", "offentligNokkel": "p"})
        Nokler(self.rot / "nokler").lagre("vakt", "v" * 43)
        with mock.patch("epostkopi.vakt._rpc", lambda v, n, d: sendt.append(d["p_status"]) or True):
            self.assertEqual(self.kjor("hent"), 1)
        self.assertEqual([(r["konto"], r["kode"]) for r in sendt[0]], [("sparhell", "ok"), ("gmail", "ok"), ("forening", "logg-inn")])
        self.assertEqual(sendt[0][2]["kopi"], 0)
        Nokler(self.rot / "nokler").lagre("forening", "fornyer-1")
        for f in (self.rot / "data").glob("indeks.sqlite*"):      # som når en ny utgave må bygge indeksen på nytt
            f.unlink()
        ekte, i_indeksen = google.hent, {}

        def hent(k, *a):
            s = indeks.Sok(self.rot / "data") if (self.rot / "data/indeks.sqlite").exists() else None
            i_indeksen[k["navn"]] = s.db.execute("select count(*) from post").fetchone()[0] if s else None
            if s:
                s.lukk()
            return ekte(k, *a)
        with mock.patch("epostkopi.google.hent", hent):
            self.assertEqual(self.kjor("hent"), 0)
        self.assertEqual(i_indeksen, {"gmail": None, "forening": 27})
        self.assertEqual((len(self.filer("sparhell")), len(self.filer("gmail")), len(self.filer("forening"))), (5, 22, 22))

        s = indeks.Sok(self.rot / "data")
        self.addCleanup(s.lukk)
        t = [t for t in s.finn("prøve 3", maks=200)["treff"] if t["messageId"] == "prove-3@example.com"]
        self.assertEqual(len(t), 1, "samme e-post i tre kontoer er ett treff")
        self.assertEqual({x["konto"] for x in t[0]["steder"]}, {"sparhell", "gmail", "forening"})
        bare = s.finn("prøve", maks=200, kontoer={"forening"})["treff"]
        self.assertEqual({x["konto"] for t in bare for x in t["steder"]}, {"forening"})
        self.assertEqual(len(bare), 22)
        # Sidene går opp også når det siles på konto
        a = s.finn("prøve", maks=8, kontoer={"sparhell"})
        self.assertEqual([len(a["treff"]), a["neste"]], [5, None])
        a = s.finn("prøve", maks=8, kontoer={"forening"})
        b = s.finn("prøve", maks=200, kontoer={"forening"}, for_rad=a["neste"])
        self.assertEqual([t["messageId"] for t in a["treff"] + b["treff"]], [t["messageId"] for t in bare])

    def test_kontoene_brev_spor_om(self):
        self.gammelt()
        self.navn()
        o = felles.Oppsett(self.fil)
        g, s, k, _ = (x["bruker"] for x in o.kontoer)
        self.assertEqual(tjeneste.velg_kontoer(o, k.upper()), {"kasserer"})
        self.assertEqual(tjeneste.velg_kontoer(o, f"{g}, {k}"), {"gmail", "kasserer"})
        for alle in ("", " , ", "ukjent@example.com", f"{k},ukjent@example.com"):
            self.assertIsNone(tjeneste.velg_kontoer(o, alle))


class Laasen(unittest.TestCase):
    def test_slipper_bare_lesing(self):
        class I:
            sendt = []

            def send(self, d):
                self.sendt.append(d)
        for god in (b"A1 EXAMINE \"INBOX\"\r\n", b"A1 UID FETCH 1,2 (BODY.PEEK[])\r\n", b"A1 UID SEARCH ALL\r\n", b"A1 LOGOUT\r\n"):
            i = I()
            imap.Laas(i)
            i.send(god[:4])
            i.send(god[4:])
            self.assertEqual(i.sendt[-1], god)
        for farlig in (b"A1 SELECT INBOX\r\n", b"A1 UID STORE 1 +FLAGS (\\Seen)\r\n", b"A1 UID FETCH 1 (BODY[])\r\n", b"A1 EXPUNGE\r\n",
                       b"A1 UID MOVE 1 X\r\n", b"A1 DELETE INBOX\r\n", b"A1 APPEND INBOX {3}\r\n", b"A1 NOOP\r\nA2 EXPUNGE\r\n"):
            i = I()
            imap.Laas(i)
            n = len(i.sendt)
            with self.assertRaises(RuntimeError):
                i.send(farlig)
            self.assertEqual(len(i.sendt), n)


class Innlogging(Grunn):
    kl = {"id": "klient", "hemmelighet": "x"}

    def logg_inn(self, scope=google.LESE, konto="ola@gmail.example", tukle=False, kl=None, mottak=None, svar=None):
        self.gmail.scope, self.gmail.konto = scope, konto
        base = f"http://127.0.0.1:{self.gmail.server_port}/"

        def nettleser(adresse):
            self.q = q = dict(urllib.parse.parse_qsl(urllib.parse.urlsplit(adresse).query))

            def svar():
                if tukle:
                    urllib.request.urlopen(q["redirect_uri"] + "?code=ond&state=feil").read()
                urllib.request.urlopen(q["redirect_uri"] + "?code=abc&state=" + q["state"]).read()
            threading.Thread(target=(lambda: egen(q)) if egen else svar).start()
        egen = svar
        return google.logg_inn("ola@gmail.example", nettleser, kl or self.kl, 0, 20, ("http://x/", base + "token", base), mottak)

    def test_riktig(self):
        self.assertEqual(self.logg_inn(tukle=True), "fornyer-1")
        self.assertEqual(self.q["scope"], google.LESE)
        self.assertNotIn("include_granted_scopes", self.q)
        self.assertEqual(self.gmail.felt["code"], "abc")

    def test_klienten_uten_hemmelighet(self):
        """Som med Apple-appenes klient: svaret kommer som en lenke. På Windows går den gjennom Windows selv."""
        kl, fil = {"id": "123-prove.apps.googleusercontent.com"}, self.rot / "nokler/venter"

        def svar(q):
            self.assertEqual(q["redirect_uri"], "com.googleusercontent.apps.123-prove:/oauthredirect")
            l = q["redirect_uri"] + "?" + urllib.parse.urlencode({"state": q["state"], "code": "4/0Ab c&d"})
            os.startfile(l) if felles.WINDOWS else lenke.gi_videre(l, fil)
        self.skriv_oppsett()
        with lenke.Mottak(kl["id"], fil, self.rot / "oppsett.json") as m:
            self.assertEqual(self.logg_inn(kl=kl, mottak=m, svar=svar), "fornyer-1")
        self.assertEqual(self.gmail.felt["code"], "4/0Ab c&d")
        self.assertNotIn("client_secret", self.gmail.felt)
        self.assertFalse(fil.exists())
        if felles.WINDOWS:
            import winreg
            with self.assertRaises(OSError):
                winreg.OpenKey(winreg.HKEY_CURRENT_USER, "Software\\Classes\\" + lenke.navn(kl["id"]))
        lenke.gi_videre("com.x:/?code=1", fil)      # ingen venter: ingenting skjer

    def test_for_vid_tilgang_og_feil_konto_avvises(self):
        with self.assertRaises(felles.Feil):
            self.logg_inn(scope=google.LESE + " https://mail.google.com/")
        with self.assertRaises(felles.Feil):
            self.logg_inn(konto="en.annen@gmail.example")

    def test_hemmeligheten_ligger_ikke_i_klartekst(self):
        if not felles.WINDOWS:
            self.assertEqual((self.rot / "nokler/gmail.nokkel").stat().st_mode & 0o777, 0o600)
        else:
            self.assertNotIn(b"fornyer-1", (self.rot / "nokler/gmail.dpapi").read_bytes())
        self.assertEqual(Nokler(self.rot / "nokler").les("gmail"), "fornyer-1")


class Teksten(unittest.TestCase):
    def test_html_som_sier_mer_enn_den_rene_teksten(self):
        rik = "<html><head><style>p{color:red}</style><title>Billett</title></head><body><p>Avgang Bergen spor fire klokka ni, vogn sju sete tolv</p></body></html>"
        for ren in ("Denne e-posten kan ikke vises. Åpne den i nettleseren for å se innholdet.", "", "Med hilsen Kari Prøve, avdelingen for prøver og andre lange bunntekster som varer lenge"):
            self.assertIn("Bergen spor fire", tekst._brodtekst([ren], [rik]))
        lik = "Avgang Bergen spor fire klokka ni, vogn sju sete tolv"
        self.assertEqual(tekst._brodtekst([lik], [rik]), lik, "ikke to ganger når de er like")
        self.assertNotIn("color", tekst._brodtekst([""], [rik]))

    def test_html_uten_avsluttende_merker(self):
        for h in ("<html><head><title>x</title><body><p>Kvittering</p>", "<head><meta charset=utf-8><div>Kvittering</div>", "<title>Kvittering<p>Kvittering",
                  "<head>Kvittering"):
            self.assertIn("Kvittering", tekst.fra_html(h), h)
        self.assertNotIn("skjult", tekst.fra_html("<head><style>.skjult{}</style></head><body>Kvittering"))
        self.assertNotIn("skjult", tekst.fra_html("<style>.skjult{}</style><img src=x>"))

    def test_kryptert_pdf_uten_passord(self):
        pypdf = tekst._pypdf()
        from pypdf._crypt_providers import crypt_provider
        if crypt_provider[0] == "local_crypt_fallback":
            self.skipTest("krypteringsbiblioteket er ikke installert her")
        for algoritme in ("RC4-128", "AES-128", "AES-256"):
            w, b = pypdf.PdfWriter(io.BytesIO(pdf("Kontoutskrift"))), io.BytesIO()
            w.encrypt("", "eier", algorithm=algoritme)
            w.write(b)
            self.assertNotIn(b"Kontoutskrift", b.getvalue())
            self.assertEqual(tekst.fra_vedlegg("pdf", b.getvalue()), "Kontoutskrift", algoritme)

    def test_en_odelagt_side_tar_ikke_med_seg_de_andre(self):
        pypdf = tekst._pypdf()
        w, b = pypdf.PdfWriter(), io.BytesIO()
        for t in ("Forste", "Andre", "Tredje"):
            w.append(io.BytesIO(pdf(t)))
        w.write(b)
        ekte = pypdf.PageObject.extract_text

        def les(side, *a, **k):
            t = ekte(side, *a, **k)
            if "Andre" in t:
                raise ValueError
            return t
        with mock.patch.object(pypdf.PageObject, "extract_text", les):
            self.assertEqual(tekst.fra_vedlegg("pdf", b.getvalue()), "Forste Tredje")


class Soket(Grunn):
    def setUp(self):
        super().setUp()
        self.imap.mapper["INBOX"][20] = ps.epost(60, "Faktura for strøm", vedlegg=[("regning.pdf", "application/pdf", pdf("Kontonummer Lynvingen AS")),
            ("søknad.docx", "application/vnd.openxmlformats-officedocument.wordprocessingml.document", docx("Stipend til Åse Ødegård")),
            ("ødelagt.pdf", "application/pdf", b"%PDF-1.4 tull"), ("bombe.docx", "application/zip", b"PK tull")])
        self.kjor("hent")
        self.s = indeks.Sok(self.rot / "data")
        self.addCleanup(self.s.lukk)

    def emner(self, q, **k):
        return [t["emne"] for t in self.s.finn(q, **k)["treff"]]

    def test_treff(self):
        self.assertEqual(self.emner("lynvingen"), ["Faktura for strøm"])
        self.assertEqual(self.emner("ødegård stipend"), ["Faktura for strøm"])
        self.assertEqual(self.emner("odegard stipend"), [])       # æ, ø og å er egne bokstaver, som i Brev
        self.assertEqual(self.emner("vedlegg:regning"), ["Faktura for strøm"])
        self.assertEqual(self.emner("fakt fra:kari"), ["Faktura for strøm"])
        self.assertEqual(self.emner('"for strøm"'), ["Faktura for strøm"])
        self.assertEqual(self.emner('"strøm for"'), [])
        self.assertEqual(self.emner("emne:lynvingen"), [])
        for rart in ('"', "* OR NEAR(", "fra:", "'; drop table sok;--", "a:b:c", "(((", "\0"):
            self.emner(rart)

    def test_samme_bokstavregel_som_i_brev(self):
        for inn, ut in json.loads((Path(__file__).parent / "tegn.json").read_text("utf-8")):
            self.assertEqual(indeks.normaliser(inn), ut)

    def test_vedlegg_av_og_paa(self):
        self.assertEqual(self.emner("lynvingen", vedlegg=False), [])
        self.assertEqual(self.emner("regning", vedlegg=False), ["Faktura for strøm"])       # filnavnet søkes det alltid i
        self.assertEqual(self.emner("vedlegg:lynvingen"), ["Faktura for strøm"])
        self.assertEqual(self.emner("vedlegg:lynvingen", vedlegg=False), [])

    def test_hvor_treffet_er(self):
        def forste(q):
            t = self.s.finn(q)["treff"][0]
            return t["iVedlegg"], t["utdrag"]
        self.assertEqual(forste("lynvingen"), ("regning.pdf", "Kontonummer Lynvingen AS"))
        self.assertEqual(forste("stipend faktura")[0], "søknad.docx")
        self.assertEqual(forste("søknad")[0], "søknad.docx")
        fil, stykke = forste("faktura prøve")
        self.assertIsNone(fil)
        self.assertIn("prøve", stykke)
        t = "a b c d e f g h Årsmøtet i dag"
        n = indeks.normaliser(t)
        self.assertEqual(indeks.utdrag(t, n, indeks.finn_ord(n, ["årsm"])), "e f g h Årsmøtet i dag")
        self.assertIsNone(indeks.finn_ord("nestleder", ["leder"]))
        self.assertEqual(indeks.finn_ord("a for-strøm", ["for", "strøm"]), 2)

    def test_uten_ord_flere_personer_dato_og_har_vedlegg(self):
        self.assertEqual(self.emner("faktura", ikke="kontonummer"), [])
        self.assertEqual(self.emner("faktura", ikke="kontonummer", vedlegg=False), ["Faktura for strøm"])
        self.assertEqual(self.emner("faktura", ikke='"strøm for" fra:ola'), ["Faktura for strøm"])
        self.assertEqual(self.emner("", ikke="faktura"), [])
        self.assertEqual(self.emner("faktura fra:kari fra:ola"), ["Faktura for strøm"])
        self.assertEqual(self.emner("faktura fra:per fra:ola"), [])
        dag = 1_700_000_000 + 60 * 86400
        self.assertEqual(self.emner("kari", etter=dag), ["Vinn en bil", "Faktura for strøm"])
        self.assertEqual(self.emner("kari", etter=dag, foer=dag + 1), ["Faktura for strøm"])
        self.assertNotIn("Faktura for strøm", self.emner("kari", foer=dag))
        self.assertEqual(self.emner("kari", har=True), ["Faktura for strøm"])

    def test_tiden_gaar_ut(self):
        r = self.s.finn("kari", tid=-1)
        self.assertTrue(r["ufullstendig"])
        self.assertFalse(self.s.finn("kari")["ufullstendig"])
        self.assertEqual(len(r["treff"]) + len(self.s.finn("kari", maks=200, for_rad=r["neste"])["treff"]), 28 - 1)

    def test_indeks_fra_en_eldre_utgave_brukes_ikke(self):
        self.s.lukk()
        db = sqlite3.connect(self.rot / "data/indeks.sqlite")
        db.execute("update info set verdi = replace(verdi, '/3', '/2') where id='kopi-id'")
        db.commit()
        db.close()
        with self.assertRaises(sqlite3.Error):
            indeks.Sok(self.rot / "data")
        self.kjor("indeks")
        self.s = indeks.Sok(self.rot / "data")
        self.assertEqual(self.emner("lynvingen"), ["Faktura for strøm"])

    def test_samme_epost_i_to_kontoer_er_ett_treff(self):
        t = [t for t in self.s.finn("prøve 3")["treff"] if t["messageId"] == "prove-3@example.com"]
        self.assertEqual(len(t), 1)
        self.assertEqual({s["konto"] for s in t[0]["steder"]}, {"sparhell", "gmail"})

    def test_blaing_nyeste_forst(self):
        a = self.s.finn("prøve", maks=10)
        b = self.s.finn("prøve", maks=100, for_rad=a["neste"])
        mid = [t["messageId"] for t in a["treff"] + b["treff"]]
        self.assertEqual(len(mid), len(set(mid)))
        self.assertEqual(len(mid), 27)
        d = [t["dato"] for t in a["treff"] + b["treff"]]
        self.assertEqual(d, sorted(d, reverse=True))
        self.assertIsNone(b["neste"])

    def test_tjenesten(self):
        n = "n" * 40
        for a in ("0.0.0.0", "192.168.1.5", "8.8.8.8"):
            self.skriv_oppsett(tjeneste={"adresse": a, "port": 0})
            with self.assertRaises(felles.Feil):
                tjeneste.lag(felles.Oppsett(self.rot / "oppsett.json"), n)
        self.skriv_oppsett(tjeneste={"port": 0})
        srv = ps.start(tjeneste.lag(felles.Oppsett(self.rot / "oppsett.json"), n))
        self.addCleanup(srv.server_close)
        self.addCleanup(srv.shutdown)

        def hent(sti, nokkel=n, metode="GET", data=None):
            r = urllib.request.Request(f"http://127.0.0.1:{srv.server_port}{sti}", data, method=metode, headers={"Authorization": "Bearer " + nokkel})
            try:
                with urllib.request.urlopen(r) as s:
                    return s.status, json.loads(s.read())
            except urllib.error.HTTPError as e:
                return e.code, None
        self.assertEqual((hent("/helse")[1]["antall"], hent("/helse")[1]["skal"]), (28, 28))
        self.assertEqual(hent("/sok?q=lynvingen")[1]["treff"][0]["messageId"], "prove-60@example.com")
        self.assertEqual(hent("/sok?q=x", "feil")[0], 401)
        self.assertEqual(hent("/sok?q=x&maks=tull")[0], 400)
        self.assertEqual(hent("/../oppsett.json")[0], 404)
        self.assertEqual(hent("/helse")[1]["utgave"], 2)

        def post(d, sti="/sok", **k):
            return hent(sti, metode="POST", data=d if isinstance(d, bytes) else json.dumps(d).encode(), **k)
        self.assertEqual(post({"q": "lynvingen", "maks": 200})[1]["treff"][0]["iVedlegg"], "regning.pdf")
        self.assertEqual(post({"q": "lynvingen", "vedlegg": 0})[1]["treff"], [])
        self.assertEqual(hent("/sok?q=lynvingen&vedlegg=0")[1]["treff"], [])
        self.assertEqual(post({"q": "lynvingen", "kontoer": "ola@example.com"})[1]["treff"][0]["konto"], "sparhell")
        self.assertEqual(post({"q": "lynvingen", "kontoer": "Ola@gmail.example"})[1]["treff"], [])
        self.assertEqual(len(post({"q": "lynvingen", "kontoer": "ola@gmail.example,annen@example.com"})[1]["treff"]), 1)
        self.assertEqual(post({"q": "x"}, nokkel="feil")[0], 401)
        t = post({"q": "lynvingen"})[1]["treff"][0]
        e = post({"nr": t["nr"]}, "/les")[1]
        self.assertEqual((e["messageId"], e["emne"], e["dato"], e["steder"]), (t["messageId"], t["emne"], t["dato"], t["steder"]))
        self.assertIn("lynvingen", next(v["tekst"] for v in e["vedlegg"] if v["navn"] == "regning.pdf").lower())
        self.assertEqual(post({"messageId": t["messageId"]}, "/les")[1], e)
        for d, kode in (({"nr": 999999}, 404), ({"messageId": "finnes-ikke"}, 404), ({}, 404), ({"nr": "tull"}, 400)):
            self.assertEqual(post(d, "/les")[0], kode, d)
        self.assertEqual(post({"nr": t["nr"]}, "/les", nokkel="feil")[0], 401)
        self.assertEqual(hent("/les?nr=1")[0], 404)
        for tull in (b"", b"[]", b"{", b'{"q":"x","maks":"tull"}', b'{"q":"x","etter":"inf"}', b'{"q":"' + b"x" * 9000 + b'"}'):
            self.assertEqual(post(tull)[0], 400, tull[:20])
        self.assertEqual(post({"q": "x"}, "/helse")[0], 404)
        for m in ("DELETE", "PUT"):
            self.assertEqual(hent("/sok?q=x", metode=m)[0], 501)

    def ny_epost(self, uid, nr, emne, **k):
        self.imap.mapper["INBOX"][uid] = ps.epost(nr, emne, **k)

    def med_vakt(self):
        """Kjører hent og svarer med det vakta fikk."""
        sendt = []
        self.skriv_oppsett(vakt={"adresse": "http://x", "offentligNokkel": "p"})
        Nokler(self.rot / "nokler").lagre("vakt", "v" * 43)
        with mock.patch("epostkopi.vakt._rpc", lambda v, n, d: sendt.append(d["p_status"]) or True):
            self.assertEqual(self.kjor("hent"), 0)
        self.s.lukk()
        self.s = indeks.Sok(self.rot / "data")
        return sendt[0]

    def test_halv_emoji_i_et_vedlegg_stopper_ikke_soket(self):
        self.ny_epost(21, 61, "Kvittering", vedlegg=[("halv.pdf", "application/pdf", b"x")])
        self.ny_epost(22, 62, "Kommer etter")
        with mock.patch.object(tekst.Vedleggsleser, "__call__", lambda *_: "Granskog \ud83d ferdig"):
            self.assertEqual({r["sokfeil"] for r in self.med_vakt()}, {0})
        self.assertEqual((self.emner("granskog ferdig"), self.emner('"kommer etter"')), (["Kvittering"], ["Kommer etter"]))

    def test_en_epost_som_ikke_kan_legges_inn_stopper_ikke_resten(self):
        self.ny_epost(21, 61, "Trollstigen")
        self.ny_epost(22, 62, "Kommer etter")
        ekte = indeks.les
        with mock.patch("epostkopi.indeks.les", lambda raa, l: ("\ud83d", []) if b"Trollstigen" in raa else ekte(raa, l)):
            self.assertEqual({r["sokfeil"] for r in self.med_vakt()}, {0})
        self.assertEqual((self.emner("trollstigen"), self.emner('"kommer etter"')), (["Trollstigen"], ["Kommer etter"]))
        self.assertIn("1 av dem bare med avsender og emne", (self.rot / "logg/logg.txt").read_text("utf-8"))

    def test_odelagt_indeks_bygges_paa_nytt(self):
        self.s.lukk()
        for f in (self.rot / "data").glob("indeks.sqlite-*"):
            f.unlink()
        (self.rot / "data/indeks.sqlite").write_bytes(b"tull" * 4000)
        self.assertEqual({r["sokfeil"] for r in self.med_vakt()}, {0})
        self.assertEqual(self.emner("lynvingen"), ["Faktura for strøm"])
        self.assertIn("Bygger den på nytt", (self.rot / "logg/logg.txt").read_text("utf-8"))

    def test_skade_bare_soket_merker_bygges_paa_nytt(self):
        self.s.lukk()
        db = sqlite3.connect(self.rot / "data/indeks.sqlite")
        self.assertEqual(db.execute("select count(*) from info where id='sjekket'").fetchone(), (1,))
        db.execute("update sok_data set block = zeroblob(length(block)) where id > 10")
        db.commit()
        db.close()
        self.kjor("indeks")         # kontrollert nettopp: ikke en gang til samme døgn
        self.assertNotIn("Bygger den på nytt", (self.rot / "logg/logg.txt").read_text("utf-8"))
        with mock.patch("epostkopi.indeks.SJEKK_HVER", 0):
            self.kjor("indeks")
        self.assertIn("Bygger den på nytt", (self.rot / "logg/logg.txt").read_text("utf-8"))
        self.s = indeks.Sok(self.rot / "data")
        self.addCleanup(self.s.lukk)
        self.assertEqual(self.emner("lynvingen"), ["Faktura for strøm"])

    def test_vakta_faar_vite_at_indeksen_feiler(self):
        with mock.patch("epostkopi.indeks._bygg", side_effect=RuntimeError):
            self.assertEqual([(r["kode"], r["sokfeil"]) for r in self.med_vakt()], [("ok", 1), ("ok", 1)])

    def test_indeksen_kan_bygges_paa_nytt(self):
        self.s.lukk()
        for f in (self.rot / "data").glob("indeks.sqlite*"):
            f.unlink()
        self.kjor("indeks")
        self.s = indeks.Sok(self.rot / "data")
        self.assertEqual(self.emner("lynvingen"), ["Faktura for strøm"])


class FalskTailscale:
    """Svarer som tailscale.exe på status, serve status og serve. Alt den blir bedt om, står i logg."""

    def __init__(self, tilstand="Running", https=True, tcp=None, web=None, funnel=None, virker=True):
        self.s = {"BackendState": tilstand, "Self": {"DNSName": "visning.tail1234.ts.net."}, "CertDomains": ["visning.tail1234.ts.net"] if https else None}
        self.d = {"TCP": tcp or {}, "Web": web or {}, "AllowFunnel": funnel or {}}
        self.logg, self.virker = [], virker

    def __call__(self, *valg, frist=30):
        self.logg.append(valg)
        if valg[0] == "status":
            return 0, json.dumps(self.s)
        if valg[:2] == ("serve", "status"):
            return 0, json.dumps(self.d)
        port = next(v for v in valg if v.startswith("--https=")).split("=")[1]
        if not self.virker:
            return 1, "Access denied: serve config denied"
        if valg[-1] == "off":
            del self.d["TCP"][port], self.d["Web"][f"visning.tail1234.ts.net:{port}"]
        else:
            self.d["TCP"][port] = {"HTTPS": True}
            self.d["Web"][f"visning.tail1234.ts.net:{port}"] = {"Handlers": {"/": {"Proxy": valg[-1]}}}
        return 0, ""


class Tailscale(unittest.TestCase):
    vert, nokkel = "visning.tail1234.ts.net", "N" * 43

    def med(self, f):
        p = mock.patch.object(tailnett, "kjor", f)
        p.start()
        self.addCleanup(p.stop)
        return f

    def test_neste_trinn_i_klartekst(self):
        for tilstand, hva in (("NeedsLogin", "Log in"), ("Stopped", "Connect"), ("NeedsMachineAuth", "Approve")):
            self.med(FalskTailscale(tilstand))
            with self.assertRaisesRegex(felles.Feil, "Neste: .*" + hva):
                tailnett.krev_tilkoblet(tailnett.status())
        with mock.patch.object(tailnett, "program", return_value=None), self.assertRaisesRegex(felles.Feil, "ikke installert"):
            EKTE_KJOR("status", "--json")

    def test_deler_bare_i_nettet_og_bare_en_gang(self):
        f = self.med(FalskTailscale())
        self.assertEqual(tailnett.del_tjenesten(self.vert, 8765), "https://" + self.vert)
        self.assertEqual(tailnett.del_tjenesten(self.vert, 8765), "https://" + self.vert)
        self.assertEqual([v for v in f.logg if v[:2] == ("serve", "--bg")], [("serve", "--bg", "--yes", "--https=443", "http://127.0.0.1:8765")])
        self.assertFalse([v for v in f.logg if "funnel" in " ".join(v)])
        tailnett.slutt_aa_dele(8765)
        self.assertEqual(f.d["Web"], {})

    def test_roerer_ikke_andres_deling(self):
        annet = {self.vert + ":443": {"Handlers": {"/": {"Proxy": "http://127.0.0.1:3000"}}}}
        f = self.med(FalskTailscale(tcp={"443": {"HTTPS": True}}, web=dict(annet)))
        self.assertEqual(tailnett.del_tjenesten(self.vert, 8765), f"https://{self.vert}:8443")
        tailnett.slutt_aa_dele(8765)
        self.assertEqual(f.d["Web"], annet)

    def test_aldri_mot_internett(self):
        f = self.med(FalskTailscale(funnel={self.vert + ":443": True}))
        with self.assertRaisesRegex(felles.Feil, "internett"):
            tailnett.del_tjenesten(self.vert, 8765)
        self.assertFalse([v for v in f.logg if "--bg" in v], "deler ikke før det er stoppet")
        self.med(FalskTailscale(virker=False))
        with self.assertRaisesRegex(felles.Feil, "lot ikke"):
            tailnett.del_tjenesten(self.vert, 8765)

    def test_venter_til_https_er_slaatt_paa(self):
        f = self.med(FalskTailscale(https=False))

        def slaa_paa(_):
            f.s["CertDomains"] = [self.vert]
        with mock.patch.object(tailnett.time, "sleep", slaa_paa), mock.patch("webbrowser.open"), mock.patch("builtins.print") as ut:
            tailnett.vent_paa_https()
        self.assertIn("Enable HTTPS", str(ut.call_args_list))

    def test_koden(self):
        t = tailnett.innhold("https://" + self.vert, self.nokkel)
        self.assertEqual(json.loads(t), {"epostkopi": 1, "adresse": "https://" + self.vert, "nokkel": self.nokkel})
        linjer = tailnett.tegn(t)
        self.assertLessEqual(len(linjer), 26, "får plass i et vanlig PowerShell-vindu på 30 linjer")
        self.assertEqual(len({len(l) for l in linjer}), 1)
        self.assertNotIn(self.nokkel, "".join(linjer))
        for a in ("http://visning.tail1234.ts.net", "https://ts.net", "https://evil.com/x.ts.net", "https://a@b.ts.net", "https://a.b.ts.net.evil.com"):
            with self.assertRaises(felles.Feil):
                tailnett.innhold(a, self.nokkel)


EKTE_KJOR = tailnett.kjor


class Vakta(Grunn):
    def test_bare_tall_og_koder(self):
        sendt = []
        self.skriv_oppsett(vakt={"adresse": "http://x", "offentligNokkel": "p"})
        with mock.patch("epostkopi.vakt._rpc", lambda v, n, d: sendt.append((n, d)) or True):
            self.kjor("koble-vakt")
            self.kjor("hent")
        self.assertEqual([n for n, _ in sendt], ["epostkopi_registrer", "epostkopi_meld"])
        for r in sendt[1][1]["p_status"]:
            self.assertLessEqual(set(r), set(vakt.FELT))
            self.assertTrue(all(isinstance(v, int) for k, v in r.items() if k not in ("konto", "kode")))
        self.assertEqual(sendt[1][1]["p_status"][1], {"konto": "gmail", "kode": "ok", "server": 22, "kopi": 22, "mangler": 0, "nye": 22, "skadet": 0, "sokfeil": 0})


class Vedlegg(unittest.TestCase):
    def test_tidsgrensen(self):
        l = tekst.Vedleggsleser()
        self.addCleanup(l.lukk)
        with mock.patch("epostkopi.tekst.TIDSGRENSE", 0.001):
            l("pdf", pdf("x"))
        self.assertIn("Hei der", l("pdf", pdf("Hei der")))      # en ny prosess tar over

    def test_html(self):
        self.assertEqual(tekst._luft(tekst.fra_html("<head><title>x</title></head><style>a{}</style><p>Hei</p><p>du &aelig;</p>")), "Hei du æ")


if __name__ == "__main__":
    unittest.main()
