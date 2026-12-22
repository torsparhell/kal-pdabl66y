#!/usr/bin/env python3
"""Hvilke workflows starter når disse filene pushes til main? ÉN regel, brukt av for_push.py, prove-plan.py og start-bygg.py
(22.12.2026, funn gk-oppsett-2-9: de hadde hver sin utgave og kunne peke på ulike apper).

Følger GitHubs regler: «*» stopper ved skråstrek, «**» gjør det ikke, siste mønster som treffer bestemmer, og «!» utelater.
paths-ignore starter workflowen når minst én fil ikke er utelatt.

  python3 .github/scripts/workflow_stier.py --selvtest
  python3 .github/scripts/workflow_stier.py <fil> [<fil> …]     hvilke workflows filene starter
"""
import functools, pathlib, re, sys

import yaml

MAPPE = pathlib.Path(__file__).resolve().parents[1] / "workflows"


@functools.lru_cache(maxsize=None)
def regex(monster):
    r, i = "", 0
    while i < len(monster):
        if monster.startswith("**/", i) and (i == 0 or monster[i - 1] == "/"):
            r += "(?:.*/)?"; i += 3
        elif monster.startswith("**", i):
            r += ".*"; i += 2
        elif monster[i] == "*":
            r += "[^/]*"; i += 1
        else:
            r += re.escape(monster[i]); i += 1
    return re.compile("^" + r + "$")


def med(fil, stier):
    """Er fila med? Siste mønster som treffer bestemmer."""
    inn = False
    for m in stier:
        neg = m.startswith("!")
        if regex(m[1:] if neg else m).match(fil):
            inn = not neg
    return inn


def treffer(filer, stier):
    return any(med(f, stier) for f in filer)


def les(fil):
    """(hele workflowen, push-delen, har workflow_dispatch). push er None når den ikke starter ved push."""
    d = yaml.safe_load(pathlib.Path(fil).read_text(encoding="utf-8")) or {}
    on = d.get("on", d.get(True)) or {}   # YAML leser nøkkelen «on» som True
    if isinstance(on, str):
        on = {on: None}
    elif isinstance(on, list):
        on = {x: None for x in on}
    return d, ((on["push"] or {}) if "push" in on else None), "workflow_dispatch" in on


def starter(push, filer):
    """Starter en push av filene til main denne workflowen? push er delen fra les()."""
    if push is None or not filer:
        return False
    greiner = push.get("branches")
    if greiner is not None and not med("main", greiner):
        return False
    if greiner is None and "tags" in push:
        return False   # bare merker
    if push.get("paths") is not None:
        return treffer(filer, push["paths"])
    if push.get("paths-ignore") is not None:
        return any(not med(f, push["paths-ignore"]) for f in filer)
    return True


def workflows_for(filer, mappe=MAPPE, bare_med_stier=False, bare_startbare=False):
    """Navnene på workflowene en push av filene starter.
    bare_med_stier: hopp over dem som går ved hver push. bare_startbare: bare dem som kan startes med workflow_dispatch."""
    ut = []
    for wf in sorted(pathlib.Path(mappe).glob("*.yml")):
        try:
            _, push, startbar = les(wf)
        except yaml.YAMLError as e:
            print(f"(fikk ikke lest {wf.name}: {type(e).__name__})", file=sys.stderr)
            continue
        if bare_med_stier and not (push and (push.get("paths") or push.get("paths-ignore"))):
            continue
        if bare_startbare and not startbar:
            continue
        if starter(push, filer):
            ut.append(wf.name)
    return ut


def selvtest():
    feil = 0

    def sjekk(hva, fikk, ventet):
        nonlocal feil
        feil += fikk != ventet
        print(f"{'✓' if fikk == ventet else '✗'} {hva}" + ("" if fikk == ventet else f": fikk {fikk}, ventet {ventet}"))

    app = ["brev-ios/**", "felles/**", "!**/*.md"]
    sjekk("kode i appens mappe", treffer(["brev-ios/Brev/A.swift"], app), True)
    sjekk("bare dokumentasjon", treffer(["brev-ios/README.md", "LES.md"], app), False)
    sjekk("dokumentasjon og kode", treffer(["brev-ios/README.md", "felles/B.swift"], app), True)
    sjekk("* stopper ved skråstrek", (treffer(["a/x.py"], ["a/*.py"]), treffer(["a/b/x.py"], ["a/*.py"])), (True, False))
    sjekk("a/**/b treffer også rett i mappa", (treffer(["a/b"], ["a/**/b"]), treffer(["a/x/y/b"], ["a/**/b"]), treffer(["a/xb"], ["a/**/b"])),
          (True, True, False))
    sjekk("siste treff bestemmer", (treffer(["a/x.md"], ["a/**", "!**/*.md", "a/x.md"]), treffer(["a/x.md"], ["a/x.md", "!**/*.md"])), (True, False))
    sjekk("paths-ignore", (starter({"paths-ignore": ["**/*.md"]}, ["a.md"]), starter({"paths-ignore": ["**/*.md"]}, ["a.md", "b.py"])), (False, True))
    sjekk("annen gren enn main", starter({"branches": ["prove/**"]}, ["a.py"]), False)
    sjekk("uten stier går alltid", starter({"branches": ["main"]}, ["a.py"]), True)
    # De ekte workflowene
    ekte = workflows_for(["brev-ios/Brev/Services/IMAP.swift"], bare_med_stier=True)
    sjekk("Brevs delte kode bygger iPhone og Mac", {"brev-ios.yml", "brev-mac.yml"} <= set(ekte), True)
    sjekk("Brevs README bygger ingenting", workflows_for(["brev-ios/README.md"], bare_med_stier=True), [])
    sjekk("alle workflowene lar seg lese", [w.name for w in sorted(MAPPE.glob("*.yml")) if not les(w)[0].get("jobs")], [])
    print("\nSelvtest: " + ("ALT OK" if not feil else f"{feil} FEIL"))
    return 1 if feil else 0


if __name__ == "__main__":
    if "--selvtest" in sys.argv:
        sys.exit(selvtest())
    print("\n".join(workflows_for(sys.argv[1:])) or "ingen")
