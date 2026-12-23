#!/usr/bin/env python3
"""Prøver veien fra tegningen hun valgte til ikonet i appen (23.12.2026). Oppdiktede tegninger.   python3 trening/tester/ikon_test.py"""
import copy, json, pathlib, re, subprocess, sys, tempfile, unittest
import xml.dom.minidom

ROT = pathlib.Path(__file__).resolve().parents[2]
sys.path[:0] = [str(ROT / "trening/ny-app")]
import ikon, lag  # noqa: E402

LEST = json.loads((ROT / "trening/tester/ikoner-lest.json").read_text())
VALGT = {k: LEST[1][k] for k in ("bakgrunn", "lag", "mono", "tema")}


class Ikon(unittest.TestCase):
    def setUp(self):
        self.ut = pathlib.Path(tempfile.mkdtemp()); lag.lag("e7", self.ut); self.res = self.ut / "e7-android/app/src/main/res"

    def test_ikonet_lages_av_tegningen(self):
        self.assertTrue(ikon.avvik("e7", VALGT, self.ut), "skallet har ikke ikonet hennes")
        ikon.lag("e7", VALGT, self.ut)
        self.assertEqual(ikon.avvik("e7", VALGT, self.ut), [])
        for f in ikon.filer(VALGT):
            xml.dom.minidom.parse(str(self.ut / "e7-android" / f))
        forgrunn, mono = ((self.res / f"drawable/ikon_{x}.xml").read_text() for x in ("forgrunn", "monokrom"))
        self.assertEqual(re.findall(r'pathData="([^"]*)"', forgrunn), [x["d"] for x in VALGT["lag"]])
        self.assertEqual(re.findall(r'pathData="([^"]*)"', mono), [VALGT["mono"]])
        self.assertIn('fillType="evenOdd"', mono)
        self.assertEqual(set(re.findall(r'fillColor="([^"]*)"', mono)), {"#FFFFFFFF"})
        a = (self.res / "mipmap-anydpi-v26/ikon.xml").read_text()
        for d in ("background", "foreground", "monochrome"):
            self.assertIn(f"<{d} ", a)
        self.assertEqual(sum('name="ikon_bakgrunn"' in f.read_text() for f in self.res.rglob("*.xml")), 1, "fargen står to steder: da stopper bygget")
        self.assertNotIn(LEST[1]["navn"], "".join(ikon.filer(VALGT).values()))

    def test_et_annet_ikon_oppdages(self):
        for gjor in (lambda: ikon.lag("e7", LEST[0], self.ut),
                     lambda: (self.res / "drawable/ikon_forgrunn.xml").write_text("<vector/>"),
                     lambda: (self.res / "drawable/ikon_monokrom.xml").unlink(),
                     lambda: ((self.res / "drawable-night").mkdir(), (self.res / "drawable-night/ikon_forgrunn.xml").write_text("<vector/>")),
                     lambda: ((self.res / "mipmap-xxhdpi").mkdir(), (self.res / "mipmap-xxhdpi/ikon.png").write_bytes(b"x")),
                     lambda: ((self.res / "values-night").mkdir(), (self.res / "values-night/f.xml").write_text('<resources><color name="ikon_bakgrunn">#000000</color></resources>')),
                     lambda: (lambda m: m.write_text(m.read_text().replace('icon="@mipmap/ikon"', 'icon="@drawable/annet"')))(self.ut / "e7-android/app/src/main/AndroidManifest.xml")):
            self.setUp(); ikon.lag("e7", VALGT, self.ut); gjor()
            self.assertTrue(ikon.avvik("e7", VALGT, self.ut))

    def test_ugyldig_tegning_blir_aldri_kode(self):
        for sti, v in ((("bakgrunn",), '#FFF" x="'), (("mono",), 'M1,1"/><x'), (("lag", 0, "d"), "url(x)"), (("lag", 0, "farge"), "@color/x"), (("lag",), []), (("mono",), None)):
            i = copy.deepcopy(VALGT); m = i
            for k in sti[:-1]:
                m = m[k]
            m[sti[-1]] = v
            with self.assertRaises(ValueError):
                ikon.filer(i)

    def test_kommandoen(self):
        kjor = lambda inn, *a: subprocess.run([sys.executable, str(ROT / "trening/ny-app/ikon.py"), *a], input=inn, capture_output=True, text=True)
        self.assertIn("ingen ny tegning", kjor('{"ikon":null}', "e999").stdout); self.assertFalse((ROT / "e999-android").exists())
        for inn, a in (('{"feil":"x"}', "e999"), ("", "e999"), ('{"ikon":null}', "loft"), ('{"ikon":null}', "../e1")):
            self.assertNotEqual(kjor(inn, a).returncode, 0, (inn, a))

    def test_like_kopier(self):
        tema = (ROT / "elisabeth-felles/src/main/java/no/sparhell/felles/Tema.kt").read_text()
        navn = re.findall(r'^    ([A-Z_]+)\("', tema[tema.index("enum class Tema"):], re.M)
        self.assertEqual(sorted(navn), sorted(re.findall(r'"([A-Z_]+)"', re.search(r"export const TEMAER = \[(.*?)\]", (ROT / "trening/supabase/_felles/ikonregler.ts").read_text())[1])))
        self.assertLessEqual(len(navn), 10, "høyst ti temaer")
        for app in ("vaner", "loft"):  # det hun kan ha valgt i de andre appene, finnes i den nye
            t = (ROT / f"{app}-android/app/src/main/java/no/sparhell/{app}/Tema.kt").read_text()
            self.assertLessEqual(set(re.findall(r'^    ([A-Z_]+)\("', t[t.index("enum class Tema"):], re.M)), set(navn), app)
        felles, vaner = ROT / "elisabeth-felles/src/main/java/no/sparhell/felles/Ikonvalg.kt", ROT / "vaner-android/app/src/main/java/no/sparhell/vaner/Ikonvalg.kt"
        if vaner.exists():  # kommer fra grenen vaner-feilretting
            self.assertEqual(felles.read_text().split("\n", 1)[1], vaner.read_text().split("\n", 1)[1])


if __name__ == "__main__":
    unittest.main(argv=sys.argv[:1])
