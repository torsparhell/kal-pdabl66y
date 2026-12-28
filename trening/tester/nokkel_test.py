#!/usr/bin/env python3
"""Nøklene og testkoden skal aldri møtes (Tor 23.12.2026: «tett hullet i Elisabeths kjede med en gang»).

Testene skrives av byggejobben ut fra ønsker i chatten. Kjører de på samme maskin som signeringen, kan en lurt test legge igjen noe
(for eksempel et Gradle-skript i hjemmemappa) som kjører i neste steg med nøkkelen i miljøet, eller pushe med jobbens GitHub-nøkkel.
Derfor: testene i egen jobb uten nøkler og skrivetilgang, og signeringen i en jobb for seg som verken kjører tester eller henter mellomlager.
Tor 28.12.2026: begge jobbene kjører på Windows-PC-en når den er ledig, altså samme maskin (han godtok det). Skillet i to jobber består, med hvert
sitt Gradle-lager (.github/actions/android-pc), og nøkkelen slettes etter hvert bygg. På GitHub er det fortsatt to maskiner.

  python3 trening/tester/nokkel_test.py     (trenger pyyaml, ingen nett)
"""
import pathlib, re, unittest
import yaml

WF = pathlib.Path(__file__).resolve().parents[2] / ".github/workflows"
# Appene hun har bestilt selv (e1-android.yml …) følger med av seg selv.
APPER = ["vaner", "loft", "hard75", "symptomer", "mat"] + sorted(p.name[:-12] for p in WF.glob("e*-android.yml") if re.fullmatch(r"e\d+-android\.yml", p.name))
TESTER = re.compile(r"UnitTest|AndroidTest|gradlew? [^\n|]*(?<![\w/.-])(:app:)?(test\w*|check|build)(?![\w/.])")


def les(navn):
    return yaml.safe_load((WF / navn).read_text())


def rett(jobb, wf):
    return jobb.get("permissions", wf.get("permissions"))


def bruker(jobb, handling):
    return [s for s in jobb.get("steps", []) if s.get("uses", "").startswith(handling)]


class Nokler(unittest.TestCase):
    def sjekk_testjobb(self, wf, navn, jobb):
        self.assertNotIn("secrets.", str(jobb), f"{navn}: testjobben ser en hemmelighet")
        self.assertEqual(rett(jobb, wf), {"contents": "read"}, f"{navn}: testjobben skal bare ha lesetilgang")
        for s in bruker(jobb, "actions/checkout"):
            self.assertIs(s.get("with", {}).get("persist-credentials"), False, f"{navn}: GitHub-nøkkelen blir liggende hos testene")
        for s in bruker(jobb, "gradle/actions/setup-gradle"):
            w = s.get("with", {})
            self.assertTrue(w.get("cache-read-only") is True or w.get("cache-disabled") is True, f"{navn}: testjobben kan lagre mellomlager andre bygg henter")

    def test_signering_og_tester_er_adskilt(self):
        for app in APPER:
            navn = f"{app}-android.yml"
            wf = les(navn)
            tester = {n: j for n, j in wf["jobs"].items() if TESTER.search("\n".join(s.get("run", "") for s in j.get("steps", [])))}
            signerer = {n: j for n, j in wf["jobs"].items() if "KEYSTORE" in str(j)}
            self.assertTrue(tester and signerer, navn)
            self.assertFalse(set(tester) & set(signerer), f"{navn}: tester og signering i samme jobb")
            for j in tester.values():
                self.sjekk_testjobb(wf, navn, j)
            for j in signerer.values():
                behov = j.get("needs", [])
                self.assertTrue(set(tester) <= set([behov] if isinstance(behov, str) else behov), f"{navn}: signeringen venter ikke på testene")
                self.assertNotIn("always()", str(j.get("if", "")), navn)
                self.assertFalse(bruker(j, "actions/cache") or bruker(j, "actions/download-artifact"), f"{navn}: signeringen henter filer fra andre jobber")
                for s in bruker(j, "actions/checkout"):
                    self.assertIs(s.get("with", {}).get("persist-credentials"), False, navn)
                for s in bruker(j, "gradle/actions/setup-gradle"):
                    self.assertIs(s.get("with", {}).get("cache-disabled"), True, f"{navn}: signeringen henter mellomlager")

    def test_skjermbildene_tas_uten_skrivetilgang(self):
        wf = les("vaner-skjermbilder.yml")
        for j in wf["jobs"].values():
            if TESTER.search(str(j)):
                self.sjekk_testjobb(wf, "vaner-skjermbilder.yml", j)

    def test_byggeren_lagrer_ikke_mellomlager(self):
        for navn in ("vaner-claude.yml", "trening-claude.yml"):
            for s in bruker(les(navn)["jobs"]["claude"], "gradle/actions/setup-gradle"):
                self.assertIs(s["with"].get("cache-read-only"), True, navn)


if __name__ == "__main__":
    unittest.main()
