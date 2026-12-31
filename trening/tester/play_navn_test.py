#!/usr/bin/env python3
"""Prøver trening/ny-app/play_navn.py mot et liksom-Google. Ingen nett.   python3 trening/tester/play_navn_test.py"""
import json, pathlib, sys, tempfile, unittest
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1] / "ny-app"))
import play_navn as P, play_spor as S  # noqa: E402


class Google:
    def __init__(self, tittel="Ny app", feil=None): self.oppf, self.utkast, self.logg, self.feil = {"language": "nb-NO", "title": tittel, "shortDescription": "s"}, None, [], feil
    def __call__(self, m, url, data, hode):
        sti = url.split("/edits")[1]; self.logg.append(f"{m} {sti}"); assert "no.sparhell.e1/" in url and hode["Authorization"] == "Bearer t"
        if self.feil and self.feil in f"{m} {sti}": return 403, json.dumps({"error": {"message": "The caller does not have permission"}})
        if sti == "": return 200, '{"id":"7"}'
        if m == "DELETE": self.utkast = None; return 204, ""
        if sti.endswith("/details"): return 200, '{"defaultLanguage":"nb-NO"}'
        if m == "PUT": self.utkast = json.loads(data); return 200, data.decode()
        if sti.endswith(":commit"): self.oppf = self.utkast; return 200, "{}"
        return 200, json.dumps({"listings": [self.oppf] if self.oppf else []})


class Navn(unittest.TestCase):
    def test_byttes_og_resten_av_oppforingen_beholdes(self):
        g = Google(); self.assertTrue(P.sett("e1", "Testapp Å", "t", g)); self.assertEqual(g.oppf, {"language": "nb-NO", "title": "Testapp Å", "shortDescription": "s"})

    def test_riktig_fra_for_endrer_ingenting(self):
        g = Google("Testapp A"); self.assertTrue(P.sett("e1", "Testapp A", "t", g)); self.assertFalse([x for x in g.logg if "PUT" in x or "commit" in x]); self.assertIn("DELETE /7", g.logg)

    def test_uten_oppforing(self):
        g = Google(); g.oppf = None; P.sett("e1", "Testapp A", "t", g); self.assertEqual(g.oppf, {"language": "nb-NO", "title": "Testapp A"})

    def test_svikter_det_forkastes_endringen_og_navnet_star(self):
        for f in ("GET /7/details", "PUT", ":commit"):
            g = Google(feil=f)
            with self.assertRaisesRegex(RuntimeError, "403 The caller"): P.sett("e1", "Testapp A", "t", g)
            self.assertEqual((g.oppf["title"], g.utkast, g.logg[-1]), ("Ny app", None, "DELETE /7"))

    def test_sporet(self):
        logg = []; ut = {"track": "internal", "releases": [{"name": "0.1.0", "status": "completed", "versionCodes": ["100"]}, {"name": "x", "status": "draft", "versionCodes": ["200"]}]}
        def g(m, url, d, h): logg.append(m); return (403, '{"error":{"message":"nei"}}') if m == "GET" and not ut else (200, '{"id":"7"}' if m == "POST" else json.dumps(ut) if m == "GET" else "")
        l = S.utgaver("e1", "t", g); self.assertEqual((S.ute(l, 100), S.ute(l, 101), S.ute([], 0), logg), (100, None, None, ["POST", "GET", "DELETE"]))
        ut = None
        with self.assertRaisesRegex(RuntimeError, "403 nei"): S.utgaver("e1", "t", g)
        self.assertEqual(logg[-1], "DELETE")

    def test_navnet_leses_fra_appen(self):
        d = pathlib.Path(tempfile.mkdtemp()); f = d / "e1-android/app/src/main/res/values/verdier.xml"; f.parent.mkdir(parents=True)
        for xml, vil in (("Tors \\'A\\' &amp; B", "Tors 'A' & B"), ("Blåbær", "Blåbær")):
            f.write_text(f'<resources><string name="app_navn">{xml}</string></resources>', encoding="utf-8"); self.assertEqual(P.appnavn("e1", d), vil)
        f.write_text('<resources><string name="app_navn"></string></resources>')
        with self.assertRaises(ValueError): P.appnavn("e1", d)

    def test_signeringen_er_gyldig(self):
        import subprocess
        d = pathlib.Path(tempfile.mkdtemp()); subprocess.run(["openssl", "genrsa", "-out", d / "k", "2048"], capture_output=True, check=True); subprocess.run(["openssl", "rsa", "-in", d / "k", "-pubout", "-out", d / "p"], capture_output=True, check=True)
        gitt = {}; ekte = P.http
        P.http = lambda m, u, data=None, h=None: (gitt.update(d=data.decode()), (200, '{"access_token":"t"}'))[1]
        try: self.assertEqual(P.tilgang({"client_email": "x@y.invalid", "private_key": (d / "k").read_text()}), "t")
        finally: P.http = ekte
        import base64, urllib.parse
        a, b, s = urllib.parse.parse_qs(gitt["d"])["assertion"][0].split("."); (d / "s").write_bytes(base64.urlsafe_b64decode(s + "==")); (d / "t").write_text(f"{a}.{b}")
        self.assertIn("Verified OK", subprocess.run(["openssl", "dgst", "-sha256", "-verify", d / "p", "-signature", d / "s", d / "t"], capture_output=True, text=True).stdout)


class SettNavn(unittest.TestCase):
    """Navnet hun valgte, skrives i skallet ved bestilling (sett_navn.py, 31.12.2026), og leses likt av play_navn.py."""
    def test_navnet_i_skallet(self):
        import lag, sett_navn
        ut = pathlib.Path(tempfile.mkdtemp()); lag.lag("e5", ut, "no.sparhell.app08")
        self.assertEqual(P.appnavn("e5", ut), "Ny app"); self.assertTrue(sett_navn.tom("e5", ut))
        for n in ("Testapp Å", "Mor's & <far> \"x\"", "@hjem?", "a\\b", "x" * 30):
            self.assertTrue(sett_navn.sett("e5", n, ut)); self.assertEqual(P.appnavn("e5", ut), n)
        self.assertFalse(sett_navn.sett("e5", "x" * 30, ut))
        for app, n in (("e5", ""), ("e5", "x" * 31), ("e5", "a\nb"), ("../e5", "a"), ("loft", "a")):
            with self.assertRaises(ValueError): sett_navn.sett(app, n, ut)
        self.assertEqual(P.appnavn("e5", ut), "x" * 30)


if __name__ == "__main__":
    unittest.main()
