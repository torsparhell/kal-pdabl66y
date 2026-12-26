import ast
import errno
import hashlib
import json
import os
import shutil
import stat
import sys
import tempfile
import unittest
from collections import namedtuple
from pathlib import Path
from unittest import mock

from bildekopi import __main__ as prog
from bildekopi import bilde, felles, kilde, lager
from tester.lag_bilder import heic, jpg, lagre, mov

VOKT = []      # mapper ingen kode får endre noe i mens den er på


def _vakt(hendelse, a):
    """Python melder fra før hver sletting, flytting og åpning for skriving. Treffer det kildemappa, stopper testen."""
    if not VOKT:
        return
    if hendelse in ("os.remove", "os.rename", "os.rmdir", "os.truncate", "os.link", "os.symlink", "os.mkdir", "os.chmod", "os.utime", "shutil.rmtree"):
        stier = [str(x) for x in a[:2] if isinstance(x, (str, os.PathLike))]
    elif hendelse == "open" and isinstance(a[0], (str, os.PathLike)) and ((a[1] and set(str(a[1])) & set("wax+")) or (a[2] or 0) & (os.O_WRONLY | os.O_RDWR | os.O_CREAT | os.O_TRUNC)):
        stier = [str(a[0])]
    else:
        return
    if any(v in s for v in VOKT for s in stier):
        raise AssertionError(f"RØRTE KILDEN: {hendelse}")


sys.addaudithook(_vakt)


class Grunn(unittest.TestCase):
    def setUp(self):
        self.t = Path(tempfile.mkdtemp())
        self.kilde, self.rot = self.t / "iCloud Photos" / "Photos", self.t / "Bildekopi"
        self.kilde.mkdir(parents=True)
        self.rot.mkdir()
        self.meldt = []
        for p in (mock.patch.object(prog.vakt, "meld", lambda o, s: self.meldt.append(dict(s)) or True), mock.patch.object(prog, "SOVN", self.sov)):
            p.start()
            self.addCleanup(p.stop)
        self.addCleanup(self.rydd)
        self.sovet = 0

    def rydd(self):
        VOKT.clear()
        for f in self.t.rglob("*"):
            if f.is_file() and not f.is_symlink():
                os.chmod(f, 0o666)
        shutil.rmtree(self.t)

    def sov(self, s):
        self.sovet += 1

    def kjor(self, **oppsett):
        d = {"kilde": str(self.kilde), "minsteLedigKildeGB": 0, "minsteLedigKopiGB": 0, "ventPaaPlassMin": 0, **oppsett}
        (self.rot / "oppsett.json").write_text(json.dumps(d), "utf-8")
        for f in (self.rot / "liste").glob("bildekopi.sqlite"):      # kontroller hver gang i testene
            import sqlite3
            k = sqlite3.connect(f)
            try:
                k.execute("delete from info where id='kontrollert'")
                k.commit()
            except sqlite3.Error:
                pass
            k.close()
        VOKT.append(str(self.kilde))
        try:
            with mock.patch.object(sys, "stdout", None):
                self.kode = prog.main(["--oppsett", str(self.rot / "oppsett.json"), "kopier"])
        finally:
            VOKT.clear()
        self.s = self.meldt[-1]
        return self.s

    def kopier(self):
        return {p.relative_to(self.rot / "bilder").as_posix(): p.read_bytes() for p in (self.rot / "bilder").rglob("*") if p.is_file()}


class Kopiering(Grunn):
    def test_grunnleggende(self):
        lagre(self.kilde / "IMG_1.JPG", jpg(), 1_700_000_000)
        lagre(self.kilde / "IMG_2.HEIC", heic(), 1_700_000_000)
        lagre(self.kilde / "IMG_3.MOV", mov(), 1_700_000_000)
        lagre(self.kilde / "skjermbilde.webp", b"RIFF\x04\0\0\0WEBP", 1_600_000_000)
        lagre(self.kilde / "desktop.ini", b"x")
        s = self.kjor()
        self.assertEqual((s["kode"], s["icloud"], s["kopi"], s["mangler"], s["nye"], s["uleselig"]), ("ok", 4, 4, 0, 4, 0))
        k = self.kopier()
        self.assertEqual(set(k), {"2024/07/IMG_1.JPG", "2023/01/IMG_2.HEIC", "2022/05/IMG_3.MOV", "2020/09/skjermbilde.webp"})
        self.assertEqual(k["2023/01/IMG_2.HEIC"], heic())
        f = self.rot / "bilder/2024/07/IMG_1.JPG"
        self.assertEqual(int(f.stat().st_mtime), 1_700_000_000)
        self.assertFalse(f.stat().st_mode & stat.S_IWUSR)
        csv = (self.rot / "liste/liste.csv").read_text("utf-8-sig")
        self.assertIn(hashlib.sha256(jpg()).hexdigest(), csv)
        self.assertIn("Alt iCloud viser", (self.rot / "STATUS.txt").read_text("utf-8-sig"))
        logg = (self.rot / "logg/logg.txt").read_text("utf-8")
        self.assertNotIn("IMG_", logg)
        # Neste kjøring leser ingenting i kilden
        with mock.patch.object(kilde, "les", side_effect=AssertionError("leste kilden igjen")):
            self.assertEqual(self.kjor()["nye"], 0)

    def test_slettet_i_icloud_beholdes(self):
        for i in range(3):
            lagre(self.kilde / f"{i}.JPG", jpg(fyll=b"%d" % i))
        self.kjor()
        (self.kilde / "1.JPG").unlink()
        s = self.kjor()
        self.assertEqual((s["kode"], s["icloud"], s["kopi"], s["borte"], s["mangler"]), ("ok", 2, 3, 1, 0))
        self.assertIn("2024/07/1.JPG", self.kopier())

    def test_endret_i_icloud_beholder_begge(self):
        lagre(self.kilde / "a.JPG", jpg(), 1_700_000_000)
        self.kjor()
        lagre(self.kilde / "a.JPG", jpg(fyll=b"redigert"), 1_700_000_500)
        self.assertEqual(self.kjor()["kopi"], 2)
        self.assertEqual([m["kode"] for m in self.meldt], ["delvis", "ok"] * 2)       # vakta får vite at den går, ikke bare at den er ferdig
        self.assertEqual(self.kopier(), {"2024/07/a.JPG": jpg(), "2024/07/a (2).JPG": jpg(fyll=b"redigert")})

    def test_samme_navn_og_samme_innhold(self):
        lagre(self.kilde / "a/IMG.JPG", jpg(fyll=b"1"))
        lagre(self.kilde / "b/IMG.jpg", jpg(fyll=b"2"))       # samme navn på Windows
        lagre(self.kilde / "c/annet navn.JPG", jpg(fyll=b"1"), 1_500_000_000)
        s = self.kjor()
        self.assertEqual((s["kode"], s["icloud"], s["kopi"], s["mangler"]), ("ok", 3, 2, 0))
        self.assertEqual(len([k for k in self.kopier() if "(2)" in k]), 1)
        self.assertEqual(sorted(self.kopier().values()), sorted([jpg(fyll=b"1"), jpg(fyll=b"2")]))

    def test_norske_tegn_og_lange_stier(self):
        dyp = felles.lang(self.kilde) / Path(*["mappe " + "ø" * 50] * 5)
        lagre(dyp / ("Æ å ø " + "x" * 150 + ".JPG"), jpg())
        lagre(self.kilde / "blåbærsyltetøy 🍓.JPG", jpg(fyll=b"q"))
        self.assertEqual((self.kjor()["kode"], self.s["kopi"]), ("ok", 2))
        self.assertIn("2024/07/blåbærsyltetøy 🍓.JPG", self.kopier())

    def test_avbrutt_midt_i(self):
        for i in range(6):
            lagre(self.kilde / f"{i}.JPG", jpg(fyll=b"%d" % i))
        ekte, n = kilde.les, []

        def les(sti):
            n.append(1)
            yield from ([next(iter(ekte(sti)))[:20]] if len(n) == 4 else ekte(sti))
            if len(n) == 4:
                raise KeyboardInterrupt
        with mock.patch.object(kilde, "les", les), mock.patch.object(lager, "_kast"):
            self.kjor()
        self.assertEqual(len(list((self.rot / "arbeid").glob("*.ny"))), 1)     # den halve fila ligger igjen, men ikke i kopien
        self.assertEqual(len(self.kopier()), 3)
        s = self.kjor()
        self.assertEqual((s["kode"], s["kopi"], s["nye"]), ("ok", 6, 3))
        self.assertFalse(list((self.rot / "arbeid").glob("*.ny")))

    def test_avbrutt_foer_lista(self):
        lagre(self.kilde / "a.JPG", jpg())
        self.kjor()
        import sqlite3
        k = sqlite3.connect(self.rot / "liste/bildekopi.sqlite")
        k.executescript("delete from kilde; delete from utgave; delete from fil")
        k.close()
        self.assertEqual((self.kjor()["kopi"], len(self.kopier())), (1, 1))

    def test_full_disk(self):
        lagre(self.kilde / "a.JPG", jpg())
        ekte = open

        def full(fil, modus="r", *a, **k):
            f = ekte(fil, modus, *a, **k)
            if str(fil).endswith(".ny") and "x" in modus:
                m = mock.MagicMock(wraps=f)
                m.__enter__.return_value = m
                m.__exit__.side_effect = lambda *_: f.close()
                m.write.side_effect = OSError(errno.ENOSPC, "full")
                return m
            return f
        with mock.patch.object(lager, "open", full, create=True):
            self.assertEqual(self.kjor()["kode"], "plass")
        self.assertEqual(self.kopier(), {})
        self.assertEqual(self.kjor(minsteLedigKopiGB=10**9)["kode"], "plass")
        self.assertEqual(self.kjor()["kode"], "ok")

    def test_uleselig_kopieres_men_merkes(self):
        lagre(self.kilde / "hel.JPG", jpg())
        lagre(self.kilde / "kuttet.JPG", jpg(fyll=b"z")[:-40])
        lagre(self.kilde / "kryptert.HEIC", os.urandom(5000))
        s = self.kjor()
        self.assertEqual((s["kode"], s["kopi"], s["uleselig"]), ("ok", 3, 2))
        self.assertIn("Ser skadet ut", (self.rot / "STATUS.txt").read_text("utf-8-sig"))

    def test_en_rar_fil_stopper_ikke_de_andre(self):
        lagre(self.kilde / "gammel.JPG", jpg(), 1_600_000_000)
        lagre(self.kilde / "rar.webp", b"RIFF", 1_700_000_000)          # nyest, tas først
        s = self.kjor()
        self.assertEqual((s["kode"], s["kopi"], s["uleselig"]), ("ok", 2, 1))
        lagre(self.kilde / "eldst.JPG", jpg(fyll=b"q"), 1_500_000_000)
        lagre(self.kilde / "ny.JPG", jpg(fyll=b"w"), 1_710_000_000)
        ekte = bilde.tatt
        with mock.patch.object(bilde, "tatt", lambda f, e: 1 / 0 if e > 1_705_000_000 else ekte(f, e)):
            s = self.kjor()
        self.assertEqual((s["kode"], s["kopi"], s["mangler"]), ("delvis", 3, 1))
        self.assertEqual(self.kjor()["kode"], "ok")

    def test_kilden_gir_feil(self):
        for i in range(20):
            lagre(self.kilde / f"{i}.JPG", jpg(fyll=b"%d" % i))
        ekte = kilde.les

        def en_feil(sti):
            if sti.name == "7.JPG":
                raise OSError(errno.EIO, "x")
            return ekte(sti)
        with mock.patch.object(kilde, "les", en_feil):
            self.assertEqual((self.kjor()["kode"], self.s["mangler"], self.s["kopi"]), ("delvis", 1, 19))
        self.assertEqual(self.kjor()["kode"], "ok")

    def test_kort_lesing_godtas_ikke(self):
        lagre(self.kilde / "a.JPG", jpg())
        with mock.patch.object(kilde, "les", lambda s: iter([jpg()[:50]])):
            self.assertEqual((self.kjor()["kode"], self.kopier()), ("delvis", {}))

    def test_uten_kilde(self):
        self.kilde.rmdir()
        self.assertEqual(self.kjor()["kode"], "ikke-funnet")
        self.kilde.mkdir()
        self.assertEqual(self.kjor()["kode"], "tom")

    def test_halv_liste_teller_ikke_som_slettet(self):
        for i in range(3):
            lagre(self.kilde / f"{i}.JPG", jpg(fyll=b"%d" % i))
        self.kjor()

        def halv(*_):
            yield "0.JPG", (self.kilde / "0.JPG").stat()
            raise TimeoutError(errno.ETIMEDOUT, "x")
        with mock.patch.object(kilde, "filer", halv):
            self.assertEqual((self.kjor()["kode"], self.s["borte"]), ("icloud", 0))

    def test_lenker_foelges_ikke(self):
        lagre(self.t / "utenfor/hemmelig.JPG", jpg())
        try:
            os.symlink(self.t / "utenfor", self.kilde / "lenke", target_is_directory=True)
        except OSError:
            self.skipTest("får ikke lage lenker her")
        lagre(self.kilde / "a.JPG", jpg(fyll=b"a"))
        self.assertEqual(self.kjor()["icloud"], 1)


class Skade(Grunn):
    def setUp(self):
        super().setUp()
        for i in range(4):
            lagre(self.kilde / f"{i}.JPG", jpg(fyll=b"%d" % i), 1_700_000_000)
        self.kjor()
        self.f = self.rot / "bilder/2024/07/2.JPG"

    def odelegg(self):
        st = self.f.stat()
        os.chmod(self.f, 0o666)
        d = bytearray(self.f.read_bytes())
        d[-30] ^= 1
        self.f.write_bytes(d)
        os.utime(self.f, ns=(st.st_mtime_ns, st.st_mtime_ns))

    def test_skadet_kopi_hentes_paa_nytt(self):
        self.odelegg()
        s = self.kjor()
        self.assertEqual((s["kode"], s["nye"], s["tapt"]), ("ok", 1, 0))
        self.assertEqual(self.f.read_bytes(), jpg(fyll=b"2"))
        self.assertEqual(len([p for p in (self.rot / "skadet").rglob("*") if p.is_file()]), 1)

    def test_borte_kopi_hentes_paa_nytt(self):
        os.chmod(self.f, 0o666)
        self.f.unlink()
        self.assertEqual((self.kjor()["kode"], self.f.read_bytes()), ("ok", jpg(fyll=b"2")))

    def test_skadet_og_slettet_i_icloud(self):
        self.odelegg()
        (self.kilde / "2.JPG").unlink()
        s = self.kjor()
        self.assertEqual((s["kopi"], s["tapt"]), (3, 1))
        self.assertEqual(len([p for p in (self.rot / "skadet").rglob("*") if p.is_file()]), 1)
        self.assertIn("Tapte kopier", (self.rot / "STATUS.txt").read_text("utf-8-sig"))

    def test_skadet_kilde_erstatter_ikke_god_kopi(self):
        lagre(self.kilde / "2.JPG", b"\0" * 500, 1_700_000_900)
        s = self.kjor()
        self.assertEqual(s["uleselig"], 1)
        self.assertEqual(self.f.read_bytes(), jpg(fyll=b"2"))

    def test_odelagt_liste(self):
        (self.rot / "liste/bildekopi.sqlite").write_bytes(os.urandom(20000))
        s = self.kjor()
        self.assertEqual((s["kode"], s["kopi"], len(self.kopier())), ("ok", 4, 4))
        os.remove(self.rot / "liste/bildekopi-forrige.sqlite")
        (self.rot / "liste/bildekopi.sqlite").write_bytes(os.urandom(20000))
        s = self.kjor()
        self.assertEqual((s["kode"], s["kopi"], len(self.kopier())), ("ok", 4, 4))


    def test_liste_som_er_borte_bruker_reserven(self):
        """Kontrollrunden 26.12.2026: en skadet kopi skal oppdages, og navnene fra iCloud og historikken skal stå."""
        import sqlite3
        for tom_fil in (False, True):
            os.remove(self.rot / "liste/bildekopi.sqlite")
            if tom_fil:
                sqlite3.connect(self.rot / "liste/bildekopi.sqlite").close()
                (self.rot / "liste/bildekopi.sqlite").write_bytes(b"")
            self.odelegg()
            r = sqlite3.connect(self.rot / "liste/bildekopi-forrige.sqlite")       # kontrollen går én gang i døgnet: la den gå nå
            r.execute("delete from info where id='kontrollert'")
            r.commit()
            r.close()
            s = self.kjor()
            self.assertEqual((s["kode"], s["nye"], s["tapt"]), ("ok", 1, 0), "skaden ble funnet, og bildet hentet på nytt")
            self.assertEqual(self.f.read_bytes(), jpg(fyll=b"2"))
            self.assertIn("Bruker reserven", (self.rot / "logg/logg.txt").read_text("utf-8"))
            k = sqlite3.connect(self.rot / "liste/bildekopi.sqlite")
            antall = k.execute("select count(*) from kilde").fetchone()[0]
            k.close()       # Windows lar ikke neste runde slette en åpen fil
            self.assertEqual(antall, 4)

    def test_liste_og_reserve_odelagt_stopper_ikke(self):
        (self.rot / "liste/bildekopi.sqlite").write_bytes(os.urandom(20000))
        (self.rot / "liste/bildekopi-forrige.sqlite").write_bytes(os.urandom(20000))
        s = self.kjor()
        self.assertEqual((s["kode"], s["kopi"], len(self.kopier())), ("ok", 4, 4))

    def test_reserve_som_ikke_lar_seg_skrive_meldes(self):
        (self.rot / "liste/bildekopi-forrige.sqlite").unlink()
        (self.rot / "liste/bildekopi-forrige.sqlite").mkdir()        # står i veien
        s = self.kjor()
        self.assertEqual((s["kode"], self.kode), ("disk", 1))
        self.assertIn("reserven", (self.rot / "logg/logg.txt").read_text("utf-8"))


class Massesperre(Grunn):
    SPERRE = {"endret": 10, "borte": 20, "ukjentType": 10, "uleselig": 10, "kopiSkadet": 10}

    def setUp(self):
        super().setUp()
        for i in range(60):
            lagre(self.kilde / f"{i}.JPG", jpg(fyll=b"%d" % i), 1_700_000_000)
        self.kjor()
        self.assertEqual(self.s["kode"], "ok")
        self.for_ = self.kopier()

    def stoppet(self):
        s = self.kjor(sperre=self.SPERRE)
        self.assertEqual((s["kode"], self.kopier()), ("sperre", self.for_))
        self.assertIn("STOPPET", (self.rot / "STATUS.txt").read_text("utf-8-sig"))

    def test_mange_endret(self):
        for i in range(30):
            lagre(self.kilde / f"{i}.JPG", os.urandom(900 + i))
        self.stoppet()
        self.stoppet()

    def test_mange_endret_med_samme_storrelse(self):
        for i in range(30):
            lagre(self.kilde / f"{i}.JPG", os.urandom((self.kilde / f"{i}.JPG").stat().st_size))
        self.stoppet()

    def test_mange_faar_ny_endelse(self):
        for i in range(15):
            (self.kilde / f"{i}.JPG").rename(self.kilde / f"{i}.JPG.locked")
        self.stoppet()

    def test_mange_borte_og_godkjenning(self):
        for i in range(30):
            (self.kilde / f"{i}.JPG").unlink()
        self.stoppet()
        self.assertEqual(prog.main(["--oppsett", str(self.rot / "oppsett.json"), "godkjenn"]), 0)
        s = self.kjor(sperre=self.SPERRE)
        self.assertEqual((s["kode"], s["borte"], self.kopier()), ("ok", 30, self.for_))
        self.assertEqual(self.kjor(sperre=self.SPERRE)["kode"], "ok")

    def test_kopien_endret_av_andre(self):
        for i in range(15):
            f = self.rot / f"bilder/2024/07/{i}.JPG"
            os.chmod(f, 0o666)
            f.write_bytes(os.urandom(700))
        self.for_ = self.kopier()
        self.stoppet()

    def test_nye_filer_kan_ikke_leses(self):
        for i in range(40):
            lagre(self.kilde / f"ny{i}.JPG", os.urandom(900))
        s = self.kjor(sperre=self.SPERRE)
        self.assertEqual(s["kode"], "sperre")
        self.assertEqual({k: v for k, v in self.kopier().items() if k in self.for_}, self.for_)
        self.assertLess(s["kopi"], 75)

    def test_vanlig_rydding_utloeser_ikke(self):
        for i in range(15):
            (self.kilde / f"{i}.JPG").unlink()
        for i in range(20, 26):
            lagre(self.kilde / f"{i}.JPG", jpg(fyll=b"rediger%d" % i))
        self.assertEqual((self.kjor(sperre=self.SPERRE)["kode"], self.s["borte"], self.s["nye"]), ("ok", 15, 6))

    def test_nye_tidsstempler_uten_endring(self):
        for i in range(60):
            os.utime(self.kilde / f"{i}.JPG", (1_750_000_000, 1_750_000_000))
        lest = []
        ekte = kilde.les
        with mock.patch.object(kilde, "les", lambda s: lest.append(s) or ekte(s)):
            self.assertEqual((self.kjor(sperre=self.SPERRE)["kode"], self.s["nye"]), ("ok", 0))
        self.assertLess(len(lest), 35)


class Plassholdere(Grunn):
    """Falske plassholdere: attributtene er etterlignet. Ekte prøves i tester/skyprove.py på Windows."""

    def setUp(self):
        super().setUp()
        self.attr, self.ba_om, self.slipper = {}, [], True
        ekte = kilde.les

        def les(sti):
            self.attr[sti.name] = self.attr.get(sti.name, 0) & ~kilde.BARE_I_SKYEN     # lastet ned til C:
            return ekte(sti)

        def frigjor(sti):
            a = self.attr.get(sti.name, 0)
            if kilde.bare_i_skyen(a) or a & kilde.PINNED:
                return True
            self.ba_om.append(sti.name)
            if self.slipper:
                self.attr[sti.name] = kilde.RECALL_DATA | kilde.UNPINNED
            return False
        for navn, f in (("attributter", lambda s: self.attr.get(Path(s).name, 0)), ("les", les), ("frigjor", frigjor)):
            p = mock.patch.object(kilde, navn, f)
            p.start()
            self.addCleanup(p.stop)
        for i in range(5):
            lagre(self.kilde / f"{i}.JPG", jpg(fyll=b"%d" % i))

    def test_frigjoer_bare_det_vi_lastet_ned(self):
        self.attr = {f"{i}.JPG": kilde.RECALL_DATA for i in range(3)}      # 3 og 4 var på PC-en fra før
        self.attr["4.JPG"] = kilde.PINNED
        self.assertEqual(self.kjor()["kode"], "ok")
        self.assertEqual(set(self.ba_om), {"0.JPG", "1.JPG", "2.JPG"})

    def test_husker_nedlastede_etter_avbrudd(self):
        self.attr = {f"{i}.JPG": kilde.RECALL_DATA for i in range(5)}
        self.slipper = False
        self.kjor()
        self.ba_om.clear()
        self.slipper = True
        self.kjor()
        self.assertEqual(len(set(self.ba_om)), 5)

    def test_venter_naar_c_er_full(self):
        self.attr = {f"{i}.JPG": kilde.RECALL_DATA for i in range(5)}
        Bruk = namedtuple("Bruk", "total used free")
        ledig = [5e9]
        ekte = shutil.disk_usage
        with mock.patch.object(shutil, "disk_usage", lambda p: Bruk(0, 0, ledig[0]) if "iCloud Photos" in str(p) else ekte(p)):
            self.assertEqual((self.kjor(minsteLedigKildeGB=12)["kode"], self.kopier()), ("c-full", {}))

            def sov(_):
                ledig[0] = 20e9
            with mock.patch.object(prog, "SOVN", sov):
                self.assertEqual((self.kjor(minsteLedigKildeGB=12, ventPaaPlassMin=1)["kode"], len(self.kopier())), ("ok", 5))


class Kilden(unittest.TestCase):
    def test_ingen_kode_som_endrer_kilden(self):
        """kilde.py er den eneste fila som åpner noe i iCloud-mappa. Den skal ikke ha ett eneste kall som sletter, flytter eller skriver."""
        tre = ast.parse(Path(kilde.__file__).read_text("utf-8"))
        kall = {getattr(n.func, "attr", getattr(n.func, "id", "")) for n in ast.walk(tre) if isinstance(n, ast.Call)}
        forbudt = {"remove", "unlink", "rmdir", "removedirs", "rename", "replace", "rmtree", "move", "truncate", "write", "write_bytes", "write_text",
                   "touch", "chmod", "utime", "mkdir", "makedirs", "DeleteFileW", "MoveFileW", "MoveFileExW", "system", "run", "Popen", "startfile"}
        self.assertFalse(kall & forbudt)
        for n in ast.walk(tre):
            if isinstance(n, ast.Call) and getattr(n.func, "id", "") == "open":
                self.assertEqual(n.args[1].value, "rb")
        hoved = Path(prog.__file__).read_text("utf-8")
        for ord_ in (".unlink", "os.remove", "rmtree", "os.rename", "os.replace"):
            self.assertNotIn(ord_, hoved)

    def test_vakta_i_testene_virker(self):
        with tempfile.TemporaryDirectory() as t:
            f = Path(t) / "x"
            f.write_bytes(b"1")
            VOKT.append(t)
            try:
                for forsok in (f.unlink, lambda: f.write_bytes(b"2"), lambda: f.rename(f"{t}/y")):
                    with self.assertRaises(AssertionError):
                        forsok()
            finally:
                VOKT.clear()

    @unittest.skipUnless(felles.WINDOWS, "bare Windows")
    def test_attributter_paa_windows(self):
        with tempfile.TemporaryDirectory() as t:
            f = felles.lang(t) / "blå.JPG"
            lagre(f, jpg())
            self.assertFalse(kilde.frigjor(f))
            self.assertTrue(kilde.attributter(f) & kilde.UNPINNED)
            self.assertEqual(f.read_bytes(), jpg())
            import subprocess
            subprocess.run(["attrib", "+P", "-U", str(f)[4:]], check=True)
            self.assertTrue(kilde.attributter(f) & kilde.PINNED)
            self.assertTrue(kilde.frigjor(f))                                    # «Always keep on this device» røres ikke
            self.assertTrue(kilde.attributter(f) & kilde.PINNED)

    def test_finner_mappa(self):
        with tempfile.TemporaryDirectory() as t:
            t = Path(t)
            with mock.patch.object(kilde.Path, "home", lambda: t), mock.patch.object(kilde, "_fra_registeret", lambda: ([], [])):
                with self.assertRaises(felles.Feil) as f:
                    kilde.finn()
                self.assertEqual(f.exception.kode, "ikke-funnet")
                lagre(t / "Pictures/iCloud Photos/Photos/a.JPG", b"1")
                lagre(t / "Pictures/iCloud Photos/Shared/b.JPG", b"1")
                self.assertEqual([r for r, _ in kilde.filer(kilde.finn())], ["a.JPG"])


class Bilder(unittest.TestCase):
    def test_struktur(self):
        with tempfile.TemporaryDirectory() as t:
            f = Path(t) / "x"
            for navn, d, fasit in (("a.jpg", jpg(), True), ("a.jpg", jpg()[:-3], False), ("a.heic", heic(), True), ("a.heic", heic()[:-3], False),
                                   ("a.mov", mov(), True), ("a.mov", mov()[:-3], False), ("a.jpg", heic(), True), ("a.jpg", b"", False),
                                   ("a.jpg", b"\0" * 999, False), ("a.webp", b"RIFF", False), ("a.tif", b"II*\0", False), ("a.heic", b"\0\0\0\x08ftyp", False), ("a.png", b"\x89PNG\r\n\x1a\n", False), ("a.cr3", b"noe annet", None),
                                   ("a.jpg", jpg() + b"film etterpaa \xff\xda", True)):
                f.write_bytes(d)
                self.assertIs(bilde.lesbar(f, navn), fasit, (navn, len(d)))

    def test_dato(self):
        with tempfile.TemporaryDirectory() as t:
            f = Path(t) / "x"
            for d, fasit in ((jpg(), "2024-07"), (heic(), "2023-01"), (mov(), "2022-05"), (jpg("0000:00:00 00:00:00"), "2020-09"), (b"tull", "2020-09")):
                f.write_bytes(d)
                self.assertEqual(f"{bilde.tatt(f, 1_600_000_000):%Y-%m}", fasit)

    def test_trygge_navn(self):
        for inn, ut in (("CON.JPG", "CON_.JPG"), ("a:b.JPG", "a_b.JPG"), ("..", "uten navn"), ("å.HEIC", "å.HEIC")):
            self.assertEqual(lager.trygt_navn(inn), ut)


if __name__ == "__main__":
    unittest.main()
