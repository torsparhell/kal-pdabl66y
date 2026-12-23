#!/usr/bin/env python3
"""Det Claude får vite når testene feilet: hele meldingen fra hver test, linja i testen den stoppet på, og hva kjente meldinger betyr. Uten støy.
  testfeil.py <build.log> <mappa med kildekoden>      testfeil.py --selvtest"""
import pathlib, re, sys
KJENT = [(r"did not get idle", "Skjermen ble aldri rolig, så testen kunne ikke gå videre. Enten viser den en animasjon som aldri stopper (rememberInfiniteTransition, CircularProgressIndicator uten verdi, KiVenter), "
          "eller så er det et tekstfelt i AlertDialog eller Dialog: det henger ALLTID i testene. Legg feltet på en egen side eller i et ark nedenfra. Se på det testen åpnet rett før den stoppet."),
         (r"unmerged tree", "Teksten finnes, men inni en knapp eller rad som er slått sammen til én ting. Finn den med useUnmergedTree = true, med onNodeWithContentDescription, eller gi knappen vanlig tekst uten contentDescription."),
         (r"could not find any node", "Det testen leter etter, er ikke på skjermen da. Er den lenger nede i en liste: performScrollTo() eller performScrollToNode(). Er skjermen eller fanen den ligger på, åpnet?"),
         (r"Expected (exactly|at most) '1' node but found '?[2-9]", "Flere ting på skjermen har samme tekst. Gjør søket smalere, for eksempel med hasClickAction() eller contentDescription."),
         (r"is not displayed|not placed|outside of the root", "Den finnes, men ligger utenfor det synlige. Rull til den først med performScrollTo()."),
         (r"ComposeTimeoutException", "Det testen ventet på, kom aldri.")]


def les(sti):
    """UTF-8, men linjer Java har skrevet med Windows' egne tegn, leses slik. Ellers blir æøå borte."""
    ut = []
    for l in pathlib.Path(sti).read_bytes().replace(b"\r", b"").split(b"\n"):
        try: ut.append(l.decode("utf-8"))
        except UnicodeDecodeError: ut.append(l.decode("cp1252", "replace"))
    # Hentet fra GitHub står det et tidspunkt foran hver linje
    return "\n".join(re.sub(r"^\ufeff?\d{4}-\d\d-\d\dT[\d:.]+Z ", "", x) for x in ut)


def lag(logg, kilde):
    l = logg.split("\n"); ut = [x for x in dict.fromkeys(l) if x.startswith("e: ")][:40]
    filer = {f.name: f for f in pathlib.Path(kilde).rglob("*.kt")}; sett = set()
    for i, x in enumerate(l):
        if not re.match(r"\S.* > .* FAILED$", x) or x.startswith(">") or x in sett: continue
        sett.add(x); b = []
        for y in l[i + 1:]:
            if not y.strip() or not y.startswith(" "): break
            b.append(y.strip())
        melding = [y for y in b if not y.startswith(("at ", "..."))][:20]; steder = [y for y in b if y.startswith("at no.sparhell.")][:4]
        ut += ["", "TESTEN: " + x.split(" > ", 1)[1][:-7], *("  " + y[:700] for y in melding), *("  " + y for y in steder)]
        for s in steder:
            m = re.search(r"\((\w+\.kt):(\d+)\)$", s)
            if m and m[1] in filer:
                k = filer[m[1]].read_text(encoding="utf-8").split("\n"); n = int(m[2])
                if n <= len(k): ut += [f"  Den stoppet her, i {m[1]}:", *(f"  {'>>' if j == n else '  '} {j}: {k[j - 1][:300]}" for j in range(max(1, n - 3), min(len(k), n + 1) + 1))]
                break
        ut += ["  HVA DET BETYR: " + f for r, f in KJENT if re.search(r, "\n".join(melding))][:2]
    if not any(ut): ut = ["Bygget stoppet før testene:"] + [x[:400] for x in l if re.search(r"went wrong|^> |error:|FAILURE", x) and "> Task" not in x][:20]
    return "\n".join(ut).strip()[:16000] + "\n"


if __name__ == "__main__":
    if "--selvtest" in sys.argv:
        import tempfile
        with tempfile.TemporaryDirectory() as d:
            (pathlib.Path(d) / "F.kt").write_text("a\nb\ntrykk()\nc\n", encoding="utf-8"); g = pathlib.Path(d) / "b.log"
            g.write_bytes("2026-12-23T20:00:00.1234567Z Exception while marshalling x\\package.xml. Probably\r\nF > første ".encode() + "åpner".encode("cp1252") + b" FAILED\r\n    x.AppNotIdleException: Compose did not get idle after 1\r\n    Reason: noe\r\n        at androidx.a(B.kt:1)\r\n        at no.sparhell.p.F.x(F.kt:3)\r\n\r\nF > andre PASSED\r\n\r\n> Task :app:testDebugUnitTest FAILED\r\n")
            t = lag(les(g), d); assert "marshalling" not in t and "Reason: noe" in t and ">> 3: trykk()" in t and "egen side" in t and "andre" not in t and "androidx.a" not in t and "åpner" in t, t
            assert "e: x.kt:1 galt" in lag("e: x.kt:1 galt\n", d) and "stoppet før" in lag("* What went wrong:\n> Could not x\n", d)
        print("testfeil.py: alt stemmer"); sys.exit()
    sys.stdout.reconfigure(encoding="utf-8", newline="\n"); print(lag(les(sys.argv[1]), sys.argv[2]), end="")
