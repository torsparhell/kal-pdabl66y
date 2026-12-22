#!/usr/bin/env python3
"""Jobb finnes bare på iPhone, og regnereglene ligger i de samme filene som skjermene. Dette lager kopier uten skjermene, så
reglene kan testes på Mac. Koden er ellers ordrett. Fra skjermene i BEHOLD tas de statiske funksjonene med, siden de er regler.
Med --bare-app tas bare selve appen (@main) ut, for Mac-appene, der alt annet kompilerer som det er.
Bruk: uten-skjermer.py [--bare-app] <ut-mappe> <fil.swift> …"""
import pathlib, re, sys

BEHOLD = {"LedigeKalender": ["skjult", "vurder", "items", "friTekst"], "TPODagDetalj": ["Rad", "rader", "tittel", "varighet"], "JKWeekRow": ["layout"]}
SKJERM = re.compile(r"^(?:private |fileprivate )?struct (\w+)[^{]*:\s*[^{]*\b(?:View|UIViewRepresentable|UIViewControllerRepresentable|ViewModifier|ButtonStyle)\b[^{]*\{", re.M)


def slutt(t, i):
    """Plassen etter } som lukker { på plass i. Hopper over tekst og kommentarer."""
    dybde = 0
    while i < len(t):
        if t.startswith("//", i): i = t.index("\n", i)
        elif t.startswith("/*", i): i = t.index("*/", i) + 1
        elif t.startswith('"""', i): i = t.index('"""', i + 3) + 2
        elif t[i] == '"':
            i += 1
            while t[i] != '"': i += 2 if t[i] == "\\" else 1
        elif t[i] == "{": dybde += 1
        elif t[i] == "}":
            dybde -= 1
            if dybde == 0: return i + 1
        i += 1
    raise SystemExit("Fant ikke slutten på en blokk")


def medlemmer(kropp, navn):
    for n in navn:
        treff = list(re.finditer(r"^    (?:static func|struct) " + n + r"\b[^\n]*\{", kropp, re.M))
        if not treff: raise SystemExit(f"Fant ikke «{n}» – er den flyttet, må BEHOLD i uten-skjermer.py rettes")
        for m in treff: yield kropp[m.start():slutt(kropp, kropp.index("{", m.start()))]


APP = re.compile(r"^@main\n(struct) (?P<navn>\w+): App \{", re.M)
bare_app = "--bare-app" in sys.argv
arg = [a for a in sys.argv[1:] if not a.startswith("--")]
ut = pathlib.Path(arg[0]); ut.mkdir(parents=True, exist_ok=True)
for g in ut.glob("*.swift"): g.unlink()
for fil in map(pathlib.Path, arg[1:]):
    t = fil.read_text()
    while m := (APP if bare_app else SKJERM).search(t):
        start = m.end() - 1; e = slutt(t, start)
        ny = "enum " + m[1] + " {\n" + "\n".join(medlemmer(t[start:e], BEHOLD[m[1]])) + "\n}" if not bare_app and m[1] in BEHOLD else ""
        t = t[:m.start()] + ny + t[e:]
    (ut / fil.name).write_text(t)
