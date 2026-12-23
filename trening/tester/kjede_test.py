#!/usr/bin/env python3
"""Prøver for byggekjeden til Elisabeths apper (22.12.2026): kjører de EKTE stegene «Lag patch», «Kontrollen stoppet» og
«Send svaret» fra workflowene, kontroll.py og hjelpeskriptene i et liksom-repo med oppdiktede ønsker. curl er byttet ut, så
ingenting sendes.   python3 trening/tester/kjede_test.py"""
import json, os, pathlib, re, subprocess, sys, tempfile
import yaml

ROT = pathlib.Path(__file__).resolve().parents[2]
A, B, GML = (f"00000000-0000-4000-8000-00000000000{n}" for n in (1, 2, 9))
UID = "11111111-1111-4111-8111-111111111111"
feil = 0


def krev(ok, hva):
    global feil
    print(("ok      " if ok else "FEIL    ") + hva)
    feil += not ok


class Kjede:
    def __init__(self, vaner):
        self.vaner, self.app = vaner, "vaner" if vaner else "loft"
        self.agent = "vaner-android/agent" if vaner else "trening/agent"
        self.mappe, self.pakke = f"{self.app}-android", self.app
        jobber = yaml.safe_load((ROT / f".github/workflows/{'vaner' if vaner else 'trening'}-claude.yml").read_text())["jobs"]
        self.steg = {s["name"]: s["run"] for j in jobber.values() for s in j["steps"] if "run" in s and "name" in s}
        self.d = pathlib.Path(tempfile.mkdtemp())
        self.repo, self.tmp = self.d / "repo", self.d / "tmp"
        self.ut, self.km = self.tmp / "ut", self.tmp / "kontroll"
        for p in (self.repo / self.agent, self.ut, self.km, self.d / "bin"):
            p.mkdir(parents=True)
        for f in ("kontroll.py", *(["vaner.sh"] if vaner else ["trening.sh", "steg.sh"])):
            (self.repo / self.agent / f).write_bytes((ROT / self.agent / f).read_bytes())
            (self.repo / self.agent / f).chmod(0o755)
        # liksom-curl: svarer på «ventende», logger resten. SVARFEIL=n gir feil på de n første svarene.
        (self.d / "bin/curl").write_text(f"""#!/usr/bin/env python3
import json, os, sys
b = next((sys.argv[i + 1] for i, a in enumerate(sys.argv) if a in ("-d", "--data-binary")), "")
j = json.loads(b)
if j["handling"] == "ventende": print(open("{self.d}/ventende.json").read())
else:
    f = "{self.d}/sendt.jsonl"; n = sum(1 for l in open(f) if json.loads(l)["handling"] == j["handling"]) if os.path.exists(f) else 0
    open(f, "a").write(json.dumps(j) + "\\n")
    print(json.dumps({{"ok": n >= int(os.environ.get("SVARFEIL", "0"))}}))
""")
        (self.d / "bin/sleep").write_text("#!/bin/sh\n")
        for f in ("curl", "sleep"):
            (self.d / "bin" / f).chmod(0o755)
        self.git("init", "-q", "-b", "main"); self.git("config", "user.name", "x"); self.git("config", "user.email", "x@x.invalid")
        self.test = f"{self.mappe}/app/src/test/java/no/sparhell/{self.pakke}/Funksjonstester.kt"
        self.skriv(self.test, "fun gammel() {}\n"); self.skriv(f"{self.mappe}/app/build.gradle.kts", 'versionName = "1.0"\n')
        self.commit("start"); self.start = self.kontroll_start = self.git("rev-parse", "HEAD").strip()
        self.vent([A])

    def git(self, *a):
        return subprocess.run(["git", *a], cwd=self.repo, capture_output=True, text=True, check=True).stdout

    def skriv(self, f, t):
        p = self.repo / f; p.parent.mkdir(parents=True, exist_ok=True); p.write_text(t)

    def commit(self, m):
        self.git("add", "-A"); self.git("commit", "-qm", m)

    def bygg(self):
        self.skriv(f"{self.mappe}/app/src/main/Ny.kt", "ny\n"); self.skriv(self.test, "fun gammel() {}\nfun ny_ting() {}\n"); self.commit("Ny ting")

    def vent(self, ider, startliste=None):
        (self.d / "ventende.json").write_text(json.dumps({"meldinger": [{"id": i, "user_id": UID, "app": self.app, "tekst": "oppdiktet"} for i in ider]}))
        (self.tmp / "ventende-ider.json").write_text(json.dumps(startliste or ider))

    def svarfil(self, ider, tekst="PRIVAT SVAR"):
        (self.ut / "svar.json").write_text(json.dumps({"app": self.app, "user_id": UID, "tekst": tekst, "ids": ider}))

    def krav(self, *k):
        (self.km / "kontroll.json").write_text(json.dumps({"krav": [
            {"nr": n, "melding_id": i, "status": s, "filer": [f"{self.mappe}/app/src/main/Ny.kt"] if s == "bygget" else [self.test],
             "test": "ny_ting" if s == "bygget" else "gammel"} for n, (i, s) in enumerate(k, 1)], "patchnotes_ok": True}))

    def kjor(self, navn, **bytt):
        s = re.sub(r"\$\{\{\s*(.*?)\s*\}\}", lambda m: bytt.get(m[1], ""), self.steg[navn])
        miljo = {**os.environ, "PATH": f"{self.d}/bin:{os.environ['PATH']}", "RUNNER_TEMP": str(self.tmp), "UT": str(self.ut), "KM": str(self.km), "APP": self.app,
                 "START_SHA": self.start, "AGENT_URL": "https://x.invalid", "VANER_AGENT_NOKKEL": "x", "TRENING_AGENT_NOKKEL": "x", "GITHUB_OUTPUT": str(self.d / "utdata"), **self.ekstra}
        return subprocess.run(["bash", "-e", "-c", s], cwd=self.repo, env=miljo, capture_output=True, text=True)

    ekstra: dict = {}

    def kontroll(self, runde):
        a = [sys.executable, f"{self.agent}/kontroll.py", str(self.km), str(self.ut), self.kontroll_start, self.git("rev-parse", "HEAD").strip(), str(runde)]
        r = subprocess.run(a + ([] if self.vaner else [self.mappe]), cwd=self.repo, capture_output=True, text=True, env={**os.environ, "START_SHA": self.start, "GITHUB_OUTPUT": str(self.d / "k")})
        assert r.returncode == 0, r.stderr
        return (self.d / "k").read_text().strip().splitlines()[-2]

    def lag_patch(self, usluppet="", mangler="0"):
        (self.tmp / "usluppet.txt").write_text(usluppet)
        r = self.kjor("Lag patch av det Claude har committet", **{"steps.k1.outputs.mangler": mangler})
        assert r.returncode == 0, r.stderr
        stopp = self.kjor("Kontrollen stoppet").returncode
        return stopp

    def send(self, tom="", bygg="success"):
        d = self.repo / "ut"
        subprocess.run(["rm", "-rf", str(d)]); subprocess.run(["cp", "-r", str(self.ut), str(d)])
        if not (d / "svar.json").exists():
            return 0
        return self.kjor("Send svaret til Elisabeth", **{"steps.sjekk.outputs.tom": tom, "steps.bygg.outcome": bygg, "steps.sjekk.outputs.app": self.app}).returncode

    def sendt(self, h="svar"):
        f = self.d / "sendt.jsonl"
        return [j for j in map(json.loads, f.read_text().splitlines()) if j["handling"] == h] if f.exists() else []

    def artefakt(self):
        return "".join(p.read_text() for p in self.ut.iterdir())


for vaner in (True, False):
    n = "vaner: " if vaner else "trening: "
    k = Kjede(vaner); k.bygg(); k.svarfil([A]); k.krav((A, "bygget")); m = k.kontroll(1)
    r = k.lag_patch(); s = k.send()
    krev(m == "mangler=0" and r == 0 and s == 0 and len(k.sendt()) == 1 and k.sendt()[0]["ids"] == [A] and k.sendt()[0]["ny_versjon"] == "1.0", n + "vanlig levering: én beskjed, ønsket ferdig")
    krev("PRIVAT" not in k.artefakt(), n + "teksten til henne ligger ikke i artefakten (offentlig repo)")

    k = Kjede(vaner); k.bygg(); k.krav((A, "bygget")); k.kontroll(1); k.lag_patch(); k.send()
    krev([x["ids"] for x in k.sendt()] == [[A]], n + "svar.json mangler: hun får beskjed likevel, og ønsket er ferdig")

    k = Kjede(vaner); k.bygg(); k.krav((GML, "bygget")); k.kontroll(1); k.lag_patch(); k.send()
    krev([x["ids"] for x in k.sendt()] == [[]], n + "svar.json mangler og kontrollen peker på en eldre melding: beskjed, men ønsket står i kø")

    k = Kjede(vaner); k.vent([A, B]); k.bygg(); k.svarfil([A, B]); k.krav((A, "bygget")); m = k.kontroll(1)
    k.krav((A, "bygget")); k.kontroll(2); k.lag_patch(mangler="1"); k.send()
    krev(m == "mangler=1" and [x["ids"] for x in k.sendt()] == [[A]], n + "ønske kontrollen ikke har vurdert, blir ikke merket som ferdig")

    k = Kjede(vaner); k.bygg(); k.svarfil([A]); k.krav((GML, "mangler")); k.kontroll(1); k.krav((GML, "mangler")); k.kontroll(2); k.lag_patch(mangler="1"); k.send()
    krev([x["ids"] for x in k.sendt()] == [[]], n + "mangel ført på en eldre melding: ønsket står i kø")

    k = Kjede(vaner); k.vent([A, B], [A])
    r = subprocess.run([f"{k.agent}/{'vaner' if vaner else 'trening'}.sh", "ventende"], cwd=k.repo, capture_output=True, text=True,
                       env={**os.environ, "PATH": f"{k.d}/bin:{os.environ['PATH']}", "RUNNER_TEMP": str(k.tmp), "VANER_AGENT_NOKKEL": "x", "TRENING_AGENT_NOKKEL": "x"})
    krev([x["id"] for x in json.loads(r.stdout)["meldinger"]] == [A], n + "ønske skrevet mens det bygges, hører til neste kjøring")

    k = Kjede(vaner); k.svarfil([A]); k.krav((A, "ikke_app")); k.kontroll(1); r = k.lag_patch(usluppet="abc123 feilretting som venter\n"); k.send(tom="1")
    krev(r == 0 and not (k.ut / "bygg-likevel").exists() and [(x["tekst"], x.get("ny_versjon")) for x in k.sendt()] == [("PRIVAT SVAR", None)] and "PRIVAT" not in k.artefakt(),
         n + "spørsmål uten endring: svaret sendes én gang, ventende feilrettinger slippes ikke")

    k = Kjede(vaner); k.svarfil([A]); k.krav((A, "ikke_app")); k.kontroll(1); k.ekstra = {"SVARFEIL": "9"}
    krev(k.lag_patch() == 1 and "PRIVAT" not in k.artefakt(), n + "svaret lot seg ikke lagre: rød jobb")

    k = Kjede(vaner); k.bygg(); k.kontroll_start = k.start; k.start = k.git("rev-parse", "HEAD").strip(); k.svarfil([A]); k.krav((A, "bygget")); k.kontroll(1)
    k.lag_patch(usluppet="abc123 det hun ba om\n"); krev((k.ut / "bygg-likevel").exists(), n + "ønsket ligger usluppet på main: bygges")

    k = Kjede(vaner); k.bygg(); k.svarfil([A]); r = k.lag_patch(); krev(r == 1 and (k.ut / "kontroll-stopp").exists() and "PRIVAT" not in k.artefakt(), n + "kontrollen kom ikke i mål: rød jobb, ingenting leveres")

    k = Kjede(vaner); k.bygg(); k.svarfil([A]); k.krav((A, "bygget")); k.kontroll(1); k.lag_patch(); k.ekstra = {"SVARFEIL": "1"}
    krev(k.send() == 0 and len(k.sendt()) == 2, n + "kort feil hos agenten: nytt forsøk"); k.ekstra = {"SVARFEIL": "9"}; krev(k.send() == 1, n + "varig feil: rød jobb")

    # 23.12.2026: arbeidet tas vare på når forsøket stopper, og neste kjøring fortsetter på det
    k = Kjede(vaner); k.bygg(); k.skriv(f"{k.mappe}/app/src/main/Halv.kt", "halvferdig\n"); k.skriv(f"{k.mappe}/app/build/x.txt", "byggfil\n"); r = k.lag_patch(); p = (k.ut / "endring.patch").read_text()
    krev(r == 1 and "halvferdig" in p and "byggfil" not in p and json.loads((k.ut / "gjelder.json").read_text()) == [A], n + "stoppet midt i: det påbegynte er med i patchen, uten byggfiler")
    x = Kjede(vaner); x.bygg(); (x.repo / ".github/scripts").mkdir(parents=True); (x.repo / ".github/scripts/privat-sjekk.py").write_text("import sys; sys.exit(1)"); r = x.lag_patch()
    krev(r == 1 and not (x.ut / "endring.patch").exists() and "gjengir ord" in (x.ut / "kontroll-stopp").read_text(), n + "hennes ord i koden: den legges aldri i den åpne artefakten")
    def fortsett(ider, konklusjon="failure", stopp="kontrollen kom ikke i mål", app=None, main=None, logg=None):
        f = Kjede(vaner); f.vent(ider); kilde = f.d / "art"; subprocess.run(["cp", "-r", str(k.ut), str(kilde)], check=True)
        (kilde / "kontroll-stopp").write_text(stopp) if stopp else (kilde / "kontroll-stopp").unlink(); (kilde / "app").write_text((app or f.app) + "\n")
        if main: f.skriv(f"{f.mappe}/app/src/main/Ny.kt", main); f.commit("andre"); f.start = f.git("rev-parse", "HEAD").strip()
        (f.d / "bygg.log").write_text(logg or "")
        (f.d / "bin/gh").write_text(f"""#!/usr/bin/env python3
import json, shutil, subprocess, sys
a = sys.argv[1:]
if a[0] == "run": shutil.copytree("{kilde}", a[a.index("-D") + 1]); sys.exit(0)
sti = a[1]
if sti.endswith("/logs"): print(open("{f.d}/bygg.log").read()); sys.exit(0)
svar = {{"jobs": [{{"id": 3, "conclusion": "failure"}}]}} if sti.endswith("/jobs") else {{"workflow_runs": [{{"id": 9, "conclusion": "{konklusjon if '-claude.yml' else ''}" if "-claude.yml" in sti else "{'failure' if logg else 'success'}"}}]}}
print(subprocess.run(["jq", "-r", a[a.index("--jq") + 1]], input=json.dumps(svar), capture_output=True, text=True, check=True).stdout, end="")
"""); (f.d / "bin/gh").chmod(0o755)
        (f.repo / "trening/agent").mkdir(parents=True, exist_ok=True)
        for x in ("forrige.sh", "testfeil.py"): (f.repo / "trening/agent" / x).write_bytes((ROT / "trening/agent" / x).read_bytes()); (f.repo / "trening/agent" / x).chmod(0o755)
        f.git("add", "-A"); f.git("commit", "-qm", "skript"); f.ekstra = {"GITHUB_ENV": str(f.d / "env"), "GITHUB_RUN_ID": "10", "FORST": f.app}
        r = f.kjor("Ta opp igjen det forrige forsøket"); assert r.returncode == 0, r.stderr
        env = (f.d / "env").read_text() if (f.d / "env").exists() else ""
        assert not f.git("status", "--porcelain").strip() and not (f.repo / ".git/rebase-apply").exists()
        return "FORTSETT=ja" in env, (f.repo / f.mappe / "app/src/main/Halv.kt").exists(), (f.tmp / "forrige-feil.txt").read_text() if "FEILFIL=" in env else ""
    krev(fortsett([A]) == fortsett([A, B]) == (True, True, ""), n + "neste kjøring fortsetter på koden fra den som stoppet")
    krev(fortsett([B]) == fortsett([A], "success") == fortsett([A], stopp="") == fortsett([A], stopp="endringen gjengir ord eller tall fra henne") == fortsett([A], app="hard75") == fortsett([A], main="noe annet\n") == (False, False, ""),
         n + "men ikke for andre ønsker, en grønn kjøring, hennes ord i koden, en annen app eller når koden ikke passer")
    L = "2026-12-23T20:00:00.1234567Z "
    t = fortsett([B], logg=f"{L}Funksjonstester > ny_ting FAILED\n{L}    java.lang.AssertionError: Skulle vært blå\n{L}        at no.sparhell.{k.pakke}.Funksjonstester.ny_ting(Funksjonstester.kt:1)\n{L}\n")[2]
    krev("TESTEN: ny_ting" in t and "Skulle vært blå" in t and ">> 1: fun gammel" in t, n + "rødt appbygg: byggeren får hele meldingen og linja i testen")

# Hva stoppet jobben: bare det som ikke er vår feil, skal slippe å telle
def utenfra(resultat):
    d = pathlib.Path(tempfile.mkdtemp()); f = d / "r.json"
    if resultat is not None: f.write_text(json.dumps([{"type": "system"}, {"type": "result", "subtype": "success", **resultat}]))
    r = subprocess.run(["bash", str(ROT / "trening/agent/utenfra.sh"), str(f)], env={**os.environ, "GITHUB_OUTPUT": str(d / "ut")}, capture_output=True, text=True)
    assert r.returncode == 0 and "HEMMELIG" not in r.stdout + r.stderr; return (d / "ut").read_text().strip()[4:]
for t, x in (({"is_error": True, "result": "API Error: 401 HEMMELIG", "num_turns": 1}, "innlogging"), ({"is_error": True, "result": "OAuth token has expired"}, "innlogging"), ({"is_error": True, "result": "You've hit your session limit", "num_turns": 40, "total_cost_usd": 3}, "kvote"),
             ({"is_error": True, "result": "API Error: 529 overloaded", "num_turns": 9, "total_cost_usd": 1}, "nett"), ({"is_error": True, "num_turns": 1, "total_cost_usd": 0}, "kvote"), ({"is_error": True, "subtype": "error_max_turns", "num_turns": 200, "total_cost_usd": 9}, ""),
             ({"is_error": False, "result": "Jeg fikk API Error: 401 i en test"}, ""), (None, "")):
    krev(utenfra(t) == x, f"utenfra: {t and (t.get('result') or t.get('subtype') or 'slapp aldri til')} gir «{x}»")

# Sperren i leveringen: bare appene databasen kjenner, og aldri to apper eller byggfiler (23.12.2026: lista kommer fra «start»)
def sjekk(filer, apper="loft|hard75|symptomer|mat|e1"):
    k = Kjede(False)
    for f in filer:
        k.skriv(f, 'versionName = "1.1"\nskript()\n' if "gradle" in f else "ny\n")
    k.commit("x"); (k.repo / "ut").mkdir()
    (k.repo / "ut/endring.patch").write_text(k.git("format-patch", "--stdout", f"{k.start}..HEAD")); (k.repo / "ut/app").write_text("loft\n")
    k.ekstra = {"APPER": apper}; k.git("checkout", "-q", k.start); r = k.kjor("Sjekk at patchen bare endrer én av appene")
    assert r.returncode == 0, r.stderr
    ut = (k.d / "utdata").read_text().strip().splitlines()
    k.play = next((l[5:] for l in ut if l.startswith("play=")), ""); sjekk.siste = k
    return ut[-1]


krev(sjekk(["e1-android/app/src/main/A.kt", "elisabeth-felles/A.kt"]) == "app=e1", "sperren: app hun har bestilt, med fellesmodulen")
krev(sjekk(["loft-android/app/src/main/A.kt"], "loft|hard75|symptomer|mat") == "app=loft", "sperren: de faste appene som før")
krev(sjekk(["e2-android/app/src/main/A.kt"]) == "stopp=1", "sperren: app som ikke er klar, stoppes")
krev(sjekk(["vaner-android/A.kt"]) == sjekk(["marit-android/A.kt"]) == sjekk([".github/workflows/x.yml"]) == "stopp=1", "sperren: andre mapper stoppes")
krev(sjekk(["e1-android/A.kt", "loft-android/A.kt"]) == "stopp=1", "sperren: to apper stoppes")
krev(sjekk(["e1-android/app/build.gradle.kts"]) == sjekk(["e1-android/settings.gradle.kts"]) == "stopp=1", "sperren: byggfiler stoppes, også i nye apper")

# En app hun har bestilt, bygges med valget «send», og er bare levert når Google har bekreftet den. De faste appene er som før (23.12.2026).
jobb = yaml.safe_load((ROT / ".github/workflows/trening-claude.yml").read_text())["jobs"]["publiser"]["steps"]
steg = {s.get("name"): s for s in jobb}; navn = [s.get("name") for s in jobb]
krev(all("steps.play" not in str(x) and "vars[" not in str(x) for x in jobb), "sending: ingen variabel å glemme")
GH = """#!/usr/bin/env python3
import json, subprocess, sys
a = sys.argv[1:]; open("%s", "a").write(" ".join(a) + "\\n"); sti = next(x for x in a if x.startswith("repos/")) if a[0] == "api" else ""
if "dispatches" in sti or a[0] == "run": sys.exit(0)
R = json.load(open("%s")); j = {"steps": R["steg"]} if "/jobs" in sti else None
svar = {"jobs": [{"id": 1, "conclusion": R["utfall"], "steps": R["steg"]}]} if "/jobs" in sti else {"workflow_runs": R["runs"]} if "/runs?" in sti else {"status": "completed", "conclusion": R["utfall"] if sti.endswith("/77") else "failure"}
print(subprocess.run(["jq", "-r", a[a.index("--jq") + 1]], input=json.dumps(svar), capture_output=True, text=True, check=True).stdout, end="")
"""
SIST = "2099-01-01T00:00:00Z"; LEVERT = {"name": "Se at utgaven ligger i intern testing", "conclusion": "success"}
def byggsh(app, steg, tittel, utfall="success", ekstra=()):
    d = pathlib.Path(tempfile.mkdtemp()); (d / "bin").mkdir(); (d / "r.json").write_text(json.dumps({"utfall": utfall, "steg": steg, "runs": [*ekstra, {"id": 77, "created_at": SIST, "display_title": tittel}]}))
    (d / "bin/gh").write_text(GH % (d / "logg", d / "r.json")); (d / "bin/sleep").write_text("#!/bin/sh\n"); [(d / "bin" / x).chmod(0o755) for x in ("gh", "sleep")]
    r = subprocess.run(["bash", str(ROT / "trening/agent/bygg.sh"), app], cwd=d, env={**os.environ, "PATH": f"{d}/bin:{os.environ['PATH']}", "GH_TOKEN": "x"}, capture_output=True, text=True)
    return r.returncode == 0, next(l for l in (d / "logg").read_text().splitlines() if "dispatches" in l), r.stdout + r.stderr
SEND, PUSH = "E1 Android → AAB → Google Play", {"id": 66, "created_at": SIST, "display_title": "E1 Android → AAB"}
ok, start, ut = byggsh("e1", [LEVERT], SEND, ekstra=[PUSH]); krev(ok and "inputs[send]=true" in start and "runs/77" in ut, "sending: e1 startes med valget, og et vanlig bygg som går samtidig, forveksles ikke" + ("" if ok else ut[-300:]))
ok, _, ut = byggsh("e1", [{**LEVERT, "conclusion": "skipped"}], SEND); krev(not ok and "ikke bekreftet i Google Play" in ut, "sending: grønt uten at Google har utgaven, er ikke levert")
krev(not byggsh("e1", [LEVERT], SEND, "failure")[0], "sending: rødt bygg er ikke levert")
ok, _, ut = byggsh("e1", [LEVERT], SEND, "failure", ekstra=[{"id": 78, "created_at": "2000-01-01T00:00:00Z", "display_title": SEND}]); krev("følger https" in ut and "runs/78" in ut and "prøver én gang til" in ut, "sending: er en nyere utgave bygget, sendes ikke den gamle koden på nytt")
ok, start, ut = byggsh("loft", [], "Løft Android → AAB"); krev(ok and start.endswith("-f ref=main"), "sending: de faste appene startes helt som før" + ("" if ok else ut[-300:]))

# Ikonet hun valgte til en ny app (23.12.2026): legges inn av jobben selv, og kontroll.py godtar bare nettopp det
LEST = json.loads((ROT / "trening/tester/ikoner-lest.json").read_text()); VALGT, ANNET = ({k: x[k] for k in ("bakgrunn", "lag", "mono", "tema")} for x in LEST[1:3])
def ny_app(valgt, bygger=None, app="e1"):
    k = Kjede(False); k.app = k.pakke = app; k.mappe = f"{app}-android"; k.test = f"{k.mappe}/app/src/test/java/no/sparhell/{app}/Funksjonstester.kt"
    (k.repo / "trening/ny-app").mkdir(parents=True); (k.repo / "trening/ny-app/ikon.py").write_bytes((ROT / "trening/ny-app/ikon.py").read_bytes())
    k.skriv(f"{k.mappe}/app/src/main/AndroidManifest.xml", '<application android:icon="@mipmap/ikon" android:roundIcon="@mipmap/ikon"/>'); k.skriv(k.test, "fun gammel() {}\n"); k.skriv("elisabeth-felles/A.kt", "x"); k.commit("skall")
    k.start = k.kontroll_start = k.git("rev-parse", "HEAD").strip(); k.bygg()
    for f, t in (bygger or {}).items(): k.skriv(f"{k.mappe}/{f}", t)
    if bygger: k.commit("x")
    (k.d / "bin/curl").write_text(f"#!/bin/sh\necho '{json.dumps(valgt)}'\n"); (k.d / "bin/gh").write_text("#!/bin/sh\n"); (k.d / "bin/gh").chmod(0o755)
    k.ekstra = {"GITHUB_ENV": str(k.d / "env"), "APPER": "loft|e1", "APPMAPPE": k.mappe, "START_SHA": k.start}; k.svarfil([A]); k.krav((A, "bygget"))
    return k

RES = "app/src/main/res"
k = ny_app({"ikon": VALGT}, {f"{RES}/drawable/ikon_forgrunn.xml": "<egen/>"}); r = k.kjor("Kontroll – forbered"); m = k.kontroll(1)
krev(r.returncode == 0 and m == "mangler=0" and LEST[1]["lag"][0]["d"] in (k.repo / k.mappe / RES / "drawable/ikon_forgrunn.xml").read_text() and not k.git("status", "--porcelain").strip(), "ikon: byggeren tegnet sitt eget – jobben legger inn det hun valgte" + r.stderr[-300:])
k.lag_patch(); krev(LEST[1]["mono"][:60] in (k.ut / "endring.patch").read_text() and LEST[1]["navn"] not in k.artefakt(), "ikon: tegningen følger med i leveringen, uten navnet på den")
k = ny_app({"ikon": VALGT}); (k.km / "ikon.json").write_text(json.dumps({"ikon": VALGT})); m = k.kontroll(1); k.krav((A, "bygget")); m2 = k.kontroll(2)
krev(m == m2 == "mangler=1" and "alle" in (k.ut / "mangler-ids").read_text(), "ikon: feil ikon i appen gir mangel, og bestillingen blir stående")
k = ny_app({"ikon": VALGT}, {f"{RES}/drawable-night/ikon_forgrunn.xml": "<annet/>"}); k.kjor("Kontroll – forbered"); krev(k.kontroll(1) == "mangler=1", "ikon: et ikon som overstyrer det hun valgte, oppdages")
k = ny_app({"ikon": None}, {f"{RES}/drawable/ikon_forgrunn.xml": "<egen/>"}); r = k.kjor("Kontroll – forbered"); krev(r.returncode == 0 and k.kontroll(1) == "mangler=0" and "<egen/>" in (k.repo / k.mappe / RES / "drawable/ikon_forgrunn.xml").read_text(), "ikon: uten valgt tegning (eller etter første utgave) røres ikke ikonet")
k = ny_app({"ikon": VALGT}); (k.repo / k.test).write_text("fun gammel() {}\n"); k.commit("uten ny test"); k.kjor("Kontroll – forbered"); F = [f"{k.mappe}/{RES}/drawable/ikon_forgrunn.xml", f"{k.mappe}/{RES}/values/ikon.xml"]
def bare_ikon(filer): (k.km / "kontroll.json").write_text(json.dumps({"krav": [{"nr": 1, "melding_id": A, "status": "bygget", "filer": filer, "test": ""}], "patchnotes_ok": True})); return k.kontroll(1)
krev(bare_ikon(F) == "mangler=0" and bare_ikon(F + [f"{k.mappe}/app/src/main/Ny.kt"]) == "mangler=1", "ikon: et rent ikonbytte trenger ingen funksjonstest, men alt annet gjør det")
(k.km / "ikon.json").write_text('{"ikon": null}'); krev(bare_ikon(F) == "mangler=1", "ikon: og bare når ikonet er sjekket mot det hun valgte")
k = ny_app({"feil": "x"}); krev(k.kjor("Kontroll – forbered").returncode != 0, "ikon: svarer ikke databasen, stopper jobben i stedet for å levere feil ikon")
k = Kjede(False); k.skriv("elisabeth-felles/A.kt", "x"); k.bygg(); (k.d / "bin/gh").write_text("#!/bin/sh\n"); (k.d / "bin/gh").chmod(0o755); k.svarfil([A]); k.krav((A, "bygget")); k.ekstra = {"GITHUB_ENV": str(k.d / "env"), "APPER": "loft"}; r = k.kjor("Kontroll – forbered")
krev(r.returncode == 0 and not (k.km / "ikon.json").exists() and not (k.d / "sendt.jsonl").exists() and k.kontroll(1) == "mangler=0", "ikon: de faste appene er helt som før")

# Den tomme appen (23.12.2026): første utgave må ha byttet den ut, og skjermen hennes får vite hvor langt det er kommet
SKALL = {"app/src/main/java/no/sparhell/e1/MainActivity.kt": "AppInfo.tomApp = true\nfun Hoved() { Startskjerm() }\n"}
k = ny_app({"ikon": None}, SKALL); m = k.kontroll(1); krev(m == "mangler=1" and "Startskjerm()" in (k.km / "kontroll.json").read_text(), "tom app: står «Appen din lages nå» igjen, er ikke appen laget")
k.krav((A, "bygget")); krev(k.kontroll(2) == "mangler=1" and "alle" in (k.ut / "mangler-ids").read_text(), "tom app: heller ikke etter runde to, og bestillingen blir stående")
k = ny_app({"ikon": None}, {list(SKALL)[0]: "AppInfo.tomApp = false\nfun Hoved() { Innhold() }\n"}); krev(k.kontroll(1) == "mangler=0", "tom app: byttet ut med innholdet")
k = Kjede(False); k.bygg(); k.skriv("loft-android/app/src/main/java/A.kt", "Startskjerm()"); k.commit("x"); k.krav((A, "bygget")); krev(k.kontroll(1) == "mangler=0", "tom app: gjelder bare apper hun har bestilt")
LOGG = "#!/usr/bin/env python3\nimport json, sys\na = ' '.join(sys.argv)\nb = next((sys.argv[i + 1] for i, x in enumerate(sys.argv) if x in ('-d', '--data-binary')), '')\nif 'steg' in b or 'navn_i_play' in b: open('%s', 'a').write(b + '\\n')\nif 'steg' in b and %r: sys.exit(22)\nprint(json.dumps({'value': 'j'} if 'audience' in a else {'meldinger': [{'id': 'x', 'app': %r}]} if 'ventende' in b else {'nokkel': 'x', 'antall': %d, 'ok': True}))\n"
for app, valgt, antall, svikter, vil in (("e1", "", 1, False, [["e1", "lages"]]), ("loft", "e2", 1, False, [["e2", "lages"]]), ("loft", "", 1, False, []), ("e1", "", 0, False, []), ("e1", "", 1, True, [["e1", "lages"]])):
    k = Kjede(False); f = k.d / "steg.jsonl"; (k.d / "bin/curl").write_text(LOGG % (f, svikter, app, antall))
    k.ekstra = {"GITHUB_ENV": str(k.d / "env"), "ACTIONS_ID_TOKEN_REQUEST_TOKEN": "x", "ACTIONS_ID_TOKEN_REQUEST_URL": "https://x.invalid?", "VALGT": valgt}
    r = k.kjor("Logg inn i trening-agent og se om noe venter"); fikk = [[j["app"], j["steg"]] for j in map(json.loads, f.read_text().splitlines())] if f.exists() else []
    krev(r.returncode == 0 and fikk == vil and json.loads((k.tmp / "ventende-ider.json").read_text()) == ["x"], f"steg: {app}{' valgt ' + valgt if valgt else ''}, {antall} venter{', og døra svikter' if svikter else ''}: {vil or 'ingenting'}" + r.stderr[-200:])
s_ = steg["Navnet i Google Play"]; krev(navn.index("Push endringen") < navn.index("Navnet i Google Play") < navn.index("Bygg appen og vent") and s_["continue-on-error"] is True and "steps.sjekk.outputs.app, 'e'" in s_["if"] and "always()" not in s_["if"], "navn: byttes før utgaven sendes, bare for apper hun har bestilt, og stopper aldri leveringen")
for ok in (True, False):
    k = Kjede(False); f = k.d / "steg.jsonl"; (k.d / "bin/curl").write_text(LOGG % (f, False, "e1", 1)); (k.repo / "trening/ny-app").mkdir(parents=True)
    (k.repo / "trening/ny-app/play_navn.py").write_text("import sys\n" + ("print('{\"app\":\"e1\",\"navn\":\"Testapp Å\"}')" if ok else "sys.exit('nei')")); k.ekstra = {"APP": "e1"}
    r = k.kjor("Navnet i Google Play"); fikk = [j.get("navn") or j["steg"] for j in map(json.loads, f.read_text().splitlines())]
    krev((r.returncode == 0) == ok and fikk == (["sendes", "Testapp Å"] if ok else ["sendes"]), f"navn: {'byttet, og databasen vet det' if ok else 'gikk ikke: databasen får ikke vite at det er byttet, så Tor får beskjed'}")

# Innloggingen: applista og ventetiden fra agenten, og en agent som ikke er oppdatert ennå
for svar, apper, antall in (({"nokkel": "x", "antall": 2, "apper": ["loft", "e1", "x;rm"]}, "loft|e1", "2"), ({"nokkel": "x", "antall": 0, "venter": 3, "apper": ["loft"]}, "loft", "0"), ({"nokkel": "x", "antall": 1}, "loft|hard75|symptomer|mat", "1")):
    k = Kjede(False); (k.d / "bin/curl").write_text(f"#!/bin/sh\ncase \"$*\" in *audience*) echo '{{\"value\":\"j\"}}';; *ventende*) echo '{{\"meldinger\":[]}}';; *) echo '{json.dumps(svar)}';; esac\n")
    k.ekstra = {"GITHUB_ENV": str(k.d / "env"), "ACTIONS_ID_TOKEN_REQUEST_TOKEN": "x", "ACTIONS_ID_TOKEN_REQUEST_URL": "https://x.invalid?"}
    r = k.kjor("Logg inn i trening-agent og se om noe venter")
    krev(r.returncode == 0 and f"APPER={apper}\n" in (k.d / "env").read_text() and f"antall={antall}\n" in (k.d / "utdata").read_text(), f"innlogging: {antall} venter, apper {apper}")

# Reglene for nye apper (trening/ny-app/regler.md) når bare byggejobben når bryteren er på eller en app er bestilt
for vaner, mappe in ((True, "vaner-android/agent"), (False, "trening/agent")):
    n = "vaner: " if vaner else "trening: "
    for fil in ("oppgave.md", "kontroll.md"):
        krev(not re.search(r"ny_app|helt ny(e)? app|hun har bestilt|`e1`|regler\.md", (ROT / mappe / fil).read_text(), re.I), n + f"{fil} nevner ikke nye apper")
    for svar, vil in (({"nye_apper": True}, True), ({"nye_apper": False}, False), ({}, False)):
        k = Kjede(vaner); (k.d / "bin/curl").write_text(f"#!/bin/sh\ncase \"$*\" in *audience*) echo '{{\"value\":\"j\"}}';; *ventende*) echo '{{\"meldinger\":[]}}';; *) echo '{json.dumps({'nokkel': 'x', 'antall': 1, **svar})}';; esac\n")
        k.ekstra = {"GITHUB_ENV": str(k.d / "env"), "ACTIONS_ID_TOKEN_REQUEST_TOKEN": "x", "ACTIONS_ID_TOKEN_REQUEST_URL": "https://x.invalid?"}
        r = k.kjor(f"Logg inn i {'vaner' if vaner else 'trening'}-agent og se om noe venter")
        krev(r.returncode == 0 and ("NYE_APPER=ja\n" in (k.d / "env").read_text()) == vil, n + f"innlogging: {svar or 'gammel agent'} {'gir' if vil else 'gir ikke'} reglene")
    jobb = yaml.safe_load((ROT / f".github/workflows/{'vaner' if vaner else 'trening'}-claude.yml").read_text())["jobs"]["claude"]["steps"]
    linjer = [l.strip() for s in jobb for l in str(s.get("with", {}).get("prompt", "")).splitlines() if "regler.md" in l]
    krev(len(linjer) == 4 and all(re.fullmatch(r"\$\{\{ env\.NYE_APPER && 'Les også trening/ny-app/regler\.md, delen for (byggeren|kontrolløren)\.' \|\| '' \}\}", l) for l in linjer), n + "alle fire promptene viser til reglene bare når de gjelder")

sys.exit(1 if feil else 0)
