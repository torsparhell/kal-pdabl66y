#!/usr/bin/env python3
"""Prøver trening/ny-app/lag.py (23.12.2026): lager en oppdiktet app i en midlertidig mappe og ser at alt henger sammen.
Kompilerer ikke – det gjør testjobben på grenen e<tall>-test/**.   python3 trening/tester/ny_app_test.py"""
import json, pathlib, re, sys, tempfile, unittest
import xml.dom.minidom
import yaml

ROT = pathlib.Path(__file__).resolve().parents[2]
sys.path[:0] = [str(ROT / "trening/ny-app"), str(ROT / "trening/tester")]
import lag, nokkel_test  # noqa: E402


class NyApp(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.ut = pathlib.Path(tempfile.mkdtemp())
        cls.app, cls.wf = lag.lag("e7", cls.ut)
        cls.filer = {p.relative_to(cls.ut).as_posix(): p.read_text() for p in cls.ut.rglob("*") if p.is_file()}

    def test_ingenting_er_igjen_av_malen(self):
        for f, t in self.filer.items():
            self.assertNotRegex(t, r"APPID|\bDATO\b", f)
            if not f.endswith("README.md"):
                self.assertNotRegex(t.replace("mat-android.yml", ""), r"\b[Mm]at\b|MAT_|sparhell\.mat", f)

    def test_filene_ligger_riktig(self):
        for f in ("app/src/main/java/no/sparhell/e7/MainActivity.kt", "app/src/test/java/no/sparhell/e7/Funksjonstester.kt", "app/src/main/assets/patchnotes.json", ".gitignore", "settings.gradle.kts", "README.md"):
            self.assertIn(f"e7-android/{f}", self.filer)
        for f, t in self.filer.items():
            if f.endswith(".xml"):
                xml.dom.minidom.parseString(t)
            if f.endswith(".kt"):
                self.assertEqual((t.count("{"), t.count("(")), (t.count("}"), t.count(")")), f)
                self.assertIn("package no.sparhell.e7\n", t)
        json.loads(self.filer["e7-android/app/src/main/assets/patchnotes.json"])

    def test_gradle(self):
        g = self.filer["e7-android/app/build.gradle.kts"]
        for t in ('applicationId = "no.sparhell.e7"', 'versionName = "0.1.0"', 'getenv("E7_KEYSTORE")', 'project(":felles")', "currentTimeMillis"):
            self.assertIn(t, g)
        self.assertNotIn("camera", g)
        self.assertEqual(g.count("{"), g.count("}"))

    def test_workflowen(self):
        w = yaml.safe_load(self.filer[".github/workflows/e7-android.yml"]); t = self.filer[".github/workflows/e7-android.yml"]
        self.assertEqual(w[True]["push"]["branches"], ["main", "e7-test/**"])
        self.assertNotIn("vars.", t); self.assertIs(w[True]["workflow_dispatch"]["inputs"]["send"]["default"], False); self.assertIn("inputs.send && 'ja' || 'nei'", t)
        s = {x.get("name"): x for x in w["jobs"]["aab"]["steps"]}; self.assertEqual(s["Last opp til Google Play (intern testing)"]["if"], s["Se at utgaven ligger i intern testing"]["if"]); self.assertIn("play_spor.py e7", s["Se at utgaven ligger i intern testing"]["run"])
        self.assertIn("-send", w["concurrency"]["group"]); self.assertTrue(w["run-name"].startswith("E7 Android → AAB${{"));  self.assertIn("packageName: no.sparhell.e7", t); self.assertIn("E7_KEYSTORE=", t)
        self.assertIn("elisabeth_bygg_repo", t)

    def test_skallet_er_tomt_slik_vakta_krever(self):
        """_felles/skall.ts godtar bare et skall med tomApp = true og riktig pakke i gradle og byggeoppsett, også etter --paa-nytt."""
        ut = pathlib.Path(tempfile.mkdtemp()); app, wf = lag.lag("e8", ut, "no.sparhell.app08"); m = app / "app/src/main/java/no/sparhell/e8/MainActivity.kt"

        def tomt():
            return bool(re.search(r"\btomApp\s*=\s*true", m.read_text())), 'applicationId = "no.sparhell.app08"' in (app / "app/build.gradle.kts").read_text(), bool(re.search(r"packageName: no\.sparhell\.app08\s*$", wf.read_text(), re.M))
        self.assertEqual(tomt(), (True, True, True))
        m.write_text("// en app med innhold"); (app / "rest.kt").write_text("x"); self.assertFalse(tomt()[0])
        lag.paa_nytt("e8", ut); self.assertEqual(tomt(), (True, True, True)); self.assertFalse((app / "rest.kt").exists()); self.assertEqual(sorted(p.name for p in ut.iterdir()), [".github", "e8-android"])

    def test_noklene_er_adskilt_fra_testene(self):
        gml = nokkel_test.WF, nokkel_test.APPER
        try:
            nokkel_test.WF, nokkel_test.APPER = self.ut / ".github/workflows", ["e7"]
            nokkel_test.Nokler("test_signering_og_tester_er_adskilt").debug()
        finally:
            nokkel_test.WF, nokkel_test.APPER = gml

    def test_avviser(self):
        for a in ("mat", "e0", "e1234", "../x", "e7"):
            with self.assertRaises(SystemExit):
                lag.lag(a, self.ut)

    def test_avbrudd_etterlater_ingenting(self):
        import unittest.mock as mock
        for hva in ("re.subn", "os.rename"):
            for nr in (1, 2) if hva == "os.rename" else (1,):
                ut = pathlib.Path(tempfile.mkdtemp()); mod, f = hva.split("."); ekte = getattr(getattr(lag, mod), f); teller = [0]

                def avbryt(*a, **k):
                    teller[0] += 1
                    if teller[0] == nr:
                        raise KeyboardInterrupt
                    return ekte(*a, **k)
                with mock.patch.object(getattr(lag, mod), f, avbryt), self.assertRaises(KeyboardInterrupt):
                    lag.lag("e8", ut)
                self.assertEqual([p for p in ut.rglob("*") if p.is_file() or "e8" in p.name], [], f"{hva} nr. {nr}")
                lag.lag("e8", ut)  # og neste forsøk går som vanlig
                self.assertTrue((ut / "e8-android/README.md").exists() and (ut / ".github/workflows/e8-android.yml").exists())


if __name__ == "__main__":
    unittest.main(argv=sys.argv[:1])
