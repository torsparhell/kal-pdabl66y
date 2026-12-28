"""Meldingskopien mot en falsk Beeper. Bare oppdiktede meldinger."""
import csv
import json
import os
import re
import shutil
import sqlite3
import subprocess
import tempfile
import unittest
import urllib.error
import urllib.request
from pathlib import Path
from unittest import mock

from epostkopi import beeper, felles, hemmelig, meldinger, tjeneste, vakt
from epostkopi.__main__ import main
from epostkopi.hemmelig import Nokler
from tester import falskbeeper as fb
from tester import proveserver as ps

A, B, C, D = (f"!{x}:beeper.local" for x in "abcd")


class Grunn(unittest.TestCase):
    def setUp(self):
        self.rot = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.rot, ignore_errors=True)
        self.b = self.ny_beeper(fb.standard())
        self.skriv_oppsett()
        Nokler(self.rot / "nokler").lagre("beeper-visning", "lesenokkel")
        self.sov = []
        for navn, ny in (("epostkopi.beeper.time.sleep", self.sov.append), ("epostkopi.felles.lav_prioritet", lambda: None)):
            p = mock.patch(navn, ny)
            p.start()
            self.addCleanup(p.stop)

    def ny_beeper(self, b):
        ps.start(b)
        self.addCleanup(b.server_close)
        self.addCleanup(b.shutdown)
        return b

    def skriv_oppsett(self, **ekstra):
        self.oppsett = {"minsteLedigGB": 0, "nyeKontoer": False, "tjeneste": {"port": 0}, "kontoer": [], "meldinger": {
            "kilder": [{"navn": "visning", "adresse": f"http://127.0.0.1:{self.b.server_port}"}]}, **ekstra}
        (self.rot / "oppsett.json").write_text(json.dumps(self.oppsett), "utf-8")

    def kjor(self, *a):
        return main(["--oppsett", str(self.rot / "oppsett.json"), *(a or ("meldinger",))])

    def db(self, sql, *a):
        db = sqlite3.connect(self.rot / "data/meldinger/meldinger.sqlite")
        try:
            return db.execute(sql, a).fetchall()
        finally:
            db.close()

    def endre(self, sql, *a):
        db = sqlite3.connect(self.rot / "data/meldinger/meldinger.sqlite")
        db.execute(sql, a)
        db.commit()
        db.close()

    def tilstand(self, cid):
        return self.db("select tilstand from samtale where chat_id=?", cid)[0][0]

    def antall(self, cid):
        return self.db("select count(*) from melding m join samtale s on s.id=m.samtale where chat_id=? and slettet is null", cid)[0][0]

    def finn(self, q, **k):
        s = meldinger.MeldingsSok(self.rot / "data")
        try:
            return s.finn(q, **k)
        finally:
            s.lukk()

    def tekster(self, q, **k):
        return [t["utdrag"] for t in self.finn(q, **k)["treff"]]

    def alt_paa_disk(self):
        return b"".join(f.read_bytes() for f in (self.rot / "data").rglob("*") if f.is_file()) + b"".join(f.read_bytes() for f in (self.rot / "logg").glob("*.txt"))

    def igjen(self):
        """Neste døgn: alt skal ses gjennom på nytt."""
        self.endre("update samtale set neste_full=0, sett_om=0")
        self.endre("delete from info where id like 'liste/%'")
        self.assertEqual(self.kjor(), 0)


class Henting(Grunn):
    def test_hele_historikken_og_bare_lesing(self):
        self.assertEqual(self.kjor(), 0)
        self.assertEqual([self.antall(c) for c in (A, B, C, D)], [25, 14, 0, 10])
        self.assertEqual([self.tilstand(c) for c in (A, B, C, D)], ["bunn", "bunn", "forsvinner", "stoppet"])
        self.assertEqual({k.split(" ")[0] for k in self.b.logg}, {"GET"})
        for k in self.b.logg:
            self.assertRegex(k, r"^GET /v1/(info|chats(/search|/[^/?]+(/messages(/[^/?]+)?)?)?)(\?|$)")
        self.assertFalse([k for k in self.b.logg if "%21c" in k and "/messages" in k], "leser ikke meldinger som skal forsvinne")
        self.assertFalse([k for k in self.b.logg if "%21e" in k], "samlesamtaler hoppes over")
        logg = (self.rot / "logg/logg.txt").read_text("utf-8")
        for privat in ("Kari", "Prøve", "Turgruppa", "middag", "lesenokkel", "beeper.local"):
            self.assertNotIn(privat, logg)
        self.assertGreater(max(self.sov), 2.7, "lange pauser mot nettverk som må spørre mobilen")

    def test_filene_kan_leses_uten_programmet(self):
        self.kjor()
        with open(self.rot / "data/meldinger/oversikt.csv", encoding="utf-8-sig") as f:
            rader = {r["Samtale"]: r for r in csv.DictReader(f, delimiter=";")}
        self.assertEqual(rader["Gammel Prøve"]["Hvor langt tilbake"], "Beeper sier det finnes mer, men gir det ikke")
        self.assertEqual(rader["Hemmelig Prøve"]["Meldinger"], "0")
        linjer = [json.loads(l) for f in sorted((self.rot / "data/meldinger" / rader["Kari Prøve"]["Mappe"]).glob("*.jsonl")) for l in f.read_text("utf-8").splitlines()]
        self.assertEqual(len(linjer), 25)
        self.assertEqual(linjer[-1]["tekst"], "Ja, gjerne")
        self.assertTrue(linjer[-1]["fraMeg"])
        self.assertEqual([l["tid"] for l in linjer], sorted(l["tid"] for l in linjer))
        for f in (self.rot / "data/meldinger").rglob("*.jsonl"):
            self.assertRegex(f.relative_to(self.rot / "data/meldinger").as_posix(), r"^visning/[a-z]+-[0-9a-f]{12}/\d{4}\.jsonl$")

    def test_etterpaa_bare_nytt(self):
        self.kjor()
        self.b.logg.clear()
        self.assertEqual(self.kjor(), 0)
        self.assertFalse([k for k in self.b.logg if "/messages" in k])
        self.b.poster[A] += [fb.m(100 + i, f"Splitter ny {i}", fb.NAA + i) for i in range(12)]
        self.b.aktiv(A)
        self.b.logg.clear()
        self.kjor()
        self.assertEqual(self.antall(A), 37)
        self.assertEqual(len([k for k in self.b.logg if "/messages" in k]), 3)
        self.assertEqual(len(self.tekster("splitter")), 12)

    def test_brudd_midt_i_fortsetter_der_den_slapp(self):
        ekte, n = beeper.Beeper.meldinger, [0]

        def brudd(b, *a):
            n[0] += 1
            if n[0] == 4:
                raise KeyboardInterrupt
            return ekte(b, *a)
        with mock.patch.object(beeper.Beeper, "meldinger", brudd):
            self.assertEqual(self.kjor(), 130)
        self.assertEqual((self.antall(A), self.tilstand(A)), (15, "pagar"))
        self.b.logg.clear()
        self.assertEqual(self.kjor(), 0)
        self.assertEqual(self.antall(A), 25)
        self.assertIn("cursor=15", [k for k in self.b.logg if "/messages" in k][0])

    def test_lagret_plass_som_ikke_gjelder_lenger(self):
        self.kjor()
        self.endre("update samtale set neste_full=0, plass='10', tilstand='pagar' where chat_id=?", A)
        self.b.ukjent_plass = True
        self.assertEqual(self.kjor(), 0)
        self.assertEqual((self.antall(A), self.tilstand(A)), (25, "bunn"))

    def test_mer_historikk_senere(self):
        self.kjor()
        self.b.stopp_ved.clear()
        self.igjen()
        self.assertEqual((self.antall(D), self.tilstand(D)), (30, "bunn"))

    def test_dagsgrensen(self):
        self.oppsett["meldinger"]["forsiktigSiderPerDogn"] = 2
        self.skriv_oppsett(meldinger=self.oppsett["meldinger"])
        self.assertEqual(self.kjor(), 0)
        self.assertEqual((self.tilstand(A), self.tilstand(B), self.tilstand(D)), ("bunn", "bunn", "venter"))

    def test_grenser_og_feil(self):
        self.b.feil = [429, 503]
        self.assertEqual(self.kjor(), 0)
        for hva, kode in (({"token": "ny"}, "logg-inn"), ({"token": "lesenokkel", "versjon": "4.1.294"}, "gammel-beeper"), ({"versjon": ""}, "gammel-beeper")):
            for k, v in hva.items():
                setattr(self.b, k, v)
            self.assertEqual(self.kjor(), 1)
            self.assertIn(f"Meldinger: {kode}.", (self.rot / "logg/logg.txt").read_text("utf-8").splitlines()[-1])
        self.b.shutdown()
        self.b.server_close()
        self.assertEqual(self.kjor(), 1)
        self.assertIn("Meldinger: beeper-av.", (self.rot / "logg/logg.txt").read_text("utf-8").splitlines()[-1])
        self.assertEqual(self.antall(A), 25, "kopien står")

    def test_en_samtale_med_feil_stopper_ikke_de_andre(self):
        self.b.feil_i[A] = 500       # A har nyest aktivitet og tas først
        self.kjor()
        self.assertEqual([self.antall(c) for c in (A, B, D)], [0, 14, 10])
        self.b.logg.clear()
        self.kjor()
        self.assertFalse([k for k in self.b.logg if "%21a" in k and "/messages" in k], "ventes med, ikke prøvd hvert kvarter")
        self.b.feil_i.clear()
        self.endre("update samtale set neste_full=0 where feil>0")
        self.assertEqual(self.kjor(), 0)
        self.assertEqual((self.antall(A), self.db("select count(*) from samtale where feil>0")), (25, [(0,)]))

    def test_feil_i_det_nye_tas_igjen(self):
        self.kjor()
        self.b.feil_i[A] = 500
        for c in (A, B):
            self.b.poster[c].append(fb.m(300, "Kremtopp", fb.NAA + 20))
            self.b.aktiv(c)
        self.kjor()
        self.assertEqual(len(self.tekster("kremtopp")), 1)
        self.b.feil_i.clear()
        self.endre("update samtale set neste_full=0 where feil>0")
        self.kjor()
        self.assertEqual(len(self.tekster("kremtopp")), 2)

    def test_mange_feil_paa_rad_er_beeper_selv(self):
        for i in range(8):
            self.b.ny(f"!x{i}", f"X{i}", "Signal", [fb.m(1, "Hei", fb.NAA + i)])
            self.b.feil_i[f"!x{i}"] = 500
        self.assertEqual(self.kjor(), 1)
        self.assertIn("Meldinger: server.", (self.rot / "logg/logg.txt").read_text("utf-8").splitlines()[-1])
        self.assertEqual(self.db("select count(*) from samtale where feil>0"), [(3,)])
        for _ in range(3):
            self.kjor()
        self.assertEqual((self.antall(A), self.antall(B)), (25, 14), "kommer seg forbi dem likevel")

    def test_halv_emoji(self):
        self.b.poster[A][-1] |= {"text": "Ja \ud83d gjerne", "links": [{"title": "Fjelltur \ud83d", "url": "https://example.com/a"}]}
        self.b.samtaler[A]["title"] = "Kari \udc00"
        self.assertEqual(self.kjor(), 0)
        self.assertEqual([self.antall(c) for c in (A, B, D)], [25, 14, 10])
        self.assertEqual(self.tekster("fjelltur"), ["Ja \ufffd gjerne"])

    def test_kopi_fra_foer_1_4_1(self):
        self.kjor()
        self.endre("alter table samtale drop column feil")
        self.endre("alter table samtale drop column lest_til")
        s = meldinger.MeldingsSok(self.rot / "data")
        self.assertEqual(s.helse()["utsatt"], 0)
        s.lukk()
        self.assertEqual(self.kjor(), 0)
        self.assertEqual(self.db("select count(*) from samtale where feil=0"), [(4,)])

    def test_stopper_hvis_lesing_merker_som_lest(self):
        for c in (A, B):
            self.b.samtaler[c]["unreadCount"] = 3
        self.b.merker_lest = True
        self.assertEqual(self.kjor(), 1)
        self.assertIn("Meldinger: lest.", (self.rot / "logg/logg.txt").read_text("utf-8"))
        self.b.logg.clear()
        self.assertEqual(self.kjor(), 1)
        self.assertEqual(self.b.logg, [], "leser ingenting før Claude har sett på det")
        self.b.merker_lest = False
        self.kjor("meldinger-fortsett")
        self.assertEqual(self.kjor(), 0)

    def test_mac_som_er_av_er_ikke_en_feil(self):
        mac = self.ny_beeper(fb.Beeper(token="macnokkel"))
        mac.ny("imsg", "Mamma Prøve", "iMessage", [fb.m(1, "Hei fra telefonen", fb.NAA - 500)])
        mac.ny("dobbelt", "Kari Prøve", "Signal", [fb.m(1, "Skal ikke inn herfra", fb.NAA - 500)])
        Nokler(self.rot / "nokler").lagre("beeper-mac", "macnokkel")
        kilder = self.oppsett["meldinger"]["kilder"] + [{"navn": "mac", "adresse": f"http://127.0.0.1:{mac.server_port}", "bareNettverk": ["imessage"], "valgfri": True}]
        self.skriv_oppsett(meldinger={"kilder": kilder})
        self.assertEqual(self.kjor(), 0)
        self.assertEqual(self.finn("telefonen")["treff"][0]["samtale"]["kilde"], "mac")
        self.assertEqual(self.tekster("herfra"), [])
        sendt = []
        self.skriv_oppsett(meldinger={"kilder": kilder}, vakt={"adresse": "http://x", "offentligNokkel": "p"})
        Nokler(self.rot / "nokler").lagre("vakt", "v" * 43)

        def macfeil():
            with mock.patch("epostkopi.vakt._rpc", lambda v, n, d: sendt.append(d["p_status"]) or True):
                self.assertEqual(self.kjor(), 0, "den på PC-en går som før")
            return sendt[-1]["kode"], sendt[-1]["macfeil"]
        self.assertEqual(macfeil(), ("ok", 0))
        mac.token = "byttet"
        self.assertEqual(macfeil(), ("ok", 1))
        mac.token = "macnokkel"
        self.assertEqual(macfeil(), ("ok", 0))
        mac.shutdown()
        mac.server_close()
        self.assertEqual(macfeil(), ("ok", 0))
        self.endre("update info set verdi=verdi-15*86400000 where id='nytt/mac'")
        self.assertEqual(macfeil(), ("ok", 3))

    def test_kopi_som_ikke_kan_aapnes_logges(self):
        self.kjor()
        with mock.patch.object(meldinger.Meldinger, "_apne", side_effect=sqlite3.OperationalError("unable to open database file")):
            self.assertEqual(self.kjor(), 1)
        self.assertIn("fikk ikke åpnet kopien", (self.rot / "logg/logg.txt").read_text("utf-8"))


class Redning(Grunn):
    """Databasen forsvinner eller blir ødelagt. Ingenting av det som alt er med, skal bli borte (kontrollrunden 26.12.2026)."""

    def setUp(self):
        super().setUp()
        self.mappe = self.rot / "data/meldinger"
        self.assertEqual(self.kjor(), 0)
        self.foer = self.linjer()
        self.b.poster[A] = self.b.poster[A][-3:]        # Beeper har mistet nesten hele historikken i mellomtiden

    def linjer(self):
        return sorted(l for f in self.mappe.rglob("*.jsonl") for l in f.read_text("utf-8").splitlines())

    def slett_databasen(self, reserven_ogsaa):
        for f in self.mappe.glob("meldinger.sqlite*"):
            f.unlink()
        if reserven_ogsaa:
            (self.mappe / "meldinger-forrige.sqlite").unlink()

    def test_borte_uten_reserve_leses_inn_fra_tekstfilene(self):
        self.slett_databasen(True)
        self.assertEqual(self.kjor(), 0)
        self.assertEqual(len(self.linjer()), len(self.foer), "tekstfilene skal ikke bli kortere")
        self.assertEqual([json.loads(l).get("tekst") for l in self.linjer()], [json.loads(l).get("tekst") for l in self.foer])
        self.assertEqual(self.antall(A), 25)
        self.assertEqual(len(self.tekster("nummer 7")), 2, "det som bare finnes i filene, kan søkes i igjen")
        self.assertIn("laget på nytt", (self.rot / "logg/logg.txt").read_text("utf-8"))
        self.igjen()
        self.assertEqual((self.antall(A), len(self.linjer())), (25, len(self.foer)), "og blir ikke doblet neste gang")

    def test_borte_med_reserve(self):
        self.slett_databasen(False)
        self.assertEqual(self.kjor(), 0)
        self.assertEqual((self.antall(A), self.tilstand(A), self.linjer()), (25, "bunn", self.foer))

    def test_odelagt_legges_til_side(self):
        for reserven_ogsaa in (False, True):
            self.slett_databasen(False)
            (self.mappe / "meldinger.sqlite").write_bytes(b"tull" * 5000)
            if reserven_ogsaa:
                (self.mappe / "meldinger-forrige.sqlite").write_bytes(b"tull" * 5000)
            self.assertEqual(self.kjor(), 0)
            self.assertEqual((self.antall(A), len(self.linjer())), (25, len(self.foer)))
        self.assertGreaterEqual(len(list(self.mappe.glob("meldinger-odelagt-*"))), 3)

    def test_reserven_er_eldre_enn_tekstfilene(self):
        reserve = (self.mappe / "meldinger-forrige.sqlite").read_bytes()
        self.b.poster[B].append(fb.m(40, "Kom etter reserven", fb.NAA - 600, "Per Prøve"))
        self.b.aktiv(B)
        self.igjen()
        foer = self.linjer()
        self.assertIn("Kom etter reserven", "".join(foer))
        self.b.poster[B] = self.b.poster[B][:3]          # og så mister Beeper den
        self.slett_databasen(False)
        (self.mappe / "meldinger-forrige.sqlite").write_bytes(reserve)
        self.assertEqual(self.kjor(), 0)
        self.assertEqual(self.linjer(), foer)
        self.assertEqual(self.tekster("reserven"), ["Kom etter reserven"])

    def test_slettet_av_avsenderen_kommer_ikke_tilbake(self):
        self.b.poster[A][-2] |= {"isDeleted": True}      # «middag»
        self.igjen()
        self.assertNotIn(b"middag", self.alt_paa_disk(), "heller ikke i reserven")
        self.slett_databasen(False)
        self.assertEqual(self.kjor(), 0)
        self.assertNotIn(b"middag", self.alt_paa_disk())
        self.assertEqual(self.antall(A), 24)

    def test_reserve_som_ikke_lar_seg_skrive_meldes(self):
        sendt = []
        self.skriv_oppsett(vakt={"adresse": "http://x", "offentligNokkel": "p"})
        Nokler(self.rot / "nokler").lagre("vakt", "v" * 43)
        self.endre("delete from info where id like 'meldt%'")
        os.utime(self.mappe / "meldinger-forrige.sqlite", (fb.NAA - 2 * fb.DAG,) * 2)
        (self.mappe / "meldinger-forrige.ny").mkdir()      # står i veien, så reserven ikke lar seg skrive
        with mock.patch("epostkopi.vakt._rpc", lambda v, n, d: sendt.append(d["p_status"]) or True):
            self.assertEqual(self.kjor(), 1)
        self.assertEqual(sendt[-1]["kode"], "disk")
        self.assertIn("reserven", (self.rot / "logg/logg.txt").read_text("utf-8"))


class Forsvinner(Grunn):
    def test_slettet_av_avsenderen(self):
        self.kjor()
        self.b.poster[A][5] |= {"isDeleted": True, "text": None}       # gammel, merket som slettet
        self.b.poster[A] = [p for p in self.b.poster[A] if p["id"] != "10"]     # borte uten merke: Beeper har mistet den
        self.b.poster[A][-2] |= {"isDeleted": True}
        self.igjen()
        self.assertEqual(self.antall(A), 23)
        self.assertEqual(self.tekster("middag"), [])
        alt = self.alt_paa_disk()
        for ord_ in ("nummer 6\"", "middag"):
            self.assertNotIn(ord_.encode(), alt, ord_)
        self.assertIn(b"nummer 10\"", alt)
        self.igjen()
        self.assertEqual(self.antall(A), 23, "kommer ikke tilbake")

    def test_smaa_hull_i_beeper_fjerner_ingenting(self):
        self.kjor()
        alle = self.b.poster[A]
        self.b.poster[A] = alle[:8] + alle[16:]
        self.igjen()
        self.assertEqual(self.antall(A), 25)
        self.b.poster[A] = alle
        self.igjen()
        self.assertEqual(self.antall(A), 25)

    def test_beeper_nummererer_forfra(self):
        """Installert på nytt: de samme ID-ene er andre meldinger. De gamle skal stå."""
        self.kjor()
        self.b.poster[A] = [fb.m(i, f"Nyinstallert {i}", fb.NAA + i * 60) for i in range(1, 12)] + [fb.m(12, None, fb.NAA + 900, isDeleted=True)]
        self.b.aktiv(A)
        self.igjen()
        self.assertEqual((len(self.tekster("prøvemelding", maks=200)), len(self.tekster("nyinstallert"))), (23, 11))
        self.igjen()
        self.assertEqual(self.antall(A), 25 + 11)

    def test_sene_meldinger(self):
        """Beeper var ikke ferdig med å hente da kopien gikk: meldingen har et tidspunkt fra før forrige runde."""
        self.kjor()
        self.b.poster[B].append(fb.m(400, "Forsinket hilsen", fb.NAA - 3000))
        self.b.aktiv(B)
        self.endre("update info set verdi=verdi-90000000 where id like 'liste/%'")
        self.kjor()
        self.assertEqual(self.tekster("forsinket"), ["Forsinket hilsen"])
        # PC-en har vært av i seks dager. Det nyeste kommer først, resten en stund etter
        self.endre("update info set verdi=verdi-6*86400000 where id like 'nytt/%' or id like 'liste/%'")
        self.b.poster[B].append(fb.m(500, "Nyest", fb.NAA - 60))
        self.b.aktiv(B)
        self.kjor()
        self.b.poster[B].append(fb.m(450, "Midt i ferien", fb.NAA - 5 * fb.DAG))
        self.endre("update samtale set sett_om=0")
        self.endre("update info set verdi=verdi-90000000 where id like 'liste/%'")
        self.kjor()
        self.assertEqual(self.tekster("ferien"), ["Midt i ferien"])

    def test_pauser_vokser_ikke(self):
        """MacBooken er av hver natt: det skal ikke leses lenger tilbake for hver dag."""
        lager = meldinger.Meldinger(self.rot / "data")
        self.addCleanup(lager.lukk)
        k = beeper.Kilde(mock.Mock(meldinger={}), {"navn": "mac"}, lager, None, print)
        d = meldinger.DOGN
        for dag in range(1, 40):
            fra = k._hull(dag * d, dag * d - d * 2 // 3)
            self.assertEqual(k._hull(dag * d, dag * d - d * 2 // 3), fra, "nytt forsøk etter feil teller ikke dobbelt")
        self.assertEqual(fra, 36 * d - d * 2 // 3)
        self.assertEqual(k._hull(50 * d, 50 * d - 1000), 50 * d)

    def test_historikk_som_forsvinner_hos_beeper_blir_liggende(self):
        self.kjor()
        self.b.poster[A] = [self.b.poster[A][0], *self.b.poster[A][-3:]]
        self.igjen()
        self.assertEqual(self.antall(A), 25)
        del self.b.samtaler[A]
        self.igjen()
        self.assertEqual((self.antall(A), self.tilstand(A)), (25, "borte"))

    def test_slaas_paa_etterpaa(self):
        self.kjor()
        self.endre("update samtale set av_sist=? where chat_id=?", (fb.NAA - 3000) * 1000, A)
        self.b.samtaler[A]["messageExpirySeconds"] = 3600
        self.b.poster[A].append(fb.m(200, "dette skal brenne", fb.NAA + 5))
        self.b.aktiv(A)
        self.kjor()
        self.assertEqual(self.tekster("brenne"), [])
        self.assertEqual(self.tekster("gjerne"), [], "kom etter at det sist sikkert var av")
        self.assertEqual(self.tekster("middag"), ["Skal vi spise middag på tirsdag?"], "fra før det ble slått på")
        self.assertNotIn(b"brenne", self.alt_paa_disk())

    def test_slaas_av_igjen(self):
        self.kjor()
        self.b.samtaler[C]["messageExpirySeconds"] = 0
        self.b.poster[C].append(fb.m(50, "varig ord", fb.NAA + 7200))
        self.b.aktiv(C)
        self.igjen()
        self.assertEqual(self.tekster("ord"), ["varig ord"])
        self.assertNotIn(b"forsvinnende ord", self.alt_paa_disk())

    def test_redigert(self):
        self.kjor()
        self.b.poster[A][-2] |= {"text": "Skal vi spise frokost?", "editedTimestamp": fb.iso(fb.NAA)}
        self.b.aktiv(A, fb.NAA + 50)
        self.kjor()
        self.assertEqual(self.tekster("middag"), [])
        self.assertTrue(self.finn("frokost")["treff"][0]["redigert"])


class Soket(Grunn):
    def setUp(self):
        super().setUp()
        self.b.poster[A] += [fb.m(40, "Hei <strong>verden</strong><br>på nytt", fb.NAA - 100), fb.m(41, "a < b og c > d", fb.NAA - 90),
                             fb.m(42, "😀", fb.NAA - 80, type="REACTION"), fb.m(43, "skjult", fb.NAA - 80, isHidden=True),
                             fb.m(44, "Kari endret navnet", fb.NAA - 80, type="NOTICE"), fb.m(45, "underveis", fb.NAA - 70, sendStatus={"status": "PENDING", "timestamp": ""})]
        self.kjor()

    def test_treff(self):
        r = self.finn("midd tirs")["treff"][0]
        self.assertEqual({k: r[k] for k in ("meldingId", "fra", "fraMeg", "utdrag", "iVedlegg", "vedlegg")},
                         {"meldingId": "30", "fra": "Kari Prøve", "fraMeg": False, "utdrag": "Skal vi spise middag på tirsdag?", "iVedlegg": None, "vedlegg": []})
        self.assertEqual({k: r["samtale"][k] for k in ("navn", "nettverk", "gruppe", "chatId")}, {"navn": "Kari Prøve", "nettverk": "Signal", "gruppe": False, "chatId": A})
        self.assertEqual(self.finn("kjøreplan")["treff"][0]["iVedlegg"], "kjøreplan.pdf")
        self.assertEqual(self.finn("hyttetur")["treff"][0]["utdrag"], "Se her")
        self.assertEqual(len(self.tekster("åsen")), 12)
        self.assertEqual(self.tekster("asen"), [], "æ, ø og å er egne bokstaver, som i e-posten")
        self.assertEqual(self.tekster('"verden på"'), ["Hei verden på nytt"])
        self.assertEqual(self.tekster("og"), ["a < b og c > d"])
        for borte in ("strong", "skjult", "endret", "underveis", "forsvinnende"):
            self.assertEqual(self.tekster(borte), [], borte)
        for rart in ('"', "* OR NEAR(", "fra:", "'; drop table sok;--", "a:b:c", "(((", "\0", "i:"):
            self.finn(rart)

    def test_navn_gir_samtalen_ikke_alle_meldingene(self):
        r = self.finn("kari")
        self.assertEqual(r["treff"], [])
        self.assertEqual([(s["navn"], s["antall"], s["tilstand"]) for s in r["samtaler"]], [("Kari Prøve", 28, "bunn")])
        self.assertEqual(self.tekster("kari gjerne"), ["Ja, gjerne"], "navnet på samtalen teller når noe i meldingen også passer")
        self.assertEqual(self.tekster("turgruppa fra:kari her"), ["Se her"])
        self.assertEqual(self.tekster("i:turgruppa her"), ["Se her"])
        self.assertEqual(self.tekster("fra:meg"), ["Ja, gjerne"])
        self.assertEqual(self.tekster("fra:meg middag"), [])
        self.b.samtaler[A]["title"] = "Nytt Navn"
        self.igjen()
        self.assertEqual((self.tekster("nytt gjerne"), self.tekster("kari gjerne")), (["Ja, gjerne"], []))

    def test_siler_og_sider(self):
        self.assertEqual(len(self.tekster("nummer", nettverk="whatsapp")), 12)
        self.assertEqual(len(self.tekster("nummer", nettverk="Signal,WhatsApp", maks=200)), 35)
        self.assertEqual(self.tekster("nummer", ikke="tur prøvemelding"), [])
        self.assertEqual(len(self.tekster("nummer", etter=fb.NAA - 60 * fb.DAG)), 23)
        self.assertEqual(self.tekster("her", har=True), ["Se her"])
        sid = self.finn("middag")["treff"][0]["samtale"]["id"]
        self.assertEqual(len(self.tekster("nummer", samtale=sid)), 23)
        a = self.finn("nummer", maks=20)
        b = self.finn("nummer", maks=20, for_rad=a["neste"])
        d = [t["dato"] for t in a["treff"] + b["treff"]]
        self.assertEqual((len(d), d, b["neste"]), (35, sorted(d, reverse=True), None))
        self.assertTrue(self.finn("nummer", tid=-1)["ufullstendig"])

    def test_tjenesten_og_epostsoket_er_adskilt(self):
        n = "n" * 40
        srv = ps.start(tjeneste.lag(felles.Oppsett(self.rot / "oppsett.json"), n))
        self.addCleanup(srv.server_close)
        self.addCleanup(srv.shutdown)

        def hent(sti, data=None, nokkel=n):
            r = urllib.request.Request(f"http://127.0.0.1:{srv.server_port}{sti}", json.dumps(data).encode() if data else None, headers={"Authorization": "Bearer " + nokkel})
            try:
                with urllib.request.urlopen(r) as s:
                    return s.status, json.loads(s.read())
            except urllib.error.HTTPError as e:
                return e.code, None
        h = hent("/meldinger/helse")[1]
        self.assertEqual((h["samtaler"], h["bunn"], h["stoppet"], h["forsvinner"], h["venter"]), (4, 2, 1, 1, 0))
        self.assertEqual({x["nettverk"]: x["meldinger"] for x in h["nettverk"]}, {"Signal": 28, "WhatsApp": 14, "Facebook": 10})
        t = hent("/meldinger/sok", {"q": "middag"})[1]["treff"][0]
        s = hent("/meldinger/samtale", {"samtale": t["samtale"]["id"], "rundt": t["id"], "maks": 6})[1]
        self.assertEqual([x["meldingId"] for x in s["meldinger"]], ["21", "22", "23", "30", "31", "40", "41"])
        self.assertEqual((s["eldre"], s["nyere"]), (True, True))
        e = hent("/meldinger/samtale", {"samtale": t["samtale"]["id"], "for": s["meldinger"][0]["id"], "maks": 200})[1]
        self.assertEqual((len(e["meldinger"]), e["eldre"], e["nyere"]), (20, False, True))
        y = hent("/meldinger/samtale", {"samtale": t["samtale"]["id"], "etterMelding": s["meldinger"][-1]["id"]})[1]
        self.assertEqual(([x["type"] for x in y["meldinger"][0]["vedlegg"]], y["eldre"], y["nyere"]), ([], True, False))
        self.assertEqual([hent("/meldinger/sok", {"q": "x"}, "feil")[0], hent("/meldinger/samtale", {"samtale": 999})[0], hent("/meldinger/tull")[0],
                          hent("/meldinger/sok", {"q": "x", "maks": "tull"})[0], hent("/meldinger/samtale", {"samtale": "1", "for": "tull"})[0]], [401, 404, 404, 400, 400])
        self.assertEqual(hent("/sok?q=middag")[0], 503, "ingen e-post her, og meldingene dukker ikke opp i stedet")


class Nokkel(Grunn):
    def test_klienten_kan_bare_lese(self):
        b = beeper.Beeper(f"http://127.0.0.1:{self.b.server_port}", "x")
        for farlig in ("/v1/chats/a/read", "/v1/chats/a/archive", "/v1/focus", "/v1/chats/a/messages/b/reactions", "/v1/chats/a/../../focus", "/v1/chats/a/messages?x=1"):
            with self.assertRaises(RuntimeError):
                b.hent(farlig)
        self.assertEqual(self.b.logg, [])
        kode = "".join((Path(beeper.__file__).parent / f).read_text("utf-8") for f in ("beeper.py", "meldinger.py"))
        self.assertEqual(re.findall(r'method="(\w+)"', kode), ["GET"])
        self.assertNotIn("data=", kode)
        for a in ("http://192.168.1.5:23373", "https://example.com", "http://mac.x.ts.net", "https://ts.net.evil.com", "https://a@mac.x.ts.net"):
            with self.assertRaises(felles.Feil):
                beeper.Beeper(a, "x")
        beeper.Beeper("https://mac.prove1234.ts.net:8443", "x")
        b = beeper.Beeper(f"http://localhost:{self.b.server_port}", "lesenokkel")
        self.assertEqual((b.adresse, b._vert), (f"http://127.0.0.1:{self.b.server_port}", f"localhost:{self.b.server_port}"))
        self.assertTrue(b.hent("/v1/chats")["items"])

    @unittest.skipUnless(felles.WINDOWS, "DPAPI finnes bare på Windows")
    def test_nokkelen_lytteren_har(self):
        """Lagret av PowerShell slik visning/installer.ps1 gjør det, og lest her."""
        fil = self.rot / "beeper-lytter" / "token.dpapi"
        fil.parent.mkdir()
        subprocess.run(["powershell", "-NoProfile", "-Command", f"ConvertTo-SecureString 'lesenokkel' -AsPlainText -Force | ConvertFrom-SecureString | Set-Content -Encoding ASCII '{fil}'"], check=True,
                       env={k: v for k, v in os.environ.items() if k.upper() != "PSMODULEPATH"})       # GitHub kjører prøvene fra PowerShell 7
        self.assertNotIn(b"lesenokkel", fil.read_bytes())
        self.assertEqual(hemmelig.les_powershell(fil), "lesenokkel")
        Nokler(self.rot / "nokler").slett("beeper-visning")
        self.oppsett["meldinger"]["kilder"][0]["nokkel"] = "lytter"
        self.skriv_oppsett(meldinger=self.oppsett["meldinger"])
        with mock.patch.object(beeper.Path, "home", return_value=self.rot):
            self.assertEqual(self.kjor(), 0)
        self.assertEqual(self.antall(A), 25)

    def test_legg_til_mac(self):
        with mock.patch("getpass.getpass", return_value="macnokkel"), mock.patch.object(beeper.Beeper, "hent", return_value={"app": {"version": "5.0.1"}}):
            self.assertEqual(self.kjor("legg-til-mac", "https://mac.prove1234.ts.net:8443"), 0)
        o = json.loads((self.rot / "oppsett.json").read_text("utf-8"))
        self.assertEqual([k["navn"] for k in o["meldinger"]["kilder"]], ["visning", "mac"])
        self.assertNotIn("macnokkel", json.dumps(o))
        self.assertEqual(Nokler(self.rot / "nokler").les("beeper-mac"), "macnokkel")

    def test_vakta_faar_bare_tall_og_koder(self):
        sendt = []
        self.skriv_oppsett(vakt={"adresse": "http://x", "offentligNokkel": "p"})
        Nokler(self.rot / "nokler").lagre("vakt", "v" * 43)
        with mock.patch("epostkopi.vakt._rpc", lambda v, n, d: sendt.append((n, d["p_status"])) or True):
            self.kjor()
            self.kjor()
        self.assertEqual([n for n, _ in sendt], ["meldingskopi_meld"], "høyst hver sjette time når alt er bra")
        self.assertEqual(sendt[0][1], {"kode": "ok", "samtaler": 4, "meldinger": 0, "venter": 4, "bunn": 0, "stoppet": 0, "forsvinner": 0, "nye": 0, "fjernet": 0, "utsatt": 0, "macfeil": 0})
        self.assertLessEqual(set(sendt[0][1]), set(vakt.MELDINGSFELT))

    def test_oppsett_fra_foer_faar_meldinger(self):
        fil = self.rot / "oppsett.json"
        fil.write_text(json.dumps({"kontoer": [], "malkontoer": ["gmail", "sparhell", "kasserer", "batblib"], "maksMbit": 77}), "utf-8")
        with mock.patch("builtins.print"):
            self.assertEqual(self.kjor("lag-oppsett"), 0)
        d = json.loads(fil.read_text("utf-8"))
        self.assertEqual((d["meldinger"]["kilder"][0]["nokkel"], d["maksMbit"], d["kontoer"]), ("lytter", 77, []))
        d["meldinger"] = {}         # slått av: kommer ikke tilbake
        fil.write_text(json.dumps(d), "utf-8")
        with mock.patch("builtins.print"):
            self.kjor("lag-oppsett")
        self.assertEqual(json.loads(fil.read_text("utf-8"))["meldinger"], {})


if __name__ == "__main__":
    unittest.main()
